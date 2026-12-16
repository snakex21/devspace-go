//! The few operating-system calls the core needs outside the process runner,
//! for Windows and for POSIX (Linux, macOS). Everything else picks a side
//! with `is_windows` at compile time, so Windows code is never analyzed on
//! the other systems and the other way round.

const std = @import("std");
const builtin = @import("builtin");

pub const is_windows = builtin.os.tag == .windows;
pub const is_macos = builtin.os.tag.isDarwin();
pub const is_linux = builtin.os.tag == .linux;

/// Calendar time in the local time zone (the fields Windows' SYSTEMTIME has).
pub const LocalTime = extern struct { wYear: u16, wMonth: u16, wDayOfWeek: u16, wDay: u16, wHour: u16, wMinute: u16, wSecond: u16, wMilliseconds: u16 };

extern "kernel32" fn GetLocalTime(*LocalTime) callconv(.winapi) void;

const tm = extern struct {
    tm_sec: c_int,
    tm_min: c_int,
    tm_hour: c_int,
    tm_mday: c_int,
    tm_mon: c_int,
    tm_year: c_int,
    tm_wday: c_int,
    tm_yday: c_int,
    tm_isdst: c_int,
    tm_gmtoff: c_long,
    tm_zone: ?[*:0]const u8,
};
extern "c" fn localtime_r(t: *const i64, out: *tm) ?*tm;

pub fn localTime() LocalTime {
    if (is_windows) {
        var st: LocalTime = undefined;
        GetLocalTime(&st);
        return st;
    }
    return localTimeAt(std.time.milliTimestamp());
}

const FILETIME = extern struct { lo: u32, hi: u32 };
extern "kernel32" fn FileTimeToSystemTime(*const FILETIME, *LocalTime) callconv(.winapi) i32;
extern "kernel32" fn SystemTimeToTzSpecificLocalTime(?*anyopaque, *const LocalTime, *LocalTime) callconv(.winapi) i32;

/// Local calendar time of a Unix time in milliseconds.
pub fn localTimeAt(ms: i64) LocalTime {
    if (is_windows) {
        const ticks: i128 = @as(i128, ms) * 10_000 + 116444736000000000;
        const t: u64 = @intCast(@max(ticks, 0));
        const ft: FILETIME = .{ .lo = @truncate(t), .hi = @truncate(t >> 32) };
        var utc: LocalTime = undefined;
        var local: LocalTime = undefined;
        if (FileTimeToSystemTime(&ft, &utc) == 0 or SystemTimeToTzSpecificLocalTime(null, &utc, &local) == 0) return std.mem.zeroes(LocalTime);
        return local;
    }
    const secs: i64 = @divFloor(ms, 1000);
    var t: tm = undefined;
    if (localtime_r(&secs, &t) == null) return std.mem.zeroes(LocalTime);
    return .{
        .wYear = @intCast(t.tm_year + 1900),
        .wMonth = @intCast(t.tm_mon + 1),
        .wDayOfWeek = @intCast(t.tm_wday),
        .wDay = @intCast(t.tm_mday),
        .wHour = @intCast(t.tm_hour),
        .wMinute = @intCast(t.tm_min),
        .wSecond = @intCast(t.tm_sec),
        .wMilliseconds = @intCast(@mod(ms, 1000)),
    };
}

pub fn pid() u32 {
    if (is_windows) return std.os.windows.GetCurrentProcessId();
    return @intCast(std.c.getpid());
}

/// The user's home folder ("" when unknown).
/// Create flags for files that may hold a secret (settings, tokens): owner
/// only on POSIX (Windows: the folder's permissions apply).
pub const private_file: std.fs.File.CreateFlags = if (is_windows) .{} else .{ .mode = 0o600 };

/// makePath, and on POSIX the last folder made owner-only (0700): the
/// state and settings folders hold tokens.
pub fn makePrivateDir(path: []const u8) !void {
    try std.fs.cwd().makePath(path);
    if (is_windows) return;
    var d = try std.fs.cwd().openDir(path, .{ .no_follow = true });
    defer d.close();
    // Someone else's folder (made in advance in a shared place) is never
    // used: they could read or replace what DevSpace keeps there.
    const st = try std.posix.fstat(d.fd);
    if (st.uid != uid()) return error.NotOwner;
    try d.chmod(0o700);
}

/// DevSpace's private state folder (0700 on POSIX), once the service has
/// made it; job files and the port lock live there.
var state_dir_buf: [std.fs.max_path_bytes]u8 = undefined;
var state_dir_len: usize = 0;

pub fn setStateDir(path: []const u8) void {
    if (path.len > state_dir_buf.len) return;
    @memcpy(state_dir_buf[0..path.len], path);
    state_dir_len = path.len;
}

