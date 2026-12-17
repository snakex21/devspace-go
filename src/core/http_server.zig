//! HTTP/1.1 front for MCP on top of std.http.Server.
//!
//! Routes: POST /mcp and /mcp/<secret> (JSON-RPC), GET/other -> 405,
//! DELETE -> 400 (no sessions), /healthz, everything else -> 404.
//!
//! * Two listeners. Tunnels forward to the tunnel listener (127.0.0.1, the
//!   local port + 1, or a free port when that is taken): everything that
//!   arrives there is remote, whatever its headers say. The local listener
//!   serves only local clients: a request is local only if the TCP peer is
//!   loopback, the peer program is not a tunnel program (peer.zig), no proxy
//!   forwarding header is present and the one Host header names this machine.
//! * Duplicate Host, token or forwarding headers: 400.
//! * Secret path (D1): when set, remote requests are served only on
//!   /mcp/<secret>; plain /mcp answers 404 to them. Local clients may use both.
//! * Bounded: at most `max_connections` connections; idle and slow clients
//!   time out (receive timeout); a tool call is cancelled when its client
//!   disconnects. When every slot is taken, the slot of the connection
//!   idle longest between two requests (keep-alive) goes to the new one at
//!   once; that old connection is closed within 250 ms. A tunnel
//!   opens one local connection per client connection, and an AI app that
//!   keeps many of them open would otherwise fill every slot. Only when no
//!   connection is idle does a new one get "503 server busy" (marked with
//!   `x-devspace: busy`, so the tunnel check knows DevSpace answered).

const std = @import("std");
const builtin = @import("builtin");
const mcp = @import("mcp.zig");
const access = @import("access.zig");
const log = @import("log.zig");
const peer = @import("peer.zig");
const os = @import("os.zig");

pub const max_body_bytes = 10 * 1024 * 1024;
pub const max_connections = 64;
/// Limit for each read phase (idle keep-alive + headers, body) and for
/// sending the reply. A reaper thread closes connections past it, so a
/// client that trickles one byte per second cannot hold a slot forever.
pub const phase_deadline_ms = 120_000;
/// Once the first byte of a request has arrived, the headers must be
/// complete within this time.
pub const header_deadline_ms = 10_000;

/// A keep-alive connection idle at least this long may be closed to make
/// room for a new one (a younger one is likely about to send its request).
pub const min_idle_evict_ms = 1_000;

/// The reply when every slot is busy and none is idle.
pub const busy_reply = "HTTP/1.1 503 Service Unavailable\r\ncontent-type: text/plain\r\nx-devspace: busy\r\ncontent-length: 12\r\nconnection: close\r\n\r\nserver busy\n";

const Slot = struct {
    sock: std.atomic.Value(usize) = .init(0),
    /// Milliseconds timestamp; 0 = no deadline (a tool is running).
    deadline: std.atomic.Value(i64) = .init(0),
    /// Nonzero while the owning connection waits for its next request
    /// after serving one (keep-alive): a token unique to that wait. Whoever
    /// swaps it to 0 first owns the slot from then on: the handler (a
    /// request arrived, it carries on) or `takeIdle` (the slot is handed to
    /// a new connection at once; the old handler sees the token gone, ends
    /// its connection and never touches the slot again). A connection in
    /// the middle of a request has no token, so it is never taken.
    idle_token: std.atomic.Value(u64) = .init(0),
    /// When that wait began (milliseconds).
    idle_ms: std.atomic.Value(i64) = .init(0),
};

/// Unique idle tokens (never 0).
var next_idle_token: std.atomic.Value(u64) = .init(1);

/// Takes the slot idle longest (at least `min_idle_evict_ms`) away from
/// its connection and gives it to `new_sock`; null when none is idle.
/// Immediate: the old handler leaves on its own (see `Slot.idle_token`).
fn takeIdle(slots: []Slot, now: i64, new_sock: usize) ?*Slot {
    var tries: usize = 0;
    while (tries < slots.len) : (tries += 1) {
        var best: ?*Slot = null;
        var best_token: u64 = 0;
        var best_ms: i64 = 0;
        for (slots) |*sl| {
            const token = sl.idle_token.load(.acquire);
            if (token == 0) continue;
            const since = sl.idle_ms.load(.acquire);
            if (now - since < min_idle_evict_ms) continue;
            if (best == null or since < best_ms) {
                best = sl;
                best_token = token;
                best_ms = since;
            }
        }
        const sl = best orelse return null;
        // Lost the race (a request arrived on it): look again.
        if (sl.idle_token.cmpxchgStrong(best_token, 0, .acq_rel, .acquire) != null) continue;
        sl.deadline.store(now + phase_deadline_ms, .release);
        sl.sock.store(new_sock, .release);
        return sl;
    }
    return null;
}

