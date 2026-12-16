//! Which process owns a TCP socket, and what that process is called.
//!
//! Windows: GetExtendedTcpTable + QueryFullProcessImageNameW.
//! Linux: /proc/net/tcp{,6} gives the socket inode, /proc/<pid>/fd the
//! process that holds it, /proc/<pid>/exe its program.
//! macOS: libproc (proc_listallpids, proc_pidinfo, proc_pidfdinfo,
//! proc_pidpath).
//! Every function returns null when it cannot tell (another user's
//! process, a protected process, the socket is gone); callers decide
//! what that means (peer.zig fails closed).

const std = @import("std");
const builtin = @import("builtin");
const os = @import("os.zig");

pub const Kind = enum { listener, connection };

/// PID owning the IPv4 TCP socket bound to `addr:port` (`addr` as in
/// `sockaddr_in.sin_addr`, i.e. network order; ignored for listeners).
pub fn tcpOwnerPid(kind: Kind, addr: u32, port: u16) ?u32 {
    if (os.is_windows) return windowsOwner(kind, addr, port);
    if (os.is_linux) return linuxOwner(kind, addr, port);
    if (os.is_macos) return macOwner(kind, addr, port);
    return null;
}

/// File name of the process's program (e.g. "ngrok.exe", "cloudflared").
pub fn processName(buf: []u8, pid: u32) ?[]const u8 {
    var tmp: [4096]u8 = undefined;
    const full = processPath(&tmp, pid) orelse return null;
    const base = std.fs.path.basename(full);
    if (base.len == 0 or base.len > buf.len) return null;
    @memcpy(buf[0..base.len], base);
    return buf[0..base.len];
}

/// Full path of the process's program, into `buf`.
pub fn processPath(buf: []u8, pid: u32) ?[]const u8 {
    if (os.is_windows) {
        const windows = std.os.windows;
        const PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
        const h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid) orelse return null;
        defer windows.CloseHandle(h);
        var w: [1024]u16 = undefined;
        var len: u32 = w.len;
        if (QueryFullProcessImageNameW(h, 0, &w, &len) == 0) return null;
        const n = std.unicode.utf16LeToUtf8(buf, w[0..len]) catch return null;
        return buf[0..n];
    }
    if (os.is_linux) {
        var pb: [64]u8 = undefined;
        const p = std.fmt.bufPrint(&pb, "/proc/{d}/exe", .{pid}) catch return null;
        if (buf.len < std.fs.max_path_bytes) return null;
        const t = std.fs.readLinkAbsolute(p, buf[0..std.fs.max_path_bytes]) catch return null;
        // A replaced program reads "/path/prog (deleted)": the name still counts.
        const suffix = " (deleted)";
        return if (std.mem.endsWith(u8, t, suffix)) t[0 .. t.len - suffix.len] else t;
    }
    if (os.is_macos) {
        if (buf.len < 4096 or pid > std.math.maxInt(c_int)) return null;
        const n = proc_pidpath(@intCast(pid), buf.ptr, 4096);
        if (n <= 0) return null;
        return buf[0..@intCast(n)];
    }
    return null;
}

// ------------------------------------------------------------ Windows

const MIB_TCPROW_OWNER_PID = extern struct { state: u32, local_addr: u32, local_port: u32, remote_addr: u32, remote_port: u32, pid: u32 };
extern "iphlpapi" fn GetExtendedTcpTable(?*anyopaque, *u32, std.os.windows.BOOL, u32, u32, u32) callconv(.winapi) u32;
extern "kernel32" fn OpenProcess(u32, std.os.windows.BOOL, u32) callconv(.winapi) ?std.os.windows.HANDLE;
extern "kernel32" fn QueryFullProcessImageNameW(std.os.windows.HANDLE, u32, [*]u16, *u32) callconv(.winapi) std.os.windows.BOOL;

