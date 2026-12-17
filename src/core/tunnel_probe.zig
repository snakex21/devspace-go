//! End-to-end tunnel check (Go waitForTunnelHealth): an MCP `initialize`
//! POST through the public URL, the way ChatGPT will call it.
//!
//! A brand-new quick tunnel name is not in DNS for a while. Asking a caching
//! resolver (the system's, the ISP's, 1.1.1.1) in that window makes it cache
//! "no such host", which could keep failing for ChatGPT too. So names under
//! trycloudflare.com are resolved only at the zone's authoritative name
//! servers (they never cache), and the check connects to the address they
//! return; TLS still verifies the certificate for the host name.

const std = @import("std");
const windows = std.os.windows;
const ws2 = windows.ws2_32;
const os = @import("os.zig");
const tls = std.crypto.tls;

pub const quick_zone = "trycloudflare.com";

pub const Failure = enum {
    /// The authoritative servers say the name does not exist (yet).
    not_in_dns,
    /// Anything else: connect, TLS, HTTP status, a foreign reply.
    other,
};

pub const Diag = struct {
    failure: Failure = .other,
    /// The check passed, but DevSpace answered "503 server busy" (every
    /// connection in use): the tunnel works, restarting it would not help.
    busy: bool = false,
    buf: [200]u8 = undefined,
    len: usize = 0,

    pub fn set(d: *Diag, f: Failure, comptime fmt: []const u8, args: anytype) error{ProbeFailed} {
        d.failure = f;
        d.len = (std.fmt.bufPrint(&d.buf, fmt, args) catch d.buf[0..0]).len;
        return error.ProbeFailed;
    }

    pub fn message(d: *const Diag) []const u8 {
        return d.buf[0..d.len];
    }
};

const initialize_body =
    \\{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"devspace-tunnel-check","version":"1"}}}
;

/// One check: resolve, connect, TLS, POST initialize to `https://host/path`,
/// expect a 200 MCP reply from DevSpace. Bounded: DNS 3 s per server,
/// socket reads and writes 15 s.
pub fn probeOnce(a: std.mem.Allocator, bundle: std.crypto.Certificate.Bundle, url: []const u8, path: []const u8, d: *Diag) !void {
    const host = hostOf(url) orelse return d.set(.other, "bad URL {s}", .{url});
    const addrs = try resolve(a, host, d);
    var last: anyerror = error.NoAddress;
    for (addrs) |addr| {
        d.len = 0;
        if (post(a, bundle, host, addr, path, d)) |_| return else |e| {
            // The server answered (HTTP level): another address will not help.
            if (e == error.ProbeFailed and std.mem.startsWith(u8, d.message(), "POST")) return e;
            last = e;
        }
    }
    if (d.len == 0) return d.set(.other, "connect {s}: {s}", .{ host, @errorName(last) });
    return error.ProbeFailed;
}

pub fn hostOf(url: []const u8) ?[]const u8 {
    if (!std.mem.startsWith(u8, url, "https://")) return null;
    const rest = url["https://".len..];
    const end = std.mem.indexOfAny(u8, rest, "/:?#") orelse rest.len;
    if (end == 0) return null;
    return rest[0..end];
}

fn resolve(a: std.mem.Allocator, host: []const u8, d: *Diag) ![]const std.net.Address {
    if (std.ascii.endsWithIgnoreCase(host, "." ++ quick_zone)) return lookupAuthoritative(a, host, d);
    const list = std.net.getAddressList(a, host, 443) catch |e| return d.set(.other, "lookup {s}: {s}", .{ host, @errorName(e) });
    if (list.addrs.len == 0) return d.set(.other, "lookup {s}: no addresses", .{host});
    return list.addrs;
}

// ------------------------------------------------------------ DNS