/// The handler's side: true while the slot is still its own. Ends the idle
/// wait (swaps the token back to 0) when it is.
fn keepSlot(slot: *Slot, token: u64) bool {
    return slot.idle_token.cmpxchgStrong(token, 0, .acq_rel, .acquire) == null;
}

pub const Options = struct {
    host: []const u8 = "127.0.0.1",
    port: u16 = 7676,
    /// Secret path segment ("" = off).
    secret: []const u8 = "",
    /// "console" or "window" (in /healthz, with the PID).
    kind: []const u8 = "console",
    /// Token for /control/* (instance.zig); "" = no control routes.
    token: []const u8 = "",
    control: ?Control = null,
    /// Port of the tunnel listener; null = the local port + 1 (a free port
    /// when that one is taken; 0 = always a free port).
    tunnel_port: ?u16 = null,
    /// A tunnel is configured: the tunnel port must be exactly the local
    /// port + 1 (a permanent Cloudflare tunnel points there), so a busy or
    /// impossible port stops the start instead of moving elsewhere.
    tunnel_strict: bool = false,
};

/// /control/<name>: local requests with the token only. Returns the JSON
/// answer, or null for an unknown name.
pub const Control = struct {
    ctx: *anyopaque,
    func: *const fn (ctx: *anyopaque, arena: std.mem.Allocator, method: std.http.Method, name: []const u8, query: []const u8) ?[]const u8,
};

pub const ListenError = error{ AddressInUse, AddressUnavailable, ListenFailed, TunnelPortInUse, TunnelPortUnavailable };

