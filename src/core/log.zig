//! Logging: everything goes to `<state>\logs\devspace.log` (secrets masked);
//! front-ends subscribe as sinks and decide what to show:
//!   status  one short line per state change (console and GUI always show it)
//!   err     an error line (always shown)
//!   detail  verbose information (shown only with --verbose / GUI "Details")
//!   raw     provider output, masked, prefixed with its source (verbose only)
//! L5: raw provider output and details never reach the console by default.
//! L6: sinks are called after the lock is released.

const std = @import("std");

pub const Level = enum { status, err, detail, raw, activity };

pub const Sink = struct {
    ctx: *anyopaque,
    func: *const fn (ctx: *anyopaque, level: Level, line: []const u8) void,
};

const max_sinks = 4;
const max_secrets = 8;

var mutex: std.Thread.Mutex = .{};
var file: ?std.fs.File = null;
var sinks: [max_sinks]?Sink = .{null} ** max_sinks;
var secrets: [max_secrets][]const u8 = undefined;
var secret_count: usize = 0;
var secret_store: [max_secrets][256]u8 = undefined;

extern "kernel32" fn CreateMutexW(?*anyopaque, std.os.windows.BOOL, [*:0]const u16) callconv(.winapi) ?std.os.windows.HANDLE;
var folder_mutex: ?std.os.windows.HANDLE = null;

/// True when no other process writes devspace.log in this folder (a named
/// mutex per folder, held until the process ends).
fn ownLogFolder(dir_path: []const u8) bool {
    var full_buf: [std.fs.max_path_bytes]u8 = undefined;
    const full = std.fs.cwd().realpath(dir_path, &full_buf) catch dir_path;
    var lower_buf: [std.fs.max_path_bytes]u8 = undefined;
    const lower = std.ascii.lowerString(lower_buf[0..full.len], full);
    var nb: [64]u8 = undefined;
    const name = std.fmt.bufPrint(&nb, "Local\\DevSpaceLog-{x}", .{std.hash.Wyhash.hash(0, lower)}) catch return true;
    var wb: [64]u16 = undefined;
    const n = std.unicode.utf8ToUtf16Le(&wb, name) catch return true;
    wb[n] = 0;
    if (folder_mutex) |h| std.os.windows.CloseHandle(h);
    const h = CreateMutexW(null, 0, wb[0..n :0].ptr) orelse return true;
    folder_mutex = h;
    return std.os.windows.GetLastError() != .ALREADY_EXISTS;
}

/// Opens the log file (the previous run is kept as devspace.log.1).
pub fn open(state_dir: []const u8) !void {
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const dir_path = try std.fmt.bufPrint(&buf, "{s}{c}logs", .{ state_dir, std.fs.path.sep });
    try std.fs.cwd().makePath(dir_path);
    var dir = try std.fs.cwd().openDir(dir_path, .{});
    defer dir.close();
    // Another DevSpace with the same settings may be writing devspace.log
    // (it holds a named mutex for this folder): then this run writes
    // devspace-<pid>.log and leaves that one alone.
    var name: []const u8 = "devspace.log";
    var nb: [40]u8 = undefined;
    if (!ownLogFolder(dir_path)) name = std.fmt.bufPrint(&nb, "devspace-{d}.log", .{std.os.windows.GetCurrentProcessId()}) catch "devspace-2.log";
    if (std.mem.eql(u8, name, "devspace.log")) dir.rename("devspace.log", "devspace.log.1") catch {};
    const f = try dir.createFile(name, .{ .truncate = true });
    mutex.lock();
    defer mutex.unlock();
    file = f;
}

pub fn close() void {
    mutex.lock();
    defer mutex.unlock();
    if (file) |f| f.close();
    file = null;
}

pub fn addSink(s: Sink) void {
    mutex.lock();
    defer mutex.unlock();
    for (&sinks) |*slot| if (slot.* == null) {
        slot.* = s;
        return;
    };
}

pub fn removeSink(ctx: *anyopaque) void {
    mutex.lock();
    defer mutex.unlock();
    for (&sinks) |*slot| if (slot.*) |s| if (s.ctx == ctx) {
        slot.* = null;
    };
}

/// Registers a literal secret (a token) that must never appear in output.
pub fn addSecret(s: []const u8) void {
    if (s.len < 6 or s.len > 256) return;
    mutex.lock();
    defer mutex.unlock();
    if (secret_count == max_secrets) return;
    @memcpy(secret_store[secret_count][0..s.len], s);
    secrets[secret_count] = secret_store[secret_count][0..s.len];
    secret_count += 1;
}

pub fn status(comptime fmt: []const u8, args: anytype) void {
    emit(.status, null, fmt, args);
}
pub fn err(comptime fmt: []const u8, args: anytype) void {
    emit(.err, null, fmt, args);
}
pub fn detail(comptime fmt: []const u8, args: anytype) void {
    emit(.detail, null, fmt, args);
}
/// One tool call (activity.zig); always written to devspace.log.
pub fn activity(line: []const u8) void {
    emit(.activity, null, "{s}", .{line});
}
/// A line of provider output (`source` = ngrok, cloudflared, ...).
pub fn raw(source: []const u8, line: []const u8) void {
    emit(.raw, source, "{s}", .{line});
}