const DNS_RECORD = extern struct {
    pNext: ?*DNS_RECORD,
    pName: [*:0]u16,
    wType: u16,
    wDataLength: u16,
    Flags: u32,
    dwTtl: u32,
    dwReserved: u32,
    // Data union; for NS: PWSTR pNameHost.
    data_ptr: ?[*:0]u16,
};
extern "dnsapi" fn DnsQuery_W([*:0]const u16, u16, u32, ?*anyopaque, *?*DNS_RECORD, ?*anyopaque) callconv(.winapi) i32;
extern "dnsapi" fn DnsRecordListFree(?*DNS_RECORD, c_int) callconv(.winapi) void;

/// The zone's name servers, through the system resolver (the zone always
/// exists, so nothing negative gets cached).
fn zoneServers(a: std.mem.Allocator) ![]const std.net.Address {
    if (!os.is_windows) return zoneServersPosix(a);
    const zone_w = std.unicode.utf8ToUtf16LeStringLiteral(quick_zone);
    var rec: ?*DNS_RECORD = null;
    if (DnsQuery_W(zone_w, 2, 0, null, &rec, null) != 0) return error.NoNameServers;
    defer DnsRecordListFree(rec, 1);
    var out: std.ArrayList(std.net.Address) = .empty;
    var r = rec;
    while (r) |x| : (r = x.pNext) {
        if (x.wType != 2) continue;
        const name_w = x.data_ptr orelse continue;
        const name = std.unicode.utf16LeToUtf8Alloc(a, std.mem.span(name_w)) catch continue;
        const list = std.net.getAddressList(a, name, 53) catch continue;
        for (list.addrs) |ad| if (ad.any.family == std.posix.AF.INET) {
            try out.append(a, ad);
            break;
        };
    }
    if (out.items.len == 0) return error.NoNameServers;
    return out.items;
}

/// POSIX: an NS query (recursion desired) to the first IPv4 name server in
/// /etc/resolv.conf.
fn zoneServersPosix(a: std.mem.Allocator) ![]const std.net.Address {
    const conf = std.fs.cwd().readFileAlloc(a, "/etc/resolv.conf", 64 * 1024) catch return error.NoNameServers;
    var resolver: ?std.net.Address = null;
    var lines = std.mem.splitScalar(u8, conf, '\n');
    while (lines.next()) |line| {
        var it = std.mem.tokenizeAny(u8, line, " \t\r");
        const key = it.next() orelse continue;
        if (!std.mem.eql(u8, key, "nameserver")) continue;
        const ip = it.next() orelse continue;
        resolver = std.net.Address.parseIp4(ip, 53) catch continue;
        break;
    }
    const server = resolver orelse return error.NoNameServers;
    var qbuf: [512]u8 = undefined;
    const id: u16 = std.crypto.random.int(u16);
    const q = try buildQueryType(&qbuf, id, quick_zone, 2, true);
    var rbuf: [1500]u8 = undefined;
    const msg = rbuf[0..try udpExchange(server, q, &rbuf)];
    var out: std.ArrayList(std.net.Address) = .empty;
    for (try parseNs(a, msg, id)) |name| {
        const list = std.net.getAddressList(a, name, 53) catch continue;
        for (list.addrs) |ad| if (ad.any.family == std.posix.AF.INET) {
            try out.append(a, ad);
            break;
        };
    }
    if (out.items.len == 0) return error.NoNameServers;
    return out.items;
}

/// Reads a (possibly compressed) name at `pos` into `out` (dotted).
fn readName(msg: []const u8, pos0: usize, out: *std.ArrayList(u8), a: std.mem.Allocator) !void {
    var pos = pos0;
    var jumps: usize = 0;
    while (true) {
        if (pos >= msg.len) return error.Truncated;
        const len = msg[pos];
        if (len == 0) return;
        if (len & 0xC0 == 0xC0) {
            if (pos + 1 >= msg.len) return error.Truncated;
            jumps += 1;
            if (jumps > 16) return error.BadName;
            pos = (@as(usize, len & 0x3F) << 8) | msg[pos + 1];
            continue;
        }
        if (pos + 1 + len > msg.len) return error.Truncated;
        if (out.items.len > 0) try out.append(a, '.');
        try out.appendSlice(a, msg[pos + 1 .. pos + 1 + len]);
        pos += 1 + len;
    }
}