pub const Server = struct {
    gpa: std.mem.Allocator,
    app: *const mcp.App,
    listener: std.net.Server,
    /// Tunnels connect here; always remote.
    tunnel_listener: std.net.Server,
    host: []u8,
    secret: []u8,
    kind: []const u8 = "console",
    token: []u8 = &.{},
    control: ?Control = null,
    stopping: std.atomic.Value(bool) = .init(false),
    active: std.atomic.Value(u32) = .init(0),
    thread: ?std.Thread = null,
    tunnel_thread: ?std.Thread = null,
    reaper: ?std.Thread = null,
    slots: [max_connections]Slot = [_]Slot{.{}} ** max_connections,

    fn claimSlot(self: *Server, sock: std.net.Stream.Handle) ?*Slot {
        for (&self.slots) |*sl| {
            if (sl.sock.cmpxchgStrong(0, os.sockToUsize(sock), .acq_rel, .acquire) == null) {
                sl.deadline.store(std.time.milliTimestamp() + phase_deadline_ms, .release);
                sl.idle_token.store(0, .release);
                return sl;
            }
        }
        return null;
    }

    /// A free slot, or the slot of the keep-alive connection idle longest
    /// (handed over at once), or null when every connection is busy.
    fn claimOrEvict(self: *Server, sock: std.net.Stream.Handle) ?*Slot {
        if (self.claimSlot(sock)) |sl| return sl;
        return takeIdle(&self.slots, std.time.milliTimestamp(), os.sockToUsize(sock));
    }

    fn reap(self: *Server) void {
        while (!self.stopping.load(.acquire)) {
            std.Thread.sleep(500 * std.time.ns_per_ms);
            const now = std.time.milliTimestamp();
            for (&self.slots) |*sl| {
                const sock = sl.sock.load(.acquire);
                const dl = sl.deadline.load(.acquire);
                if (sock != 0 and dl != 0 and now > dl) {
                    sl.deadline.store(0, .release);
                    os.shutdownSocket(os.sockFromUsize(sock));
                }
            }
        }
    }

    /// A TCP listener. POSIX: SO_REUSEADDR only, so a restart can bind
    /// while the last run's connections are in TIME_WAIT (std's
    /// `reuse_address` also sets SO_REUSEPORT, which would let a second
    /// process listen on the same port). Windows: neither (there
    /// SO_REUSEADDR would allow taking over a port in use).
    fn listenTcp(addr: std.net.Address) !std.net.Server {
        if (builtin.os.tag == .windows) return addr.listen(.{ .reuse_address = false });
        const posix = std.posix;
        const fd = try posix.socket(addr.any.family, posix.SOCK.STREAM | posix.SOCK.CLOEXEC, posix.IPPROTO.TCP);
        var s: std.net.Server = .{ .listen_address = undefined, .stream = .{ .handle = fd } };
        errdefer s.stream.close();
        try posix.setsockopt(fd, posix.SOL.SOCKET, posix.SO.REUSEADDR, &std.mem.toBytes(@as(c_int, 1)));
        var len = addr.getOsSockLen();
        try posix.bind(fd, &addr.any, len);
        try posix.listen(fd, 128);
        try posix.getsockname(fd, &s.listen_address.any, &len);
        return s;
    }

    pub fn listen(gpa: std.mem.Allocator, app: *const mcp.App, opts: Options) (ListenError || error{OutOfMemory})!*Server {
        const addr = std.net.Address.parseIp(opts.host, opts.port) catch return error.AddressUnavailable;
        const listener = listenTcp(addr) catch |e| return switch (e) {
            error.AddressInUse => error.AddressInUse,
            error.AddressNotAvailable => error.AddressUnavailable,
            else => error.ListenFailed,
        };
        var listener_v = listener;
        errdefer listener_v.deinit();
        const local_port = listener.listen_address.getPort();
        const want: u16 = opts.tunnel_port orelse (if (local_port < 65535) local_port + 1 else 0);
        // Strict only for a fixed local port: with port 0 (tests) both are free picks.
        const strict = opts.tunnel_strict and opts.port != 0;
        if (strict and want == 0) return error.TunnelPortUnavailable;
        const loop = std.net.Address.parseIp("127.0.0.1", want) catch unreachable;
        const tl = listenTcp(loop) catch blk: {
            if (strict) return error.TunnelPortInUse;
            // No tunnel configured: the listener is unused, any free port will do.
            const any = std.net.Address.parseIp("127.0.0.1", 0) catch unreachable;
            break :blk listenTcp(any) catch return error.ListenFailed;
        };
        var tl_v = tl;
        errdefer tl_v.deinit();
        const s = try gpa.create(Server);
        s.* = .{ .gpa = gpa, .app = app, .listener = listener, .tunnel_listener = tl, .host = try gpa.dupe(u8, opts.host), .secret = try gpa.dupe(u8, opts.secret), .kind = opts.kind, .token = try gpa.dupe(u8, opts.token), .control = opts.control };
        return s;
    }

    pub fn port(self: *const Server) u16 {
        return self.listener.listen_address.getPort();
    }

    /// Where tunnel programs must forward to (always 127.0.0.1).
    pub fn tunnelPort(self: *const Server) u16 {
        return self.tunnel_listener.listen_address.getPort();
    }

    pub fn start(self: *Server) !void {
        self.thread = try std.Thread.spawn(.{ .stack_size = 256 * 1024 }, serveForever, .{ self, &self.listener, false });
        self.tunnel_thread = try std.Thread.spawn(.{ .stack_size = 256 * 1024 }, serveForever, .{ self, &self.tunnel_listener, true });
        self.reaper = try std.Thread.spawn(.{ .stack_size = 64 * 1024 }, reap, .{self});
    }

    /// Stops accepting, waits (bounded) for active requests, frees the server.
    pub fn stopAndDestroy(self: *Server) void {
        self.stopping.store(true, .release);
        // bounded: the accept loops poll `stopping` every 250 ms; the reaper every 500 ms.
        if (self.thread) |t| t.join();
        if (self.tunnel_thread) |t| t.join(); // bounded: see above
        self.listener.deinit();
        self.tunnel_listener.deinit();
        if (self.reaper) |t| t.join(); // bounded: see above
        // Unblock connections waiting for their next request.
        for (&self.slots) |*sl| {
            const sock = sl.sock.load(.acquire);
            if (sock != 0) os.shutdownSocket(os.sockFromUsize(sock));
        }
        var waited: u32 = 0;
        while (self.active.load(.acquire) > 0 and waited < 5000) : (waited += 50) std.Thread.sleep(50 * std.time.ns_per_ms);
        if (self.active.load(.acquire) > 0) {
            // Handlers still running hold a pointer to us: leak the struct
            // rather than free memory in use (bounded shutdown, R0.1).
            log.detail("http: {d} request(s) still running at shutdown", .{self.active.load(.acquire)});
            return;
        }
        self.gpa.free(self.host);
        self.gpa.free(self.secret);
        self.gpa.free(self.token);
        self.gpa.destroy(self);
    }

    fn serveForever(self: *Server, listener: *std.net.Server, via_tunnel: bool) void {
        while (!self.stopping.load(.acquire)) {
            // Wait for a connection in 250 ms steps, so a stop needs no
            // socket closed under a blocked accept.
            switch (os.pollSocket(listener.stream.handle, 250)) {
                .timeout => continue,
                .closed => {
                    std.Thread.sleep(50 * std.time.ns_per_ms);
                    continue;
                },
                .readable => {},
            }
            const conn = listener.accept() catch { // bounded: the poll above said a connection is waiting
                if (self.stopping.load(.acquire)) return;
                std.Thread.sleep(10 * std.time.ns_per_ms);
                continue;
            };
            const slot = self.claimOrEvict(conn.stream.handle);
            if (slot == null) {
                log.detail("http: all {d} connections busy, none idle: answered 503", .{max_connections});
                _ = conn.stream.write(busy_reply) catch {};
                conn.stream.close();
                continue;
            }
            _ = self.active.fetchAdd(1, .acq_rel);
            const t = std.Thread.spawn(.{ .stack_size = 1024 * 1024 }, handleConnection, .{ self, conn, slot.?, via_tunnel }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                slot.?.sock.store(0, .release);
                conn.stream.close();
                continue;
            };
            t.detach();
        }
    }
};

