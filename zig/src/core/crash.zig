//! Crash reports (RESILIENCE.md X1/X2/X3): on a panic, write
//! `<state>\\logs\\crash-<time>.txt` with the message, the stack and the last
//! 200 lines of devspace.log. Shared by the console and the window.

const std = @import("std");
const log = @import("log.zig");
const mcp = @import("mcp.zig");

var dir_buf: [std.fs.max_path_bytes]u8 = undefined;
/// `<state>\\logs`, "" before `setDir`.
pub var dir: []const u8 = "";
var path_buf: [std.fs.max_path_bytes]u8 = undefined;

pub fn setDir(state_dir: []const u8) void {
    dir = std.fmt.bufPrint(&dir_buf, "{s}\\logs", .{state_dir}) catch "";
}

/// Writes the report; returns its path (static) or null.
pub fn write(msg: []const u8, addr: usize) ?[]const u8 {
    if (dir.len == 0) return null;
    var st: log.SYSTEMTIME = undefined;
    GetLocalTime(&st);
    const path = std.fmt.bufPrint(&path_buf, "{s}\\crash-{d:0>4}{d:0>2}{d:0>2}-{d:0>2}{d:0>2}{d:0>2}.txt", .{ dir, st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond }) catch return null;
    const f = std.fs.cwd().createFile(path, .{}) catch return null;
    defer f.close();
    var buf: [4096]u8 = undefined;
    var w = f.writer(&buf);
    const out = &w.interface;
    out.print("DevSpace {s} crashed.\nMessage: {s}\nAddress: 0x{x}\n\nStack:\n", .{ mcp.server_version, msg, addr }) catch {};
    if (std.debug.getSelfDebugInfo()) |di| {
        std.debug.writeCurrentStackTrace(out, di, .no_color, addr) catch {};
    } else |_| out.print("  (no debug information)\n", .{}) catch {};
    appendLogTail(out);
    out.flush() catch {};
    return path;
}

/// The newest crash report in `dir` and its time (ns), if any.
pub fn newest(a: std.mem.Allocator) ?struct { path: []const u8, mtime: i128 } {
    if (dir.len == 0) return null;
    var d = std.fs.cwd().openDir(dir, .{ .iterate = true }) catch return null;
    defer d.close();
    var best: ?[]const u8 = null;
    var best_t: i128 = 0;
    var it = d.iterate();
    while (it.next() catch null) |e| {
        if (e.kind != .file or !std.mem.startsWith(u8, e.name, "crash-2") or !std.mem.endsWith(u8, e.name, ".txt")) continue;
        const st = d.statFile(e.name) catch continue;
        if (best == null or st.mtime > best_t) {
            best = a.dupe(u8, e.name) catch continue;
            best_t = st.mtime;
        }
    }
    const name = best orelse return null;
    return .{ .path = std.fs.path.join(a, &.{ dir, name }) catch return null, .mtime = best_t };
}

/// The last 200 lines of devspace.log (read without allocating).
fn appendLogTail(out: *std.Io.Writer) void {
    var pbuf: [std.fs.max_path_bytes]u8 = undefined;
    const p = std.fmt.bufPrint(&pbuf, "{s}\\devspace.log", .{dir}) catch return;
    const f = std.fs.cwd().openFile(p, .{}) catch return;
    defer f.close();
    var tail: [32 * 1024]u8 = undefined;
    const size = (f.stat() catch return).size;
    const start = if (size > tail.len) size - tail.len else 0;
    const n = f.preadAll(&tail, start) catch return;
    var text: []const u8 = tail[0..n];
    var lines: usize = 0;
    var i: usize = text.len;
    while (i > 0) : (i -= 1) {
        if (text[i - 1] == '\n') {
            lines += 1;
            if (lines > 200) break;
        }
    }
    text = text[i..];
    out.print("\nLast log lines:\n{s}\n", .{text}) catch {};
}

extern "kernel32" fn GetLocalTime(*log.SYSTEMTIME) callconv(.winapi) void;