/// The NS names in an answer.
pub fn parseNs(a: std.mem.Allocator, msg: []const u8, id: u16) ![]const []const u8 {
    if (msg.len < 12) return error.Truncated;
    if (std.mem.readInt(u16, msg[0..2], .big) != id) return error.WrongId;
    if (std.mem.readInt(u16, msg[2..4], .big) & 0xF != 0) return error.ServerFailure;
    const qd = std.mem.readInt(u16, msg[4..6], .big);
    const an = std.mem.readInt(u16, msg[6..8], .big);
    var pos: usize = 12;
    for (0..qd) |_| pos = try skipName(msg, pos) + 4;
    var out: std.ArrayList([]const u8) = .empty;
    for (0..an) |_| {
        pos = try skipName(msg, pos);
        if (pos + 10 > msg.len) return error.Truncated;
        const typ = std.mem.readInt(u16, msg[pos..][0..2], .big);
        const rdlen = std.mem.readInt(u16, msg[pos + 8 ..][0..2], .big);
        pos += 10;
        if (pos + rdlen > msg.len) return error.Truncated;
        if (typ == 2) {
            var name: std.ArrayList(u8) = .empty;
            try readName(msg, pos, &name, a);
            if (name.items.len > 0) try out.append(a, name.items);
        }
        pos += rdlen;
    }
    return out.items;
}

/// One UDP query and its answer (3 s timeout).
fn udpExchange(server: std.net.Address, q: []const u8, rbuf: []u8) !usize {
    if (os.is_windows) {
        const sock = try windows.WSASocketW(std.posix.AF.INET, std.posix.SOCK.DGRAM, std.posix.IPPROTO.UDP, null, 0, 0);
        defer _ = ws2.closesocket(sock);
        os.setSocketTimeouts(sock, 3000);
        if (ws2.sendto(sock, q.ptr, @intCast(q.len), 0, &server.any, @intCast(server.getOsSockLen())) == ws2.SOCKET_ERROR) return error.SendFailed;
        const n = ws2.recvfrom(sock, rbuf.ptr, @intCast(rbuf.len), 0, null, null);
        if (n <= 0) return error.NoAnswer;
        return @intCast(n);
    }
    const sock = try std.posix.socket(std.posix.AF.INET, std.posix.SOCK.DGRAM | std.posix.SOCK.CLOEXEC, std.posix.IPPROTO.UDP);
    defer std.posix.close(sock);
    os.setSocketTimeouts(sock, 3000);
    _ = std.posix.sendto(sock, q, 0, &server.any, server.getOsSockLen()) catch return error.SendFailed;
    const n = std.posix.recvfrom(sock, rbuf, 0, null, null) catch return error.NoAnswer;
    if (n == 0) return error.NoAnswer;
    return n;
}

pub fn lookupAuthoritative(a: std.mem.Allocator, host: []const u8, d: *Diag) ![]const std.net.Address {
    const servers = zoneServers(a) catch |e| return d.set(.other, "name servers of {s}: {s}", .{ quick_zone, @errorName(e) });
    var said_missing = false;
    for (servers) |server| {
        const res = queryA(a, server, host) catch continue;
        switch (res) {
            .addrs => |list| if (list.len > 0) return list,
            .not_found => said_missing = true,
        }
    }
    if (said_missing) return d.set(.not_in_dns, "lookup {s}: no such host", .{host});
    return d.set(.other, "lookup {s}: no answer from the {s} name servers", .{ host, quick_zone });
}

const AResult = union(enum) { addrs: []const std.net.Address, not_found };

pub fn buildQuery(buf: []u8, id: u16, host: []const u8) ![]u8 {
    // No recursion: authoritative servers answer directly.
    return buildQueryType(buf, id, host, 1, false);
}

