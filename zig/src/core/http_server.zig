//! HTTP/1.1 front for MCP on top of std.http.Server.
//! Routes: POST /mcp (JSON-RPC), GET/other /mcp -> 405, DELETE /mcp -> 400
//! (no sessions), /healthz, everything else (incl. /.well-known/*) -> 404.
//! Proof: one thread per connection; the full design uses a bounded pool.

const std = @import("std");
const mcp = @import("mcp.zig");

pub const max_body_bytes = 10 * 1024 * 1024;

pub const Server = struct {
    app: *const mcp.App,
    listener: std.net.Server,
    stopping: std.atomic.Value(bool) = .init(false),

    pub fn listen(app: *const mcp.App, host: []const u8, listen_port: u16) !Server {
        const addr = try std.net.Address.parseIp(host, listen_port);
        return .{ .app = app, .listener = try addr.listen(.{ .reuse_address = false }) };
    }

    pub fn port(self: *const Server) u16 {
        return self.listener.listen_address.getPort();
    }

    pub fn serveForever(self: *Server) void {
        while (!self.stopping.load(.acquire)) {
            const conn = self.listener.accept() catch continue;
            const t = std.Thread.spawn(.{ .stack_size = 1024 * 1024 }, handleConnection, .{ self.app, conn }) catch {
                conn.stream.close();
                continue;
            };
            t.detach();
        }
    }
};

fn handleConnection(app: *const mcp.App, conn: std.net.Server.Connection) void {
    defer conn.stream.close();
    var rbuf: [16 * 1024]u8 = undefined;
    var wbuf: [16 * 1024]u8 = undefined;
    var sr = conn.stream.reader(&rbuf);
    var sw = conn.stream.writer(&wbuf);
    var http = std.http.Server.init(sr.interface(), &sw.interface);
    while (http.reader.state == .ready) {
        var req = http.receiveHead() catch return;
        var arena_state = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
        defer arena_state.deinit();
        handleRequest(app, arena_state.allocator(), &req) catch return;
    }
}

const text_plain = "text/plain; charset=utf-8";

fn respondText(req: *std.http.Server.Request, status: std.http.Status, body: []const u8, extra: []const std.http.Header) !void {
    var headers: [8]std.http.Header = undefined;
    headers[0] = .{ .name = "content-type", .value = text_plain };
    headers[1] = .{ .name = "x-content-type-options", .value = "nosniff" };
    @memcpy(headers[2 .. 2 + extra.len], extra);
    try req.respond(body, .{ .status = status, .extra_headers = headers[0 .. 2 + extra.len] });
}

fn handleRequest(app: *const mcp.App, arena: std.mem.Allocator, req: *std.http.Server.Request) !void {
    const target = req.head.target;
    const path = target[0 .. std.mem.indexOfScalar(u8, target, '?') orelse target.len];

    if (std.mem.eql(u8, path, "/healthz")) {
        return req.respond("{\"ok\":true,\"name\":\"devspace-go\"}", .{ .extra_headers = &.{
            .{ .name = "content-type", .value = "application/json" },
            .{ .name = "cache-control", .value = "no-store" },
        } });
    }
    if (!std.mem.eql(u8, path, "/mcp")) return respondText(req, .not_found, "404 page not found\n", &.{});

    // Headers must be read before the body (reading invalidates them).
    var accept_json = false;
    var accept_sse = false;
    var it = req.iterateHeaders();
    while (it.next()) |h| {
        if (std.ascii.eqlIgnoreCase(h.name, "accept")) {
            if (std.ascii.indexOfIgnoreCase(h.value, "application/json") != null) accept_json = true;
            if (std.ascii.indexOfIgnoreCase(h.value, "text/event-stream") != null) accept_sse = true;
            if (std.mem.indexOf(u8, h.value, "*/*") != null) {
                accept_json = true;
                accept_sse = true;
            }
        }
    }
    switch (req.head.method) {
        .POST => {},
        .DELETE => return respondText(req, .bad_request, "Bad Request: DELETE requires an Mcp-Session-Id header\n", &.{}),
        .GET => if (!accept_sse) {
            return respondText(req, .bad_request, "Accept must contain 'text/event-stream' for GET requests\n", &.{});
        } else {
            // Stateless server: no standalone SSE stream.
            return respondText(req, .method_not_allowed, "Method Not Allowed\n", &.{.{ .name = "allow", .value = "POST" }});
        },
        // Same order as the Go SDK: the Accept check comes first.
        else => return if (!(accept_json and accept_sse))
            respondText(req, .bad_request, "Accept must contain both 'application/json' and 'text/event-stream'\n", &.{})
        else
            respondText(req, .method_not_allowed, "Method Not Allowed\n", &.{.{ .name = "allow", .value = "POST" }}),
    }
    if (!(accept_json and accept_sse))
        return respondText(req, .bad_request, "Accept must contain both 'application/json' and 'text/event-stream'\n", &.{});

    if (req.head.content_length) |n| if (n > max_body_bytes)
        return respondText(req, .payload_too_large, "request body too large\n", &.{});
    var body_buf: [8192]u8 = undefined;
    const body_reader = try req.readerExpectContinue(&body_buf);
    const body = body_reader.allocRemaining(arena, .limited(max_body_bytes)) catch
        return respondText(req, .bad_request, "cannot read request body\n", &.{});

    const reply = try app.handle(arena, body);
    var sid_buf: [26]u8 = undefined;
    var headers: [3]std.http.Header = undefined;
    var n: usize = 0;
    if (reply.status != .accepted) {
        headers[n] = .{ .name = "content-type", .value = reply.content_type };
        n += 1;
        headers[n] = .{ .name = "cache-control", .value = "no-cache, no-transform" };
        n += 1;
    }
    if (reply.session_id) {
        headers[n] = .{ .name = "mcp-session-id", .value = mcp.newSessionId(&sid_buf) };
        n += 1;
    }
    try req.respond(reply.body, .{ .status = reply.status, .extra_headers = headers[0..n] });
}
