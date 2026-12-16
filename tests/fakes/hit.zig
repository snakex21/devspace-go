//! Shared by the fake tunnel programs: when FAKE_TUNNEL_HIT_FILE is set,
//! send requests that pretend to be local to where the tunnel forwards
//! (`origin`, or FAKE_TUNNEL_HIT_ADDR for a named tunnel whose target is set
//! in the Cloudflare dashboard) and write "<case> <status>" lines to the
//! file. The server must treat all of them as remote.

const std = @import("std");
const windows = @import("builtin").os.tag == .windows;

/// Socket send/recv on Windows (winsock) and POSIX alike.
pub fn send(h: std.net.Stream.Handle, data: []const u8) void {
    if (windows) {
        _ = std.os.windows.ws2_32.send(h, data.ptr, @intCast(data.len), 0);
    } else _ = std.posix.send(h, data, 0) catch 0;
}

pub fn recv(h: std.net.Stream.Handle, buf: []u8) usize {
    if (windows) {
        const n = std.os.windows.ws2_32.recv(h, buf.ptr, @intCast(buf.len), 0);
        return if (n > 0) @intCast(n) else 0;
    }
    return std.posix.recv(h, buf, 0) catch 0;
}

const ping = "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"ping\"}";

pub fn run(gpa: std.mem.Allocator, origin0: []const u8) void {
    const file = std.process.getEnvVarOwned(gpa, "FAKE_TUNNEL_HIT_FILE") catch return;
    const origin = std.process.getEnvVarOwned(gpa, "FAKE_TUNNEL_HIT_ADDR") catch gpa.dupe(u8, origin0) catch return;
    const secret = std.process.getEnvVarOwned(gpa, "FAKE_TUNNEL_SECRET") catch gpa.dupe(u8, "") catch return;
    const o = std.mem.trimLeft(u8, origin, "htp:/");
    const colon = std.mem.lastIndexOfScalar(u8, o, ':') orelse return;
    const port = std.fmt.parseInt(u16, o[colon + 1 ..], 10) catch return;
    const addr = std.net.Address.parseIp(o[0..colon], port) catch return;
    var out: std.ArrayList(u8) = .empty;
    const cases = [_]struct { []const u8, []const u8, []const u8 }{
        .{ "spoof-local-host", "/mcp", "Host: 127.0.0.1\r\n" },
        .{ "duplicate-host", "/mcp", "Host: abc.ngrok-free.app\r\nHost: 127.0.0.1\r\n" },
        .{ "duplicate-host-reversed", "/mcp", "Host: 127.0.0.1\r\nHost: abc.ngrok-free.app\r\n" },
        .{ "localhost", "/mcp", "Host: localhost\r\n" },
        .{ "secret", "", "Host: 127.0.0.1\r\n" },
        // ChatGPT sends its own forwarding headers; the proxy adds more lines.
        .{ "client-xff-secret", "", "Host: abc.ngrok-free.app\r\nX-Forwarded-For: 198.51.100.1\r\nForwarded: for=198.51.100.1\r\nForwarded: for=198.51.100.2\r\nX-Forwarded-Host: a.invalid\r\nX-Forwarded-Host: b.invalid\r\n" },
        .{ "client-xff-plain", "/mcp", "Host: 127.0.0.1\r\nX-Forwarded-For: 198.51.100.1\r\n" },
    };
    for (cases) |c| {
        const path = if (c[1].len == 0) std.fmt.allocPrint(gpa, "/mcp/{s}", .{secret}) catch return else c[1];
        const code = request(gpa, addr, path, c[2]) catch 0;
        out.print(gpa, "{s} {d}\n", .{ c[0], code }) catch return;
    }
    std.fs.cwd().writeFile(.{ .sub_path = file, .data = out.items }) catch {};
}

fn request(gpa: std.mem.Allocator, addr: std.net.Address, path: []const u8, headers: []const u8) !u16 {
    const s = try std.net.tcpConnectToAddress(addr);
    defer s.close();
    // Like ngrok and cloudflared: the proxy appends its own X-Forwarded-For
    // line, a second one when the client already sent one.
    const msg = try std.fmt.allocPrint(gpa, "POST {s} HTTP/1.1\r\n{s}X-Forwarded-For: 203.0.113.7\r\nContent-Type: application/json\r\nAccept: application/json, text/event-stream\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n{s}", .{ path, headers, ping.len, ping });
    send(s.handle, msg);
    var buf: [256]u8 = undefined;
    const n = recv(s.handle, &buf);
    if (n < 12) return error.NoReply;
    return std.fmt.parseInt(u16, buf[9..12], 10);
}