fn buildQueryType(buf: []u8, id: u16, host: []const u8, qtype: u16, recursion: bool) ![]u8 {
    var w: std.Io.Writer = .fixed(buf);
    try w.writeInt(u16, id, .big);
    try w.writeInt(u16, if (recursion) 0x0100 else 0x0000, .big);
    try w.writeInt(u16, 1, .big);
    try w.writeInt(u16, 0, .big);
    try w.writeInt(u16, 0, .big);
    try w.writeInt(u16, 0, .big);
    var it = std.mem.splitScalar(u8, std.mem.trimRight(u8, host, "."), '.');
    while (it.next()) |label| {
        if (label.len == 0 or label.len > 63) return error.BadName;
        try w.writeByte(@intCast(label.len));
        try w.writeAll(label);
    }
    try w.writeByte(0);
    try w.writeInt(u16, qtype, .big); // A or NS
    try w.writeInt(u16, 1, .big); // IN
    return w.buffered();
}

fn skipName(msg: []const u8, pos0: usize) !usize {
    var pos = pos0;
    while (true) {
        if (pos >= msg.len) return error.Truncated;
        const len = msg[pos];
        if (len == 0) return pos + 1;
        if (len & 0xC0 == 0xC0) return pos + 2;
        pos += 1 + len;
    }
}

pub fn parseA(a: std.mem.Allocator, msg: []const u8, id: u16) !AResult {
    if (msg.len < 12) return error.Truncated;
    if (std.mem.readInt(u16, msg[0..2], .big) != id) return error.WrongId;
    const flags = std.mem.readInt(u16, msg[2..4], .big);
    const rcode = flags & 0xF;
    if (rcode == 3) return .not_found;
    if (rcode != 0) return error.ServerFailure;
    const qd = std.mem.readInt(u16, msg[4..6], .big);
    const an = std.mem.readInt(u16, msg[6..8], .big);
    var pos: usize = 12;
    for (0..qd) |_| pos = try skipName(msg, pos) + 4;
    var out: std.ArrayList(std.net.Address) = .empty;
    for (0..an) |_| {
        pos = try skipName(msg, pos);
        if (pos + 10 > msg.len) return error.Truncated;
        const typ = std.mem.readInt(u16, msg[pos..][0..2], .big);
        const rdlen = std.mem.readInt(u16, msg[pos + 8 ..][0..2], .big);
        pos += 10;
        if (pos + rdlen > msg.len) return error.Truncated;
        if (typ == 1 and rdlen == 4) try out.append(a, std.net.Address.initIp4(msg[pos..][0..4].*, 443));
        pos += rdlen;
    }
    // NOERROR with no A record (NODATA) counts as "not there yet".
    if (out.items.len == 0) return .not_found;
    return .{ .addrs = out.items };
}

fn queryA(a: std.mem.Allocator, server: std.net.Address, host: []const u8) !AResult {
    var qbuf: [512]u8 = undefined;
    const id: u16 = std.crypto.random.int(u16);
    const q = try buildQuery(&qbuf, id, host);
    var rbuf: [1500]u8 = undefined;
    const n = try udpExchange(server, q, &rbuf);
    return parseA(a, rbuf[0..@intCast(n)], id);
}

// ------------------------------------------------------------ HTTPS