fn emit(level: Level, source: ?[]const u8, comptime fmt: []const u8, args: anytype) void {
    var buf: [4096]u8 = undefined;
    const msg = std.fmt.bufPrint(&buf, fmt, args) catch blk: {
        @memcpy(buf[buf.len - 3 ..], "...");
        break :blk buf[0..];
    };
    var masked_buf: [4096]u8 = undefined;
    var local_secrets: [max_secrets][]const u8 = undefined;
    var snapshot: [max_sinks]?Sink = undefined;
    var f: ?std.fs.File = null;
    {
        mutex.lock();
        defer mutex.unlock();
        for (0..secret_count) |i| local_secrets[i] = secrets[i];
        snapshot = sinks;
        f = file;
    }
    const line = mask(&masked_buf, msg, local_secrets[0..secret_count]);

    if (f) |fh| {
        var lb: [4200]u8 = undefined;
        const ts = timestamp();
        const text = std.fmt.bufPrint(&lb, "{s} [{s}] {s}\n", .{ ts.slice(), source orelse @tagName(level), line }) catch line;
        mutex.lock();
        fh.writeAll(text) catch {};
        mutex.unlock();
    }
    for (snapshot) |slot| if (slot) |s| s.func(s.ctx, level, line);
}

const Stamp = struct {
    b: [19]u8,
    fn slice(s: *const Stamp) []const u8 {
        return &s.b;
    }
};

/// Local wall-clock time "YYYY-MM-DD HH:MM:SS".
fn timestamp() Stamp {
    var st: SYSTEMTIME = undefined;
    GetLocalTime(&st);
    var s: Stamp = undefined;
    _ = std.fmt.bufPrint(&s.b, "{d:0>4}-{d:0>2}-{d:0>2} {d:0>2}:{d:0>2}:{d:0>2}", .{ st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond }) catch {};
    return s;
}
pub const SYSTEMTIME = extern struct { wYear: u16, wMonth: u16, wDayOfWeek: u16, wDay: u16, wHour: u16, wMinute: u16, wSecond: u16, wMilliseconds: u16 };
pub extern "kernel32" fn GetLocalTime(*SYSTEMTIME) callconv(.winapi) void;

/// Masks secrets (L10): registered literals, JWT-like `eyJ...` strings and
/// values after `token=`, `authtoken:`, `authtoken=`, `--authtoken `.
pub fn mask(out: []u8, in: []const u8, literal: []const []const u8) []const u8 {
    var w: usize = 0;
    var i: usize = 0;
    outer: while (i < in.len) {
        for (literal) |s| if (s.len > 0 and std.mem.startsWith(u8, in[i..], s)) {
            w = put(out, w, "[token hidden]");
            i += s.len;
            continue :outer;
        };
        if (std.mem.startsWith(u8, in[i..], "eyJ")) {
            var j = i + 3;
            while (j < in.len and isTokenChar(in[j])) j += 1;
            if (j - i >= 23) {
                w = put(out, w, "***");
                i = j;
                continue;
            }
        }
        for ([_][]const u8{ "authtoken=", "authtoken: ", "authtoken:", "--authtoken ", "token=", "TUNNEL_TOKEN=" }) |key| {
            if (i + key.len <= in.len and std.ascii.eqlIgnoreCase(in[i .. i + key.len], key)) {
                w = put(out, w, in[i .. i + key.len]);
                var j = i + key.len;
                if (j < in.len and in[j] == '"') j += 1;
                const start = j;
                while (j < in.len and isTokenChar(in[j])) j += 1;
                if (j > start) w = put(out, w, "***");
                if (j < in.len and in[j] == '"' and j > start) j += 1;
                i = j;
                continue :outer;
            }
        }
        w = put(out, w, in[i .. i + 1]);
        i += 1;
    }
    return out[0..w];
}

fn isTokenChar(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_' or c == '-' or c == '.' or c == '+' or c == '/' or c == '=';
}

fn put(out: []u8, w: usize, s: []const u8) usize {
    const n = @min(s.len, out.len - w);
    @memcpy(out[w .. w + n], s[0..n]);
    return w + n;
}

test "mask" {
    var buf: [256]u8 = undefined;
    try std.testing.expectEqualStrings("t=***", mask(&buf, "t=eyJhbGciOiJIUzI1NiIsInR5cCI6", &.{}));
    try std.testing.expectEqualStrings("authtoken=*** ok", mask(&buf, "authtoken=2abcDEF_123 ok", &.{}));
    try std.testing.expectEqualStrings("lvl=info token=*** x", mask(&buf, "lvl=info token=\"abc123\" x", &.{}));
    try std.testing.expectEqualStrings("use [token hidden] now", mask(&buf, "use S3CR3T-VALUE now", &.{"S3CR3T-VALUE"}));
    try std.testing.expectEqualStrings("no secrets here", mask(&buf, "no secrets here", &.{}));
}