fn handleConnection(server: *Server, conn: std.net.Server.Connection, slot: *Slot, via_tunnel: bool) void {
    // Taken for a new connection while idle: the slot is no longer ours.
    var evicted = false;
    defer _ = server.active.fetchSub(1, .acq_rel);
    defer if (!evicted) slot.sock.store(0, .release);
    defer conn.stream.close();
    var rbuf: [16 * 1024]u8 = undefined;
    var wbuf: [16 * 1024]u8 = undefined;
    var sr = conn.stream.reader(&rbuf);
    var sw = conn.stream.writer(&wbuf);
    var http = std.http.Server.init(sr.interface(), &sw.interface);
    var served: u32 = 0;
    while (http.reader.state == .ready and !server.stopping.load(.acquire)) : (served += 1) {
        // Idle keep-alive: wait (bounded) for the next request to begin.
        if (http.reader.in.bufferedLen() == 0) {
            slot.deadline.store(std.time.milliTimestamp() + phase_deadline_ms, .release);
            // Between two requests the slot may be given to a new
            // connection (not before the first: it was just opened).
            var token: u64 = 0;
            if (served > 0) {
                token = next_idle_token.fetchAdd(1, .monotonic);
                slot.idle_ms.store(std.time.milliTimestamp(), .release);
                slot.idle_token.store(token, .release);
            }
            switch (waitReadable(server, conn.stream.handle, slot, token)) {
                .ready => {},
                .timeout => return,
                .evicted => {
                    evicted = true; // close our socket, leave the slot alone
                    return;
                },
            }
        }
        slot.deadline.store(std.time.milliTimestamp() + header_deadline_ms, .release);
        var req = http.receiveHead() catch return;
        // R0.4: page_allocator, not smp_allocator. With one short-lived thread
        // per connection, smp_allocator parks freed blocks in per-thread
        // caches and private memory kept growing in the soak test (+8-18 KB
        // per tool call); the arena asks for few, large blocks, so whole pages
        // cost nothing here and go back to the OS when the request ends.
        var arena_state = std.heap.ArenaAllocator.init(std.heap.page_allocator);
        defer arena_state.deinit();
        close_after = !req.head.keep_alive; // "connection: close" or HTTP/1.0
        handleRequest(server, conn, slot, arena_state.allocator(), &req, via_tunnel) catch return;
        // std.http keeps the reader "ready" when the body was already read,
        // so a close asked for by either side is done here.
        if (close_after) return;
    }
}

/// Set for the connection's current request when its response closes the
/// connection (the client asked for it, HTTP/1.0, or an error reply).
/// One thread serves one connection, so a thread-local is enough.
threadlocal var close_after: bool = false;

const Wait = enum { ready, timeout, evicted };