/// The state folder, or (before the service set it, e.g. in unit tests) a
/// private per-user folder in the temp folder; null if neither is usable.
pub fn stateDir(buf: []u8) ?[]const u8 {
    if (state_dir_len > 0) return state_dir_buf[0..state_dir_len];
    var tb: [std.fs.max_path_bytes]u8 = undefined;
    const p = std.fmt.bufPrint(buf, "{s}/devspace-{d}", .{ tempDir(&tb), uid() }) catch return null;
    makePrivateDir(p) catch return null;
    return p;
}

/// The user id on POSIX (0 on Windows); keeps per-user temp files apart.
pub fn uid() u32 {
    if (is_windows) return 0;
    return std.posix.getuid();
}

/// The temp folder: %TEMP% / $TMPDIR, else /tmp.
pub fn tempDir(buf: []u8) []const u8 {
    const name = if (is_windows) "TEMP" else "TMPDIR";
    const v = envGet(buf, name) orelse return if (is_windows) "C:\\Windows\\Temp" else "/tmp";
    var t = v;
    while (t.len > 1 and (t[t.len - 1] == '/' or t[t.len - 1] == '\\')) t = t[0 .. t.len - 1];
    return t;
}

/// An environment variable copied into `buf` (null when unset or too long).
pub fn envGet(buf: []u8, name: []const u8) ?[]const u8 {
    var fba = std.heap.FixedBufferAllocator.init(buf);
    const v = std.process.getEnvVarOwned(fba.allocator(), name) catch return null;
    if (v.len == 0) return null;
    return v;
}

pub fn home(buf: []u8) []const u8 {
    const name = if (is_windows) "USERPROFILE" else "HOME";
    var fba = std.heap.FixedBufferAllocator.init(buf);
    return std.process.getEnvVarOwned(fba.allocator(), name) catch "";
}

// ------------------------------------------------------------ folder locks

/// A lock held until the process ends (or `release`): a named mutex on
/// Windows, an flock'ed file on POSIX. `name` is a short identifier; on
/// POSIX the lock file is `<dir>/.lock-<name>` (dir: a folder of ours).
pub const Lock = struct {
    handle: if (is_windows) ?std.os.windows.HANDLE else ?std.posix.fd_t = null,

    pub fn release(l: *Lock) void {
        if (l.handle) |h| {
            if (is_windows) std.os.windows.CloseHandle(h) else std.posix.close(h);
        }
        l.handle = null;
    }
};

extern "kernel32" fn CreateMutexW(?*anyopaque, std.os.windows.BOOL, [*:0]const u16) callconv(.winapi) ?std.os.windows.HANDLE;

pub const LockResult = enum { owned, taken, unavailable };

/// Windows: `Local\<name>`; POSIX: `<dir>/<file>` locked with flock.
pub fn tryLock(l: *Lock, name: []const u8, dir: []const u8, file: []const u8) LockResult {
    l.release();
    if (is_windows) {
        var wb: [128]u16 = undefined;
        const n = std.unicode.utf8ToUtf16Le(&wb, name) catch return .unavailable;
        if (n >= wb.len) return .unavailable;
        wb[n] = 0;
        const h = CreateMutexW(null, 0, wb[0..n :0].ptr) orelse return .unavailable;
        l.handle = h;
        return if (std.os.windows.GetLastError() == .ALREADY_EXISTS) .taken else .owned;
    }
    var pb: [std.fs.max_path_bytes]u8 = undefined;
    const p = std.fmt.bufPrint(&pb, "{s}/{s}", .{ dir, file }) catch return .unavailable;
    const f = std.fs.cwd().createFile(p, .{ .truncate = false }) catch return .unavailable;
    std.posix.flock(f.handle, std.posix.LOCK.EX | std.posix.LOCK.NB) catch {
        f.close();
        return .taken;
    };
    l.handle = f.handle;
    return .owned;
}

// ------------------------------------------------------------ events

/// A manual-reset event: a Windows event handle, or a flag on POSIX.
pub const Event = if (is_windows) std.os.windows.HANDLE else *PosixEvent;
pub const PosixEvent = struct { flag: std.atomic.Value(bool) = .init(false) };

extern "kernel32" fn CreateEventW(?*anyopaque, std.os.windows.BOOL, std.os.windows.BOOL, ?[*:0]const u16) callconv(.winapi) ?std.os.windows.HANDLE;
extern "kernel32" fn SetEvent(std.os.windows.HANDLE) callconv(.winapi) std.os.windows.BOOL;
extern "kernel32" fn WaitForSingleObject(std.os.windows.HANDLE, u32) callconv(.winapi) u32;

pub fn eventCreate() !Event {
    if (is_windows) return CreateEventW(null, 1, 0, null) orelse error.EventFailed;
    const e = try std.heap.page_allocator.create(PosixEvent);
    e.* = .{};
    return e;
}

pub fn eventSet(e: Event) void {
    if (is_windows) _ = SetEvent(e) else e.flag.store(true, .release);
}

pub fn eventIsSet(e: Event) bool {
    if (is_windows) return WaitForSingleObject(e, 0) == 0;
    return e.flag.load(.acquire);
}