fn post(a: std.mem.Allocator, bundle: std.crypto.Certificate.Bundle, host: []const u8, addr0: std.net.Address, path: []const u8, d: *Diag) !void {
    var addr = addr0;
    addr.setPort(443);
    const stream = try std.net.tcpConnectToAddress(addr);
    defer stream.close();
    os.setSocketTimeouts(stream.handle, 15_000);

    const bufs = try a.alloc(u8, tls.Client.min_buffer_len * 4 + 4096);
    const sock_read = bufs[0..tls.Client.min_buffer_len];
    const sock_write = bufs[tls.Client.min_buffer_len..][0..tls.Client.min_buffer_len];
    const tls_read = bufs[2 * tls.Client.min_buffer_len ..][0 .. tls.Client.min_buffer_len + 4096];
    const tls_write = bufs[3 * tls.Client.min_buffer_len + 4096 ..][0..tls.Client.min_buffer_len];
    var sr = stream.reader(sock_read);
    var sw = stream.writer(sock_write);
    var client = tls.Client.init(sr.interface(), &sw.interface, .{
        .host = .{ .explicit = host },
        .ca = .{ .bundle = bundle },
        .read_buffer = tls_read,
        .write_buffer = tls_write,
        .allow_truncation_attacks = true, // Content-Length / Connection: close bound the reply
    }) catch |e| return d.set(.other, "TLS with {s}: {s}", .{ host, @errorName(e) });

    var req: std.ArrayList(u8) = .empty;
    try req.print(a, "POST {s} HTTP/1.1\r\nHost: {s}\r\nContent-Type: application/json\r\nAccept: application/json, text/event-stream\r\nCache-Control: no-cache\r\nUser-Agent: devspace-tunnel-check\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n{s}", .{ path, host, initialize_body.len, initialize_body });
    client.writer.writeAll(req.items) catch |e| return d.set(.other, "send to {s}: {s}", .{ host, @errorName(e) });
    client.writer.flush() catch |e| return d.set(.other, "send to {s}: {s}", .{ host, @errorName(e) });
    sw.interface.flush() catch |e| return d.set(.other, "send to {s}: {s}", .{ host, @errorName(e) });

    var resp: std.ArrayList(u8) = .empty;
    while (resp.items.len < 256 * 1024) {
        const chunk = client.reader.peekGreedy(1) catch |e| switch (e) {
            error.EndOfStream => break,
            else => {
                if (resp.items.len > 0) break;
                return d.set(.other, "read from {s}: {s}", .{ host, @errorName(e) });
            },
        };
        try resp.appendSlice(a, chunk);
        client.reader.toss(chunk.len);
    }
    return checkReply(resp.items, d);
}

/// Go probeMCPEndpoint: HTTP 200 and an MCP reply whose serverInfo.name is
/// devspace-go (a JSON body or SSE-framed).
pub fn checkReply(resp: []const u8, d: *Diag) !void {
    const head_end = std.mem.indexOf(u8, resp, "\r\n\r\n") orelse return d.set(.other, "POST /mcp: no HTTP reply", .{});
    const status_line = resp[0 .. std.mem.indexOf(u8, resp, "\r\n") orelse head_end];
    var parts = std.mem.splitScalar(u8, status_line, ' ');
    _ = parts.next();
    const code = std.fmt.parseInt(u16, parts.next() orelse "0", 10) catch 0;
    // DevSpace's own "server busy": the request went through the tunnel.
    if (code == 503 and std.ascii.indexOfIgnoreCase(resp[0..head_end], "\r\nx-devspace: busy") != null) {
        d.busy = true;
        return;
    }
    if (code != 200) return d.set(.other, "POST /mcp: HTTP {d}", .{code});
    var body = std.mem.trim(u8, resp[head_end + 4 ..], " \r\n\t");
    const head = resp[0..head_end];
    if (std.ascii.indexOfIgnoreCase(head, "transfer-encoding: chunked") != null) {
        // One chunk is enough for an initialize reply: "<hex>\r\n<data>\r\n0".
        if (std.mem.indexOf(u8, body, "\r\n")) |nl| {
            const size = std.fmt.parseInt(usize, std.mem.trim(u8, body[0..nl], " "), 16) catch 0;
            if (nl + 2 + size <= body.len) body = body[nl + 2 ..][0..size];
        }
    }
    if (std.mem.startsWith(u8, body, "event:") or std.mem.startsWith(u8, body, "data:")) {
        var lines = std.mem.splitScalar(u8, body, '\n');
        while (lines.next()) |l| {
            const t = std.mem.trim(u8, l, " \r");
            if (std.mem.startsWith(u8, t, "data:")) {
                body = t["data:".len..];
                break;
            }
        }
    }
    var buf: [64 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buf);
    const v = std.json.parseFromSliceLeaky(std.json.Value, fba.allocator(), body, .{}) catch
        return d.set(.other, "POST /mcp: not an MCP reply (HTTP {d})", .{code});
    const name: []const u8 = blk: {
        if (v != .object) break :blk "";
        const r = v.object.get("result") orelse break :blk "";
        if (r != .object) break :blk "";
        const si = r.object.get("serverInfo") orelse break :blk "";
        if (si != .object) break :blk "";
        const n = si.object.get("name") orelse break :blk "";
        break :blk if (n == .string) n.string else "";
    };
    // "devspace-go" is the name before 3.0 (an older DevSpace still counts).
    if (!std.mem.eql(u8, name, "devspace") and !std.mem.eql(u8, name, "devspace-go")) return d.set(.other, "POST /mcp: answered by \"{s}\", not DevSpace", .{name});
}