/// `ready` when data (or EOF) is ready, `timeout` on shutdown or idle
/// timeout, `evicted` when the slot was given to a new connection
/// (`token` nonzero: an idle keep-alive wait; checked every 250 ms).
fn waitReadable(server: *Server, sock: std.net.Stream.Handle, slot: *Slot, token: u64) Wait {
    var waited: u32 = 0;
    var got = false;
    while (waited < phase_deadline_ms and !server.stopping.load(.acquire)) : (waited += 250) {
        if (token != 0 and slot.idle_token.load(.acquire) != token) return .evicted;
        switch (os.pollSocket(sock, 250)) {
            .timeout => {},
            .readable, .closed => { // the read that follows sees the end
                got = true;
                break;
            },
        }
    }
    if (token != 0 and !keepSlot(slot, token)) return .evicted;
    return if (got) .ready else .timeout;
}

const text_plain = "text/plain; charset=utf-8";
/// Largest unread request body an error reply skips to keep the connection.
const max_skip_body = 64 * 1024;

fn respondText(req: *std.http.Server.Request, status: std.http.Status, body: []const u8, extra: []const std.http.Header) !void {
    var headers: [8]std.http.Header = undefined;
    headers[0] = .{ .name = "content-type", .value = text_plain };
    headers[1] = .{ .name = "x-content-type-options", .value = "nosniff" };
    @memcpy(headers[2 .. 2 + extra.len], extra);
    // An error reply keeps the connection (later pipelined requests are
    // still answered, in order) only when the request's body has a known,
    // small length that std.http can skip. Otherwise it closes: std.http
    // would try to drain an unread (possibly malformed) body and asserts on
    // some malformed chunked bodies (found by Q7). Callers set `close_after`
    // first when the request's framing itself may be wrong.
    const skippable = req.head.transfer_encoding == .none and req.head.expect == null and (req.head.content_length orelse 0) <= max_skip_body;
    const keep = !close_after and req.head.keep_alive and skippable and status != .payload_too_large;
    if (!keep) close_after = true;
    try req.respond(body, .{ .status = status, .extra_headers = headers[0 .. 2 + extra.len], .keep_alive = keep });
}

// ------------------------------------------------------------------ origin

const forwarding_headers = [_][]const u8{
    "cf-connecting-ip", "cf-ray",          "cf-ipcountry", "cdn-loop",
    "x-forwarded-for",  "x-forwarded-host", "x-forwarded-proto", "x-real-ip",
    "true-client-ip",   "forwarded",       "via",
};

fn isLoopback(addr: std.net.Address) bool {
    return switch (addr.any.family) {
        std.posix.AF.INET => @as(*const [4]u8, @ptrCast(&addr.in.sa.addr))[0] == 127,
        std.posix.AF.INET6 => blk: {
            const b = addr.in6.sa.addr;
            if (std.mem.eql(u8, b[0..15], &([_]u8{0} ** 15)) and b[15] == 1) break :blk true;
            // ::ffff:127.x.x.x
            break :blk std.mem.eql(u8, b[0..10], &([_]u8{0} ** 10)) and b[10] == 0xff and b[11] == 0xff and b[12] == 127;
        },
        else => false,
    };
}

pub fn isLocalHostHeader(host_header: []const u8, listen_host: []const u8) bool {
    var name = host_header;
    if (name.len > 0 and name[0] == '[') {
        if (std.mem.indexOfScalar(u8, name, ']')) |end| name = name[1..end];
    } else if (std.mem.lastIndexOfScalar(u8, name, ':')) |colon| {
        if (std.mem.indexOfScalar(u8, name, ':') == colon) name = name[0..colon];
    }
    var lower_buf: [256]u8 = undefined;
    if (name.len > lower_buf.len) return false;
    const lower = std.ascii.lowerString(&lower_buf, name);
    if (std.mem.eql(u8, lower, "localhost") or std.mem.endsWith(u8, lower, ".localhost")) return true;
    if (std.net.Address.parseIp(lower, 0)) |a| return isLoopback(a) else |_| {}
    const lh = std.mem.trim(u8, listen_host, "[]");
    return lower.len > 0 and std.ascii.eqlIgnoreCase(lower, lh) and !std.mem.eql(u8, lh, "0.0.0.0") and !std.mem.eql(u8, lh, "::");
}