/// Waits up to `ms` for the event; true when it is set.
pub fn eventWait(e: Event, ms: u32) bool {
    if (is_windows) return WaitForSingleObject(e, ms) == 0;
    var waited: u32 = 0;
    while (!e.flag.load(.acquire)) {
        if (waited >= ms) return false;
        std.Thread.sleep(10 * std.time.ns_per_ms);
        waited += 10;
    }
    return true;
}

pub fn eventDestroy(e: Event) void {
    if (is_windows) std.os.windows.CloseHandle(e) else std.heap.page_allocator.destroy(e);
}

// ------------------------------------------------------------ sockets

/// send/recv on a socket (std.net.Stream.read uses ReadFile on Windows,
/// which fails on these sockets). Negative on error.
pub fn sockSend(sock: Socket, data: []const u8) isize {
    if (is_windows) return ws2.send(sock, data.ptr, @intCast(data.len), 0);
    return std.c.send(sock, data.ptr, data.len, 0);
}
pub fn sockRecv(sock: Socket, buf: []u8) isize {
    if (is_windows) return ws2.recv(sock, buf.ptr, @intCast(buf.len), 0);
    return std.c.recv(sock, buf.ptr, buf.len, 0);
}

const ws2 = std.os.windows.ws2_32;
pub const Socket = std.net.Stream.Handle;

pub const PollResult = enum { timeout, readable, closed };

/// Waits up to `ms` for data (or the end) on a socket.
pub fn pollSocket(sock: Socket, ms: i32) PollResult {
    if (is_windows) {
        var fds = [_]ws2.pollfd{.{ .fd = sock, .events = ws2.POLL.RDNORM, .revents = 0 }};
        const n = ws2.WSAPoll(&fds, 1, ms);
        if (n == 0) return .timeout;
        if (n < 0 or (fds[0].revents & (ws2.POLL.HUP | ws2.POLL.ERR | ws2.POLL.NVAL)) != 0) return .closed;
        return .readable;
    }
    var fds = [_]std.posix.pollfd{.{ .fd = sock, .events = std.posix.POLL.IN, .revents = 0 }};
    const n = std.posix.poll(&fds, ms) catch return .closed;
    if (n == 0) return .timeout;
    if ((fds[0].revents & (std.posix.POLL.ERR | std.posix.POLL.NVAL)) != 0) return .closed;
    if ((fds[0].revents & std.posix.POLL.HUP) != 0 and (fds[0].revents & std.posix.POLL.IN) == 0) return .closed;
    return .readable;
}

/// True when the peer has closed (a 1-byte peek reads 0 or fails).
pub fn peerClosed(sock: Socket) bool {
    var b: [1]u8 = undefined;
    if (is_windows) {
        const r = ws2.recv(sock, &b, 1, ws2.MSG.PEEK);
        return r == 0 or r == ws2.SOCKET_ERROR;
    }
    const r = std.c.recv(sock, &b, 1, std.posix.MSG.PEEK | std.posix.MSG.DONTWAIT);
    if (r == 0) return true;
    if (r < 0) return std.posix.errno(r) != .AGAIN;
    return false;
}

/// Ends both directions of a socket another thread may be blocked on.
pub fn shutdownSocket(sock: Socket) void {
    if (is_windows) _ = ws2.shutdown(sock, ws2.SD_BOTH) else _ = std.c.shutdown(sock, 2);
}

/// Socket handles as a nonzero usize (for atomics) and back.
pub fn sockToUsize(sock: Socket) usize {
    return if (is_windows) @intFromPtr(sock) else @as(usize, @intCast(sock)) + 1;
}
pub fn sockFromUsize(v: usize) Socket {
    return if (is_windows) @ptrFromInt(v) else @intCast(v - 1);
}

/// Receive/send timeouts on a socket, in milliseconds.
pub fn setSocketTimeouts(sock: Socket, ms: u32) void {
    if (is_windows) {
        _ = ws2.setsockopt(sock, ws2.SOL.SOCKET, ws2.SO.RCVTIMEO, std.mem.asBytes(&ms), 4);
        _ = ws2.setsockopt(sock, ws2.SOL.SOCKET, ws2.SO.SNDTIMEO, std.mem.asBytes(&ms), 4);
        return;
    }
    const tv: std.posix.timeval = .{ .sec = @intCast(ms / 1000), .usec = @intCast((ms % 1000) * 1000) };
    std.posix.setsockopt(sock, std.posix.SOL.SOCKET, std.posix.SO.RCVTIMEO, std.mem.asBytes(&tv)) catch {};
    std.posix.setsockopt(sock, std.posix.SOL.SOCKET, std.posix.SO.SNDTIMEO, std.mem.asBytes(&tv)) catch {};
}

test "local time is sane" {
    const t = localTime();
    try std.testing.expect(t.wYear >= 2024 and t.wMonth >= 1 and t.wMonth <= 12);
}