test "DNS query and answer parsing" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var buf: [512]u8 = undefined;
    const q = try buildQuery(&buf, 0x1234, "abc-def.trycloudflare.com");
    try std.testing.expectEqual(@as(usize, 12 + 1 + 7 + 1 + 13 + 1 + 3 + 1 + 4), q.len);
    // Answer: header + question + one A record via a name pointer.
    var msg: std.ArrayList(u8) = .empty;
    try msg.appendSlice(a, &.{ 0x12, 0x34, 0x84, 0x00, 0, 1, 0, 1, 0, 0, 0, 0 });
    try msg.appendSlice(a, q[12..]);
    try msg.appendSlice(a, &.{ 0xC0, 12, 0, 1, 0, 1, 0, 0, 1, 0, 0, 4, 104, 16, 230, 132 });
    const r = try parseA(a, msg.items, 0x1234);
    try std.testing.expectEqual(@as(usize, 1), r.addrs.len);
    var nx = msg.items[0..12].*;
    nx[3] = 3; // NXDOMAIN
    nx[7] = 0;
    try std.testing.expect(try parseA(a, &nx, 0x1234) == .not_found);
}

test "reply check" {
    var d: Diag = .{};
    try checkReply("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n\r\n{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"serverInfo\":{\"name\":\"devspace-go\",\"version\":\"x\"}}}", &d);
    try std.testing.expectError(error.ProbeFailed, checkReply("HTTP/1.1 404 Not Found\r\n\r\n", &d));
    try std.testing.expectEqualStrings("POST /mcp: HTTP 404", d.message());
    try std.testing.expectError(error.ProbeFailed, checkReply("HTTP/1.1 200 OK\r\n\r\n<html>", &d));
    try checkReply("HTTP/1.1 200 OK\r\n\r\nevent: message\ndata: {\"result\":{\"serverInfo\":{\"name\":\"devspace-go\"}}}\n", &d);
    try std.testing.expectEqualStrings("abc.trycloudflare.com", hostOf("https://abc.trycloudflare.com").?);
}

test "reply check: DevSpace's own 503 busy means the tunnel works; any other 503 does not" {
    var d: Diag = .{};
    try checkReply(@import("http_server.zig").busy_reply, &d);
    try std.testing.expect(d.busy);
    var e: Diag = .{};
    try std.testing.expectError(error.ProbeFailed, checkReply("HTTP/1.1 503 Service Unavailable\r\ncontent-type: text/html\r\n\r\n<html>ngrok</html>", &e));
    try std.testing.expect(!e.busy);
    try std.testing.expectEqualStrings("POST /mcp: HTTP 503", e.message());
    // The marker must be a header, not text in the body.
    var f: Diag = .{};
    try std.testing.expectError(error.ProbeFailed, checkReply("HTTP/1.1 503 Service Unavailable\r\n\r\nx-devspace: busy", &f));
}
