//! Tiny loopback HTTP/1.0 GET for local probes (DevSpace /healthz, ngrok's
//! /api/tunnels). Uses send/recv directly: std.net.Stream.read goes through
//! ReadFile, which fails with ERROR_INVALID_PARAMETER on these sockets.

const std = @import("std");
const ws2 = std.os.windows.ws2_32;

/// Returns the response body of a 200 reply (allocated in `a`), or null.
/// Bounded: 2 s receive timeout, at most `max` bytes.
pub fn get(a: std.mem.Allocator, addr: std.net.Address, path: []const u8, max: usize) ?[]const u8 {
    return request(a, addr, "GET", path, "", max);
}

/// A small HTTP/1.0 request with an optional extra header line ("Name: value"),
/// 2 s timeouts; the body of a 200 answer, else null.
pub fn request(a: std.mem.Allocator, addr: std.net.Address, method: []const u8, path: []const u8, header: []const u8, max: usize) ?[]const u8 {
    const stream = std.net.tcpConnectToAddress(addr) catch return null;
    defer stream.close();
    const timeout: u32 = 2000;
    _ = ws2.setsockopt(stream.handle, ws2.SOL.SOCKET, ws2.SO.RCVTIMEO, std.mem.asBytes(&timeout), 4);
    _ = ws2.setsockopt(stream.handle, ws2.SOL.SOCKET, ws2.SO.SNDTIMEO, std.mem.asBytes(&timeout), 4);
    var req_buf: [512]u8 = undefined;
    const req = std.fmt.bufPrint(&req_buf, "{s} {s} HTTP/1.0\r\nHost: 127.0.0.1\r\nContent-Length: 0\r\n{s}{s}\r\n", .{ method, path, header, if (header.len > 0) "\r\n" else "" }) catch return null;
    var sent: usize = 0;
    while (sent < req.len) {
        const n = ws2.send(stream.handle, req[sent..].ptr, @intCast(req.len - sent), 0);
        if (n <= 0) return null;
        sent += @intCast(n);
    }
    var buf: std.ArrayList(u8) = .empty;
    var tmp: [8192]u8 = undefined;
    while (buf.items.len < max) {
        const n = ws2.recv(stream.handle, &tmp, tmp.len, 0);
        if (n == 0) break;
        if (n < 0) return null;
        buf.appendSlice(a, tmp[0..@intCast(n)]) catch return null;
    }
    const body_at = std.mem.indexOf(u8, buf.items, "\r\n\r\n") orelse return null;
    const status_line = buf.items[0 .. std.mem.indexOf(u8, buf.items, "\r\n") orelse body_at];
    if (std.mem.indexOf(u8, status_line, " 200 ") == null) return null;
    return buf.items[body_at + 4 ..];
}