/// Local only when every check says so; anything unclear is remote.
fn classify(conn: std.net.Server.Connection, req: *std.http.Server.Request, listen_host: []const u8, via_tunnel: bool) access.Origin {
    if (via_tunnel) return .remote;
    if (!isLoopback(conn.address)) return .remote;
    var host: ?[]const u8 = null;
    var it = req.iterateHeaders();
    while (it.next()) |h| {
        for (forwarding_headers) |f| if (std.ascii.eqlIgnoreCase(h.name, f)) return .remote;
        if (std.ascii.eqlIgnoreCase(h.name, "host")) {
            if (host != null) return .remote; // two Host headers (also refused with 400)
            host = h.value;
        }
    }
    if (!isLocalHostHeader(host orelse "", listen_host)) return .remote;
    if (peer.fromTunnelProgram(conn.address)) return .remote;
    return .local;
}

/// Headers that decide who a request is: at most one of each.
/// Headers that must appear once. Forwarding headers may repeat: a client
/// (ChatGPT) sends its own X-Forwarded-For and ngrok adds another line; the
/// tunnel listener is remote anyway, and on the local listener any
/// forwarding header already makes a request remote.
const single_headers = [_][]const u8{ "host", "x-devspace-token" };

/// The first security-relevant header that appears more than once.
/// RFC 9112 5.1: no whitespace between a field name and the colon (and a
/// name is a token). "Host : x" must not slip past the Host checks.
fn badHeaderName(req: *std.http.Server.Request) bool {
    var it = req.iterateHeaders();
    while (it.next()) |h| {
        if (h.name.len == 0) return true;
        for (h.name) |ch| if (ch <= ' ' or ch >= 0x7f or std.mem.indexOfScalar(u8, "\"(),/:;<=>?@[\\]{}", ch) != null) return true;
    }
    return false;
}

fn duplicateHeader(req: *std.http.Server.Request) ?[]const u8 {
    var seen: [single_headers.len]bool = @splat(false);
    var it = req.iterateHeaders();
    while (it.next()) |h| {
        for (single_headers, 0..) |name, i| if (std.ascii.eqlIgnoreCase(h.name, name)) {
            if (seen[i]) return name;
            seen[i] = true;
        };
    }
    return null;
}

// ---------------------------------------------------- disconnect watcher

/// Watches the client socket while a tool runs; signals `event` when the
/// client closes the connection (or the connection fails).
const Watch = struct {
    sock: std.net.Stream.Handle,
    event: os.Event,
    done: std.atomic.Value(bool) = .init(false),

    fn run(w: *Watch) void {
        while (!w.done.load(.acquire)) {
            switch (os.pollSocket(w.sock, 200)) {
                .timeout => continue,
                .closed => {
                    os.eventSet(w.event);
                    return;
                },
                .readable => {},
            }
            if (os.peerClosed(w.sock)) {
                os.eventSet(w.event);
                return;
            }
            return; // pipelined data: the client is alive; stop watching
        }
    }
};

// ----------------------------------------------------------------- request

fn constEql(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    var d: u8 = 0;
    for (a, b) |x, y| d |= x ^ y;
    return d == 0;
}

