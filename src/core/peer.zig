//! Which program is on the other end of a loopback TCP connection.
//!
//! Defence in depth for the local listener: a connection from a tunnel
//! program (cloudflared, ngrok, ssh for pinggy, ...) carries internet
//! traffic even when its headers look local, for example a permanent
//! Cloudflare tunnel whose dashboard still points at the local port.

const std = @import("std");
const netproc = @import("netproc.zig");
const os = @import("os.zig");

/// Programs that bring internet traffic to a local port.
/// Names without ".exe": on Windows the suffix is dropped before comparing.
pub const tunnel_programs = [_][]const u8{
    "cloudflared", "ngrok",    "ssh",      "plink",     "frpc",
    "bore",        "zrok",     "lt",       "tailscaled", "tailscale",
    "devtunnel",   "expose",   "loophole", "tunnelto",  "localxpose",
    "fake-cloudflared", "fake-ngrok",
};

pub fn isTunnelProgram(name0: []const u8) bool {
    var name = name0;
    if (name.len > 4 and std.ascii.eqlIgnoreCase(name[name.len - 4 ..], ".exe")) name = name[0 .. name.len - 4];
    for (tunnel_programs) |p| if (std.ascii.eqlIgnoreCase(name, p)) return true;
    return false;
}

/// PID owning the client end (`peer`) of a connection to us, IPv4 only.
pub fn ownerPid(peer: std.net.Address) ?u32 {
    if (peer.any.family != std.posix.AF.INET) return null;
    return netproc.tcpOwnerPid(.connection, peer.in.sa.addr, peer.getPort());
}

/// File name of the process (e.g. "ngrok.exe"), into `buf`.
pub const processName = netproc.processName;

/// True when the client of this loopback connection is a tunnel program,
/// or when it cannot be told (fail closed).
pub fn fromTunnelProgram(peer: std.net.Address) bool {
    const pid = ownerPid(peer) orelse return true;
    return fromPid(pid);
}

fn fromPid(pid: u32) bool {
    if (pid == os.pid()) return false;
    var nb: [256]u8 = undefined;
    // Unknown name (gone, protected): fail closed, the request counts as remote.
    const name = processName(&nb, pid) orelse return true;
    return isTunnelProgram(name);
}

test "peer: our own loopback connection is found and is not a tunnel program" {
    const addr = try std.net.Address.parseIp("127.0.0.1", 0);
    var srv = try addr.listen(.{});
    defer srv.deinit();
    const c = try std.net.tcpConnectToAddress(srv.listen_address);
    defer c.close();
    const conn = try srv.accept();
    defer conn.stream.close();
    try std.testing.expectEqual(@as(?u32, os.pid()), ownerPid(conn.address));
    try std.testing.expect(!fromTunnelProgram(conn.address));
    try std.testing.expect(isTunnelProgram("NGROK.EXE"));
    try std.testing.expect(isTunnelProgram("cloudflared"));
    try std.testing.expect(!isTunnelProgram("python.exe"));
    try std.testing.expect(!isTunnelProgram("sshd"));
    // A process whose name cannot be read counts as a tunnel program (remote).
    try std.testing.expect(fromPid(0xFFFFFFF0));
}