fn windowsOwner(kind: Kind, addr: u32, port: u16) ?u32 {
    const AF_INET = 2;
    const table: u32 = switch (kind) {
        .listener => 3, // TCP_TABLE_OWNER_PID_LISTENER
        .connection => 4, // TCP_TABLE_OWNER_PID_CONNECTIONS
    };
    var size: u32 = 0;
    _ = GetExtendedTcpTable(null, &size, 0, AF_INET, table, 0);
    if (size == 0) return null;
    const buf = std.heap.page_allocator.alignedAlloc(u8, .of(u32), size + 4096) catch return null;
    defer std.heap.page_allocator.free(buf);
    size = @intCast(buf.len);
    if (GetExtendedTcpTable(buf.ptr, &size, 0, AF_INET, table, 0) != 0) return null;
    const n = std.mem.bytesToValue(u32, buf[0..4]);
    const rows: [*]const MIB_TCPROW_OWNER_PID = @ptrCast(@alignCast(buf.ptr + 4));
    const want_port: u32 = std.mem.nativeToBig(u16, port);
    for (rows[0..n]) |row| {
        if ((row.local_port & 0xFFFF) != want_port) continue;
        if (kind == .connection and row.local_addr != addr) continue;
        return row.pid;
    }
    return null;
}

// ------------------------------------------------------------ Linux

fn linuxOwner(kind: Kind, addr: u32, port: u16) ?u32 {
    const inode = linuxInode("/proc/net/tcp", kind, addr, port) orelse
        linuxInode("/proc/net/tcp6", kind, addr, port) orelse return null;
    return linuxInodePid(inode);
}

/// The socket inode of the matching row of /proc/net/tcp or tcp6.
fn linuxInode(path: []const u8, kind: Kind, addr: u32, port: u16) ?u64 {
    const f = std.fs.openFileAbsolute(path, .{}) catch return null;
    defer f.close();
    const data = f.readToEndAlloc(std.heap.page_allocator, 64 << 20) catch return null;
    defer std.heap.page_allocator.free(data);
    var lines = std.mem.splitScalar(u8, data, '\n');
    _ = lines.next(); // header
    while (lines.next()) |line| {
        var it = std.mem.tokenizeAny(u8, line, " \t");
        _ = it.next() orelse continue; // "sl:"
        const local = it.next() orelse continue;
        _ = it.next() orelse continue; // remote
        const st = it.next() orelse continue;
        for (0..5) |_| _ = it.next() orelse continue; // tx:rx tr:when retrnsmt uid timeout
        const inode_s = it.next() orelse continue;
        const colon = std.mem.indexOfScalar(u8, local, ':') orelse continue;
        const lport = std.fmt.parseInt(u16, local[colon + 1 ..], 16) catch continue;
        if (lport != port) continue;
        const listening = std.mem.eql(u8, st, "0A");
        if (kind == .listener) {
            if (!listening) continue;
        } else {
            if (listening) continue;
            const a = local[0..colon];
            // IPv4: the raw sin_addr printed as a native u32. IPv6: four
            // such words; an IPv4-mapped address ends in ffff:a.b.c.d.
            const v4 = if (a.len == 8) a else if (a.len == 32 and std.mem.eql(u8, a[0..16], "0000000000000000") and
                (std.ascii.eqlIgnoreCase(a[16..24], "FFFF0000") or std.ascii.eqlIgnoreCase(a[16..24], "0000FFFF"))) a[24..32] else continue;
            const got = std.fmt.parseInt(u32, v4, 16) catch continue;
            if (got != addr) continue;
        }
        const inode = std.fmt.parseInt(u64, inode_s, 10) catch continue;
        if (inode == 0) continue; // TIME_WAIT rows belong to nobody
        return inode;
    }
    return null;
}

/// Processes that recently held a looked-up socket: the tunnel program
/// makes almost every local connection, so its descriptors are checked
/// first and the full /proc scan runs only on a miss.
var owner_cache_mutex: std.Thread.Mutex = .{};
var owner_cache: [8]u32 = @splat(0);
var owner_cache_next: usize = 0;

/// The process holding socket `inode` (only processes we may inspect).
fn linuxInodePid(inode: u64) ?u32 {
    var want_b: [48]u8 = undefined;
    const want = std.fmt.bufPrint(&want_b, "socket:[{d}]", .{inode}) catch return null;
    var proc = std.fs.openDirAbsolute("/proc", .{ .iterate = true }) catch return null;
    defer proc.close();
    var cached: [owner_cache.len]u32 = undefined;
    {
        owner_cache_mutex.lock();
        defer owner_cache_mutex.unlock();
        cached = owner_cache;
    }
    for (cached) |pid| if (pid != 0 and pidHolds(proc, pid, want)) return pid;
    var it = proc.iterate();
    while (it.next() catch null) |e| {
        const pid = std.fmt.parseInt(u32, e.name, 10) catch continue;
        if (pid == 0 or std.mem.indexOfScalar(u32, &cached, pid) != null) continue;
        if (!pidHolds(proc, pid, want)) continue;
        owner_cache_mutex.lock();
        defer owner_cache_mutex.unlock();
        owner_cache[owner_cache_next] = pid;
        owner_cache_next = (owner_cache_next + 1) % owner_cache.len;
        return pid;
    }
    return null;
}

