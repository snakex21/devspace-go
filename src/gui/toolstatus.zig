//! The status line under the tunnel program fields in Settings: where the
//! program is (the tunnel's own lookup, `tunnel_ngrok.locateProgram`) and its
//! version. `--version` runs once per file (cached by path, size and time),
//! in a background thread, without a window and with a short timeout; the
//! window is told to lay out again when the answer is in.

const std = @import("std");
const core = @import("devspace_core");
const wx = @import("wx.zig");

const i18n = core.i18n;
const gpa = std.heap.page_allocator;

pub const Tool = enum { ngrok, cloudflared, ssh };

pub const Tone = enum { good, bad };

pub const Line = struct {
    text: []const u8,
    tone: Tone,
    /// "How to get it" (only when nothing was found).
    hint: ?[]const u8 = null,
};

fn fileName(t: Tool) []const u8 {
    return switch (t) {
        .ngrok => "ngrok.exe",
        .cloudflared => "cloudflared.exe",
        .ssh => "ssh.exe",
    };
}

/// `explicit`: the path typed in the field ("" = find it). `probe`: the
/// path is settled, so its program may be run with --version (only .exe
/// files are ever run; otherwise only a cached version is shown).
/// `notify`: the window that gets `msg` when a version arrives.
pub fn describe(a: std.mem.Allocator, t: Tool, explicit: []const u8, exe_dir: []const u8, base_dir: []const u8, probe: bool, notify: ?wx.w.HWND, msg: u32) Line {
    var path: []const u8 = "";
    var in_path = false;
    if (explicit.len > 0) {
        const full = if (std.fs.path.isAbsolute(explicit)) explicit else std.fs.path.join(a, &.{ base_dir, explicit }) catch explicit;
        std.fs.cwd().access(full, .{}) catch return .{ .text = i18n.get("settings.tool_file_missing"), .tone = .bad };
        path = full;
    } else if (core.tunnel_ngrok.locateProgram(a, exe_dir, base_dir, fileName(t))) |f| {
        path = f.path;
        in_path = f.in_path;
    } else {
        return .{ .text = i18n.get("settings.tool_not_found"), .tone = .bad, .hint = i18n.get(switch (t) {
            .ngrok => "settings.tool_get_ngrok",
            .cloudflared => "settings.tool_get_cloudflared",
            .ssh => "settings.tool_get_ssh",
        }) };
    }
    const shown = relative(path, exe_dir) orelse relative(path, base_dir) orelse path;
    const where = i18n.t(a, if (in_path) "settings.tool_found_path" else "settings.tool_found", &.{shown});
    // ssh is never run (tests must not reach the real one; its version adds little).
    if (t == .ssh) return .{ .text = where, .tone = .good };
    const v = version(path, probe and std.ascii.endsWithIgnoreCase(path, ".exe"), notify, msg) orelse return .{ .text = where, .tone = .good };
    return .{ .text = i18n.t(a, "settings.tool_version", &.{ where, v }), .tone = .good };
}

fn relative(path: []const u8, dir: []const u8) ?[]const u8 {
    if (dir.len == 0 or path.len <= dir.len + 1 or !std.ascii.startsWithIgnoreCase(path, dir)) return null;
    if (path[dir.len] != '\\' and path[dir.len] != '/') return null;
    return path[dir.len + 1 ..];
}

// ------------------------------------------------------------ version cache

const Entry = struct {
    key: [600]u8 = undefined,
    key_len: usize = 0,
    ver: [64]u8 = undefined,
    ver_len: usize = 0,
    done: bool = false,
};

var mutex: std.Thread.Mutex = .{};
var cache: [8]Entry = @splat(.{});
var next_slot: usize = 0;

fn keyOf(buf: []u8, path: []const u8) ?[]const u8 {
    const st = std.fs.cwd().statFile(path) catch return null;
    return std.fmt.bufPrint(buf, "{s}|{d}|{d}", .{ path, st.size, st.mtime }) catch null;
}

/// The cached version, or null (unknown, or being asked for now). Asks
/// the program only when `may_run`.
fn version(path: []const u8, may_run: bool, notify: ?wx.w.HWND, msg: u32) ?[]const u8 {
    var kb: [600]u8 = undefined;
    const key = keyOf(&kb, path) orelse return null;
    mutex.lock();
    defer mutex.unlock();
    for (&cache) |*e| if (e.key_len == key.len and std.mem.eql(u8, e.key[0..e.key_len], key)) {
        return if (e.done and e.ver_len > 0) e.ver[0..e.ver_len] else null;
    };
    if (!may_run) return null;
    const e = &cache[next_slot];
    next_slot = (next_slot + 1) % cache.len;
    e.* = .{};
    @memcpy(e.key[0..key.len], key);
    e.key_len = key.len;
    const p = gpa.dupe(u8, path) catch return null;
    const k = gpa.dupe(u8, key) catch return null;
    const th = std.Thread.spawn(.{}, ask, .{ p, k, notify, msg }) catch return null;
    th.detach();
    return null;
}

fn ask(path: []const u8, key: []const u8, notify: ?wx.w.HWND, msg: u32) void {
    defer gpa.free(path);
    defer gpa.free(key);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    var v: []const u8 = "";
    run: {
        var cmd: std.ArrayList(u8) = .empty;
        core.proc.appendQuotedArg(a, &cmd, path) catch break :run;
        cmd.appendSlice(a, " --version") catch break :run;
        const job = core.proc.Job.start(gpa, .{ .command_line = cmd.items, .output = .{ .capped = 4096 } }) catch break :run;
        const res = job.wait(3000) catch break :run; // bounded: killed after 3 s
        defer gpa.free(res.output);
        v = a.dupe(u8, core.tunnel_ngrok.parseVersion(res.output) orelse "") catch "";
    }
    mutex.lock();
    for (&cache) |*e| if (e.key_len == key.len and std.mem.eql(u8, e.key[0..e.key_len], key)) {
        const n = @min(v.len, e.ver.len);
        @memcpy(e.ver[0..n], v[0..n]);
        e.ver_len = n;
        e.done = true;
    };
    mutex.unlock();
    if (notify) |h| _ = wx.PostMessageW(h, msg, 0, 0);
}
