//! Which program is on the other end of a loopback TCP connection.
//!
//! Defence in depth for the local listener: a connection from a tunnel
//! program (cloudflared, ngrok, ssh for pinggy, ...) carries internet
//! traffic even when its headers look local, for example a permanent
//! Cloudflare tunnel whose dashboard still points at the local port.

const std = @import("std");
const windows = std.os.windows;

const MIB_TCPROW_OWNER_PID = extern struct { state: u32, local_addr: u32, local_port: u32, remote_addr: u32, remote_port: u32, pid: u32 };
extern "iphlpapi" fn GetExtendedTcpTable(?*anyopaque, *u32, windows.BOOL, u32, u32, u32) callconv(.winapi) u32;
extern "kernel32" fn OpenProcess(u32, windows.BOOL, u32) callconv(.winapi) ?windows.HANDLE;
extern "kernel32" fn QueryFullProcessImageNameW(windows.HANDLE, u32, [*]u16, *u32) callconv(.winapi) windows.BOOL;

/// Programs that bring internet traffic to a local port.
pub const tunnel_programs = [_][]const u8{
    "cloudflared.exe", "ngrok.exe",   "ssh.exe",    "plink.exe",     "frpc.exe",
    "bore.exe",        "zrok.exe",    "lt.exe",     "tailscaled.exe", "tailscale.exe",
    "devtunnel.exe",   "expose.exe",  "loophole.exe", "tunnelto.exe", "localxpose.exe",
    "fake-cloudflared.exe", "fake-ngrok.exe",
};

pub fn isTunnelProgram(name: []const u8) bool {
    for (tunnel_programs) |p| if (std.ascii.eqlIgnoreCase(name, p)) return true;
    return false;
}

/// PID owning the client end (`peer`) of a connection to us, IPv4 only.
pub fn ownerPid(peer: std.net.Address) ?u32 {
    if (peer.any.family != std.posix.AF.INET) return null;
    var size: u32 = 0;
    const AF_INET = 2;
    const TCP_TABLE_OWNER_PID_CONNECTIONS = 4;
    _ = GetExtendedTcpTable(null, &size, 0, AF_INET, TCP_TABLE_OWNER_PID_CONNECTIONS, 0);
    if (size == 0) return null;
    const buf = std.heap.page_allocator.alignedAlloc(u8, .of(u32), size + 4096) catch return null;
    defer std.heap.page_allocator.free(buf);
    size = @intCast(buf.len);
    if (GetExtendedTcpTable(buf.ptr, &size, 0, AF_INET, TCP_TABLE_OWNER_PID_CONNECTIONS, 0) != 0) return null;
    const n = std.mem.bytesToValue(u32, buf[0..4]);
    const rows: [*]const MIB_TCPROW_OWNER_PID = @ptrCast(@alignCast(buf.ptr + 4));
    const want_port: u32 = std.mem.nativeToBig(u16, peer.getPort());
    for (rows[0..n]) |row| {
        if (row.local_addr == peer.in.sa.addr and (row.local_port & 0xFFFF) == want_port) return row.pid;
    }
    return null;
}

/// File name of the process (e.g. "ngrok.exe"), into `buf`.
pub fn processName(buf: []u8, pid: u32) ?[]const u8 {
    const PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
    const h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid) orelse return null;
    defer windows.CloseHandle(h);
    var w: [1024]u16 = undefined;
    var len: u32 = w.len;
    if (QueryFullProcessImageNameW(h, 0, &w, &len) == 0) return null;
    var tmp: [4096]u8 = undefined;
    const n = std.unicode.utf16LeToUtf8(&tmp, w[0..len]) catch return null;
    const base = std.fs.path.basename(tmp[0..n]);
    if (base.len > buf.len) return null;
    @memcpy(buf[0..base.len], base);
    return buf[0..base.len];
}

/// True when the client of this loopback connection is a tunnel program,
/// or when it cannot be told (fail closed).
pub fn fromTunnelProgram(peer: std.net.Address) bool {
    const pid = ownerPid(peer) orelse return true;
    return fromPid(pid);
}

fn fromPid(pid: u32) bool {
    if (pid == windows.GetCurrentProcessId()) return false;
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
    try std.testing.expectEqual(@as(?u32, windows.GetCurrentProcessId()), ownerPid(conn.address));
    try std.testing.expect(!fromTunnelProgram(conn.address));
    try std.testing.expect(isTunnelProgram("NGROK.EXE"));
    try std.testing.expect(!isTunnelProgram("python.exe"));
    // A process whose name cannot be read counts as a tunnel program (remote).
    try std.testing.expect(fromPid(0xFFFFFFF0));
}