/// True if one of `pid`'s descriptors is the socket named `want`.
fn pidHolds(proc: std.fs.Dir, pid: u32, want: []const u8) bool {
    var pb: [64]u8 = undefined;
    const fdp = std.fmt.bufPrint(&pb, "{d}/fd", .{pid}) catch return false;
    var fds = proc.openDir(fdp, .{ .iterate = true }) catch return false;
    defer fds.close();
    var fit = fds.iterate();
    while (fit.next() catch null) |fe| {
        var lb: [64]u8 = undefined;
        const t = fds.readLink(fe.name, &lb) catch continue;
        if (std.mem.eql(u8, t, want)) return true;
    }
    return false;
}

// ------------------------------------------------------------ macOS

extern "c" fn proc_listallpids(buffer: ?*anyopaque, buffersize: c_int) c_int;
extern "c" fn proc_pidinfo(pid: c_int, flavor: c_int, arg: u64, buffer: ?*anyopaque, buffersize: c_int) c_int;
extern "c" fn proc_pidfdinfo(pid: c_int, fd: c_int, flavor: c_int, buffer: ?*anyopaque, buffersize: c_int) c_int;
extern "c" fn proc_pidpath(pid: c_int, buffer: [*]u8, buffersize: u32) c_int;

// <sys/proc_info.h>, only as far as the fields read here.
const proc_fdinfo = extern struct { fd: i32, fdtype: u32 };
const proc_fileinfo = extern struct { openflags: u32, status: u32, offset: i64, type: i32, guardflags: u32 };
const vinfo_stat = extern struct { dev: u32, mode: u16, nlink: u16, ino: u64, uid: u32, gid: u32, times: [8]i64, size: i64, blocks: i64, blksize: i32, flags: u32, gen: u32, rdev: u32, qspare: [2]i64 };
const sockbuf_info = extern struct { cc: u32, hiwat: u32, mbcnt: u32, mbmax: u32, lowat: u32, flags: i16, timeo: i16 };
const in_sockinfo = extern struct {
    fport: i32,
    lport: i32,
    gencnt: u64,
    flags: u32,
    flow: u32,
    vflag: u8,
    ip_ttl: u8,
    rfu_1: u32,
    faddr: [16]u8 align(4), // union { in4in6_addr; in6_addr }
    laddr: [16]u8 align(4),
    v4_tos: u8, // insi_v4
    v6: extern struct { hlim: u8, cksum: i32, ifindex: u16, hops: i16 }, // insi_v6
};
const tcp_sockinfo = extern struct { ini: in_sockinfo, state: i32, timer: [4]i32, mss: i32, flags: u32, rfu_1: u32, tp: u64 };
const socket_info = extern struct {
    stat: vinfo_stat,
    so: u64,
    pcb: u64,
    type: i32,
    protocol: i32,
    family: i32,
    options: i16,
    linger: i16,
    state: i16,
    qlen: i16,
    incqlen: i16,
    qlimit: i16,
    timeo: i16,
    err: u16,
    oobmark: u32,
    rcv: sockbuf_info,
    snd: sockbuf_info,
    kind: i32,
    rfu_1: u32,
    proto: extern union { tcp: tcp_sockinfo, largest: [528]u8 }, // soi_proto; un_sockinfo is the largest
};
const socket_fdinfo = extern struct { pfi: proc_fileinfo, psi: socket_info };

// The values of the SDK's <sys/proc_info.h> (checked with clang's
// sizeof/offsetof for aarch64-macos and x86_64-macos); a wrong layout
// would read the state and the address from the wrong bytes.
comptime {
    const ok = @sizeOf(proc_fdinfo) == 8 and @sizeOf(proc_fileinfo) == 24 and
        @sizeOf(vinfo_stat) == 136 and @sizeOf(sockbuf_info) == 24 and
        @sizeOf(in_sockinfo) == 80 and @offsetOf(in_sockinfo, "laddr") == 48 and
        @sizeOf(tcp_sockinfo) == 120 and @offsetOf(tcp_sockinfo, "state") == 80 and
        @offsetOf(socket_info, "kind") == 232 and @offsetOf(socket_info, "proto") == 240 and
        @sizeOf(socket_info) == 768 and @sizeOf(socket_fdinfo) == 792;
    if (!ok) @compileError("libproc struct layout differs from <sys/proc_info.h>");
}