fn handleRequest(server: *Server, conn: std.net.Server.Connection, slot: *Slot, arena: std.mem.Allocator, req: *std.http.Server.Request, via_tunnel: bool) !void {
    const target = req.head.target;
    if (badHeaderName(req)) {
        log.detail("http: refused a request with a malformed header name", .{});
        close_after = true; // the framing may be wrong
        return respondText(req, .bad_request, "Bad Request: malformed header name\n", &.{});
    }
    if (duplicateHeader(req)) |name| {
        log.detail("http: refused a request with two {s} headers", .{name});
        close_after = true; // two Host or token headers: do not guess
        return respondText(req, .bad_request, "Bad Request: duplicate header\n", &.{});
    }
    const path = target[0 .. std.mem.indexOfScalar(u8, target, '?') orelse target.len];

    if (std.mem.eql(u8, path, "/healthz")) {
        const body = try std.fmt.allocPrint(arena, "{{\"ok\":true,\"name\":\"devspace\",\"pid\":{d},\"kind\":\"{s}\"}}", .{ os.pid(), server.kind });
        return req.respond(body, .{ .extra_headers = &.{
            .{ .name = "content-type", .value = "application/json" },
            .{ .name = "cache-control", .value = "no-store" },
        } });
    }
    if (builtin.mode == .Debug and std.mem.eql(u8, path, "/debug/panic") and std.process.hasEnvVarConstant("DEVSPACE_TEST_PANIC"))
        @panic("test panic requested through /debug/panic");
    const origin = classify(conn, req, server.host, via_tunnel);
    if (std.mem.startsWith(u8, path, "/control/")) {
        // Never through a tunnel, never without the token from the state folder.
        var tok: []const u8 = "";
        var hit = req.iterateHeaders();
        while (hit.next()) |h| if (std.ascii.eqlIgnoreCase(h.name, "x-devspace-token")) {
            tok = h.value;
        };
        const ctl = server.control orelse return respondText(req, .not_found, "404 page not found\n", &.{});
        if (origin != .local or server.token.len == 0 or !constEql(tok, server.token)) return respondText(req, .not_found, "404 page not found\n", &.{});
        const query = if (std.mem.indexOfScalar(u8, target, '?')) |q| target[q + 1 ..] else "";
        const answer = ctl.func(ctl.ctx, arena, req.head.method, path["/control/".len..], query) orelse return respondText(req, .not_found, "404 page not found\n", &.{});
        return req.respond(answer, .{ .extra_headers = &.{
            .{ .name = "content-type", .value = "application/json" },
            .{ .name = "cache-control", .value = "no-store" },
        } });
    }
    const plain = std.mem.eql(u8, path, "/mcp");
    const secret_ok = server.secret.len > 0 and std.mem.startsWith(u8, path, "/mcp/") and constEql(path[5..], server.secret);
    const allowed = secret_ok or (plain and (origin == .local or server.secret.len == 0));
    if (!allowed) return respondText(req, .not_found, "404 page not found\n", &.{});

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
    slot.deadline.store(std.time.milliTimestamp() + phase_deadline_ms, .release);
    const body = body_reader.allocRemaining(arena, .limited(max_body_bytes)) catch {
        close_after = true; // the body was read only in part
        return respondText(req, .bad_request, "cannot read request body\n", &.{});
    };
    slot.deadline.store(0, .release); // the tool may run as long as it needs

    const event = try os.eventCreate();
    defer os.eventDestroy(event);
    var watch: Watch = .{ .sock = conn.stream.handle, .event = event };
    const watcher = std.Thread.spawn(.{ .stack_size = 64 * 1024 }, Watch.run, .{&watch}) catch null;
    const reply = server.app.handle(arena, body, origin, event);
    watch.done.store(true, .release);
    if (watcher) |w| w.join(); // bounded: the watcher polls every 200 ms and sees `done`
    const r = try reply;
    slot.deadline.store(std.time.milliTimestamp() + phase_deadline_ms, .release);

    var sid_buf: [26]u8 = undefined;
    var headers: [3]std.http.Header = undefined;
    var n: usize = 0;
    if (r.status != .accepted) {
        headers[n] = .{ .name = "content-type", .value = r.content_type };
        n += 1;
        headers[n] = .{ .name = "cache-control", .value = "no-cache, no-transform" };
        n += 1;
    }
    if (r.session_id) {
        headers[n] = .{ .name = "mcp-session-id", .value = mcp.newSessionId(&sid_buf) };
        n += 1;
    }
    try req.respond(r.body, .{ .status = r.status, .extra_headers = headers[0..n] });
}

test "host header classification" {
    try std.testing.expect(isLocalHostHeader("127.0.0.1:7676", "127.0.0.1"));
    try std.testing.expect(isLocalHostHeader("localhost:7676", "127.0.0.1"));
    try std.testing.expect(isLocalHostHeader("[::1]:7676", "127.0.0.1"));
    try std.testing.expect(isLocalHostHeader("app.localhost", "127.0.0.1"));
    try std.testing.expect(!isLocalHostHeader("abc.ngrok-free.app", "127.0.0.1"));
    try std.testing.expect(!isLocalHostHeader("", "127.0.0.1"));
    try std.testing.expect(isLocalHostHeader("mybox:7676", "mybox"));
    try std.testing.expect(!isLocalHostHeader("mybox", "0.0.0.0"));
}

test {
    std.testing.refAllDecls(@This());
}