fn macOwner(kind: Kind, addr: u32, port: u16) ?u32 {
    const PROC_PIDLISTFDS = 1;
    const PROC_PIDFDSOCKETINFO = 3;
    const PROX_FDTYPE_SOCKET = 2;
    const SOCKINFO_TCP = 2;
    const INI_IPV4 = 0x1;
    const TSI_S_LISTEN = 1;
    const gpa = std.heap.page_allocator;
    const pids = gpa.alloc(c_int, 16384) catch return null;
    defer gpa.free(pids);
    const np = proc_listallpids(pids.ptr, @intCast(pids.len * @sizeOf(c_int)));
    if (np <= 0) return null;
    const fds = gpa.alloc(proc_fdinfo, 4096) catch return null;
    defer gpa.free(fds);
    // proc_pidfdinfo refuses a buffer smaller than the full socket_fdinfo.
    var info_buf: [4096]u8 align(8) = undefined;
    const want_port: i32 = std.mem.nativeToBig(u16, port);
    for (pids[0..@intCast(@min(np, pids.len))]) |pid| {
        if (pid <= 0) continue;
        const bytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, fds.ptr, @intCast(fds.len * @sizeOf(proc_fdinfo)));
        if (bytes <= 0) continue;
        const nfd: usize = @intCast(@divTrunc(bytes, @sizeOf(proc_fdinfo)));
        for (fds[0..nfd]) |fd| {
            if (fd.fdtype != PROX_FDTYPE_SOCKET) continue;
            if (proc_pidfdinfo(pid, fd.fd, PROC_PIDFDSOCKETINFO, &info_buf, info_buf.len) < @sizeOf(socket_fdinfo)) continue;
            const si: *const socket_fdinfo = @ptrCast(&info_buf);
            if (si.psi.kind != SOCKINFO_TCP) continue;
            const tcp = si.psi.proto.tcp;
            const ini = tcp.ini;
            if ((ini.lport & 0xFFFF) != want_port) continue;
            const state = tcp.state;
            if (kind == .listener) {
                if (state != TSI_S_LISTEN) continue;
            } else {
                if (state == TSI_S_LISTEN) continue;
                if (ini.vflag & INI_IPV4 == 0) continue;
                // in4in6_addr: 12 bytes of padding, then the IPv4 address.
                if (std.mem.bytesToValue(u32, ini.laddr[12..16]) != addr) continue;
            }
            return @intCast(pid);
        }
    }
    return null;
}

test "netproc: the owner of our own listener and connection is us" {
    const addr = try std.net.Address.parseIp("127.0.0.1", 0);
    var srv = try addr.listen(.{});
    defer srv.deinit();
    const port = srv.listen_address.getPort();
    try std.testing.expectEqual(@as(?u32, os.pid()), tcpOwnerPid(.listener, 0, port));
    const c = try std.net.tcpConnectToAddress(srv.listen_address);
    defer c.close();
    const conn = try srv.accept();
    defer conn.stream.close();
    try std.testing.expectEqual(@as(?u32, os.pid()), tcpOwnerPid(.connection, conn.address.in.sa.addr, conn.address.getPort()));
    var nb: [256]u8 = undefined;
    try std.testing.expect(processName(&nb, os.pid()) != null);
    try std.testing.expect(processName(&nb, 0x7FFFFFF0) == null);
}

test "netproc: repeated lookups (Linux: the owner cache; timings printed)" {
    const addr = try std.net.Address.parseIp("127.0.0.1", 0);
    var srv = try addr.listen(.{});
    defer srv.deinit();
    if (os.is_linux) owner_cache = @splat(0); // the first lookup scans /proc
    var timer = try std.time.Timer.start();
    var first: u64 = 0;
    var rest: u64 = 0;
    var i: usize = 0;
    while (i < 50) : (i += 1) {
        const c = try std.net.tcpConnectToAddress(srv.listen_address);
        defer c.close();
        const conn = try srv.accept();
        defer conn.stream.close();
        timer.reset();
        try std.testing.expectEqual(@as(?u32, os.pid()), tcpOwnerPid(.connection, conn.address.in.sa.addr, conn.address.getPort()));
        const t = timer.read();
        if (i == 0) first = t else rest += t;
    }
    std.debug.print("netproc lookup: first {d} us, then {d} us on average\n", .{ first / 1000, rest / 49 / 1000 });
}