test "listener: a second listener on the same port is refused, a restart after closing is not" {
    const addr = try std.net.Address.parseIp("127.0.0.1", 0);
    var first = try Server.listenTcp(addr);
    const port = first.listen_address.getPort();
    const same = try std.net.Address.parseIp("127.0.0.1", port);
    try std.testing.expectError(error.AddressInUse, Server.listenTcp(same));
    // A connection closed by the server side leaves TIME_WAIT behind.
    {
        const c = try std.net.tcpConnectToAddress(first.listen_address);
        defer c.close();
        const conn = try first.accept();
        conn.stream.close();
    }
    first.deinit();
    var again = try Server.listenTcp(same);
    again.deinit();
}

test "busy: the slot idle longest goes to the new connection at once; busy or young ones never" {
    var slots = [_]Slot{.{}} ** 4;
    const now: i64 = 1_000_000;
    try std.testing.expect(takeIdle(&slots, now, 99) == null);
    slots[0].sock.store(11, .release); // in the middle of a request: no token
    slots[1].sock.store(12, .release);
    slots[1].idle_ms.store(now - 5_000, .release);
    slots[1].idle_token.store(501, .release);
    slots[2].sock.store(13, .release);
    slots[2].idle_ms.store(now - 60_000, .release); // idle longest
    slots[2].idle_token.store(502, .release);
    slots[3].sock.store(14, .release);
    slots[3].idle_ms.store(now - 100, .release); // just served: about to send again
    slots[3].idle_token.store(503, .release);
    // Handed over: the new socket owns it now, with a fresh deadline.
    const got = takeIdle(&slots, now, 99).?;
    try std.testing.expectEqual(&slots[2], got);
    try std.testing.expectEqual(@as(usize, 99), slots[2].sock.load(.acquire));
    try std.testing.expectEqual(@as(u64, 0), slots[2].idle_token.load(.acquire));
    try std.testing.expectEqual(now + phase_deadline_ms, slots[2].deadline.load(.acquire));
    // The old handler learns it lost the slot and leaves it alone.
    try std.testing.expect(!keepSlot(&slots[2], 502));
    // A handler whose request arrived first keeps its slot; it is not taken.
    try std.testing.expect(keepSlot(&slots[1], 501));
    try std.testing.expect(takeIdle(&slots, now, 98) == null);
    // The busy slot and the young idle one were never touched.
    try std.testing.expectEqual(@as(usize, 11), slots[0].sock.load(.acquire));
    try std.testing.expectEqual(@as(usize, 14), slots[3].sock.load(.acquire));
    try std.testing.expectEqual(@as(u64, 503), slots[3].idle_token.load(.acquire));
}

test "busy: an idle handler sees the handoff within one poll step" {
    // A real idle connection: the handler's wait must end as `evicted`
    // as soon as the slot is taken, not at the idle deadline.
    const addr = try std.net.Address.parseIp("127.0.0.1", 0);
    var l = try Server.listenTcp(addr);
    defer l.deinit();
    const client = try std.net.tcpConnectToAddress(l.listen_address);
    defer client.close();
    const conn = try l.accept();
    defer conn.stream.close();
    var server: Server = undefined;
    server.stopping = .init(false);
    var slots = [_]Slot{.{}};
    slots[0].sock.store(os.sockToUsize(conn.stream.handle), .release);
    const token = next_idle_token.fetchAdd(1, .monotonic);
    slots[0].idle_ms.store(std.time.milliTimestamp() - 5_000, .release);
    slots[0].idle_token.store(token, .release);
    const T = struct {
        fn take(sl: []Slot) void {
            std.Thread.sleep(300 * std.time.ns_per_ms);
            _ = takeIdle(sl, std.time.milliTimestamp(), 77);
        }
    };
    const th = try std.Thread.spawn(.{}, T.take, .{@as([]Slot, &slots)});
    var timer = try std.time.Timer.start();
    const w = waitReadable(&server, conn.stream.handle, &slots[0], token);
    th.join();
    const ms = timer.read() / std.time.ns_per_ms;
    try std.testing.expectEqual(Wait.evicted, w);
    try std.testing.expect(ms < 1_500);
    try std.testing.expectEqual(@as(usize, 77), slots[0].sock.load(.acquire));
}

test "busy: the 503 says it comes from DevSpace (the tunnel check counts it as working)" {
    try std.testing.expect(std.mem.indexOf(u8, busy_reply, "\r\nx-devspace: busy\r\n") != null);
    try std.testing.expect(std.mem.endsWith(u8, busy_reply, "\r\n\r\nserver busy\n"));
    try std.testing.expect(std.mem.indexOf(u8, busy_reply, "content-length: 12\r\n") != null);
}
