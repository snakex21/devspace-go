//! One short line per tool call, so the user sees what ChatGPT does:
//!
//!     read  L:\Projekty\...\src\main.zig  ok  12 ms
//!     bash  zig build test  kod 0  3,2 s
//!     edit  L:\...\notes.md  błąd: oldText not found  4 ms
//!
//! Never file contents, never raw JSON; paths and commands are shortened
//! in the middle to fit the console width. The secret path never appears
//! (it is not an argument, and the log masks it as a registered secret).

const std = @import("std");
const i18n = @import("i18n.zig");

pub const Info = struct {
    tool: []const u8,
    args: std.json.ObjectMap,
    /// Absolute folder of the workspace, to show relative paths in full.
    root: ?[]const u8 = null,
    is_error: bool,
    /// First line of the error text (shortened here).
    error_text: []const u8 = "",
    exit_code: ?u32 = null,
    timed_out: bool = false,
    ms: u64,
    /// Characters available for the line (without the time prefix).
    width: usize = 100,
};

fn str(args: std.json.ObjectMap, key: []const u8) ?[]const u8 {
    const v = args.get(key) orelse return null;
    return if (v == .string) v.string else null;
}

fn boolean(args: std.json.ObjectMap, key: []const u8) bool {
    const v = args.get(key) orelse return false;
    return v == .bool and v.bool;
}

/// Shortens to `max` characters (code points) with "..." in the middle,
/// keeping the start (drive, first folder) and the end (file name).
pub fn shorten(a: std.mem.Allocator, s: []const u8, max: usize) []const u8 {
    const n = std.unicode.utf8CountCodepoints(s) catch s.len;
    if (n <= max or max < 8) return s;
    const keep = max - 3;
    const head_cp = keep / 3;
    const tail_cp = keep - head_cp;
    const head_end = cpOffset(s, head_cp);
    const tail_start = cpOffset(s, n - tail_cp);
    return std.fmt.allocPrint(a, "{s}...{s}", .{ s[0..head_end], s[tail_start..] }) catch s;
}

fn cpOffset(s: []const u8, cp: usize) usize {
    var it = std.unicode.Utf8View.initUnchecked(s).iterator();
    var i: usize = 0;
    while (i < cp) : (i += 1) _ = it.nextCodepointSlice() orelse break;
    return it.i;
}

/// One line: whitespace runs (newlines, tabs) become one space.
pub fn oneLine(a: std.mem.Allocator, s: []const u8) []const u8 {
    var out: std.ArrayList(u8) = .empty;
    var space = false;
    for (s) |ch| {
        if (ch == '\n' or ch == '\r' or ch == '\t' or ch == ' ') {
            space = true;
            continue;
        }
        if (space and out.items.len > 0) out.append(a, ' ') catch {};
        space = false;
        out.append(a, ch) catch {};
    }
    return out.items;
}

fn fullPath(a: std.mem.Allocator, root: ?[]const u8, p0: []const u8) []const u8 {
    const windows = @import("builtin").os.tag == .windows;
    // Windows paths are shown with backslashes; POSIX ones stay as they are.
    const p = if (windows) backslashes(a, p0) else p0;
    const isAbs = if (windows) p.len >= 2 and (p[1] == ':' or (p[0] == '\\' and p[1] == '\\')) else p.len > 0 and p[0] == '/';
    if (isAbs or root == null) return p;
    if (p.len == 0 or std.mem.eql(u8, p, ".")) return root.?;
    return std.fs.path.join(a, &.{ root.?, p }) catch p;
}

fn backslashes(a: std.mem.Allocator, p: []const u8) []const u8 {
    if (std.mem.indexOfScalar(u8, p, '/') == null) return p;
    const out = a.dupe(u8, p) catch return p;
    std.mem.replaceScalar(u8, out, '/', '\\');
    return out;
}

/// A short reason in plain words: schema messages lose their JSON quoting.
fn reason(a: std.mem.Allocator, text: []const u8) []const u8 {
    var first = oneLine(a, std.mem.sliceTo(text, '\n'));
    if (std.mem.startsWith(u8, first, "validating")) {
        if (std.mem.lastIndexOf(u8, first, "required: ")) |i| first = first[i + "required: ".len ..] else if (std.mem.lastIndexOf(u8, first, ": ")) |i| first = first[i + 2 ..];
        var out: std.ArrayList(u8) = .empty;
        for (first) |ch| if (ch != '[' and ch != ']' and ch != '"') out.append(a, ch) catch {};
        return out.items;
    }
    return first;
}

pub fn duration(buf: []u8, ms: u64) []const u8 {
    if (ms < 1000) return std.fmt.bufPrint(buf, "{d} ms", .{ms}) catch "";
    if (ms < 60_000) return std.fmt.bufPrint(buf, "{d}.{d} s", .{ ms / 1000, (ms % 1000) / 100 }) catch "";
    return std.fmt.bufPrint(buf, "{d} min {d} s", .{ ms / 60_000, (ms % 60_000) / 1000 }) catch "";
}

/// The line without the time prefix.
pub fn line(a: std.mem.Allocator, info: Info) []const u8 {
    var dbuf: [32]u8 = undefined;
    const dur = duration(&dbuf, info.ms);

    // The outcome part: ok / kod N / błąd: reason.
    const outcome: []const u8 = blk: {
        if (info.timed_out) break :blk i18n.get("activity.timeout");
        if (info.exit_code) |code| {
            var cb: [12]u8 = undefined;
            break :blk i18n.t(a, "activity.exit", &.{std.fmt.bufPrint(&cb, "{d}", .{code}) catch "?"});
        }
        if (info.is_error) {
            break :blk std.fmt.allocPrint(a, "{s}: {s}", .{ i18n.get("activity.error"), shorten(a, reason(a, info.error_text), 60) }) catch "error";
        }
        break :blk i18n.get("activity.ok");
    };

    const fixed = info.tool.len + outcome.len + dur.len + 6;
    const room = if (info.width > fixed + 12) info.width - fixed else 12;
    const args = info.args;
    const subject: []const u8 = blk: {
        const t = info.tool;
        if (std.mem.eql(u8, t, "bash")) {
            const cmd = oneLine(a, str(args, "command") orelse "");
            const bg = if (boolean(args, "background")) i18n.get("activity.background") else "";
            const short = shorten(a, cmd, room -| (bg.len + 1));
            break :blk if (bg.len > 0) std.fmt.allocPrint(a, "{s} {s}", .{ short, bg }) catch short else short;
        }
        if (std.mem.eql(u8, t, "bash_jobs")) {
            const action = str(args, "action") orelse "";
            const id = str(args, "jobId") orelse "";
            break :blk std.fmt.allocPrint(a, "{s} {s}", .{ action, id }) catch action;
        }
        if (std.mem.eql(u8, t, "move")) {
            const from = fullPath(a, info.root, str(args, "sourcePath") orelse "");
            const to = fullPath(a, info.root, str(args, "targetPath") orelse "");
            const half = (room -| 4) / 2;
            break :blk std.fmt.allocPrint(a, "{s} -> {s}", .{ shorten(a, from, half), shorten(a, to, half) }) catch "";
        }
        if (std.mem.eql(u8, t, "grep") or std.mem.eql(u8, t, "glob")) {
            const pat = oneLine(a, str(args, "pattern") orelse "");
            const where = fullPath(a, info.root, str(args, "path") orelse "");
            const p_short = shorten(a, pat, @min(40, room / 2));
            break :blk std.fmt.allocPrint(a, "\"{s}\"  {s}", .{ p_short, shorten(a, where, room -| (p_short.len + 4)) }) catch p_short;
        }
        if (std.mem.eql(u8, t, "open_default_workspace")) break :blk if (info.root) |r| shorten(a, r, room) else "";
        if (str(args, "path")) |p| break :blk shorten(a, fullPath(a, info.root, p), room);
        break :blk "";
    };
    if (subject.len == 0) return std.fmt.allocPrint(a, "{s}  {s}  {s}", .{ info.tool, outcome, dur }) catch info.tool;
    return std.fmt.allocPrint(a, "{s}  {s}  {s}  {s}", .{ info.tool, subject, outcome, dur }) catch info.tool;
}

test "activity lines" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    i18n.init("pl");
    var args = std.json.ObjectMap.init(a);
    const sep = std.fs.path.sep_str;
    try args.put("path", .{ .string = "src" ++ sep ++ "main.zig" });
    const root = if (@import("builtin").os.tag == .windows) "L:\\Projekty\\app" else "/home/u/app";
    try std.testing.expectEqualStrings("read  " ++ root ++ sep ++ "src" ++ sep ++ "main.zig  ok  12 ms", line(a, .{ .tool = "read", .args = args, .root = root, .is_error = false, .ms = 12 }));

    var b = std.json.ObjectMap.init(a);
    try b.put("command", .{ .string = "cd x\r\n  zig build test\t--summary all" });
    try std.testing.expectEqualStrings("bash  cd x zig build test --summary all  kod 1  3.2 s", line(a, .{ .tool = "bash", .args = b, .is_error = false, .exit_code = 1, .ms = 3250 }));

    const long = "D:\\Projects\\my-app\\src\\core\\very\\deep\\folder\\with\\more\\levels\\file_with_a_long_name.zig";
    const s = shorten(a, long, 50);
    try std.testing.expectEqual(@as(usize, 50), s.len);
    try std.testing.expect(std.mem.startsWith(u8, s, "D:\\Projects") and std.mem.endsWith(u8, s, "long_name.zig"));

    var e = std.json.ObjectMap.init(a);
    try e.put("path", .{ .string = "C:\\a.txt" });
    const l = line(a, .{ .tool = "edit", .args = e, .is_error = true, .error_text = "oldText not found in C:\\a.txt\nsecond line", .ms = 4 });
    try std.testing.expectEqualStrings("edit  C:\\a.txt  błąd: oldText not found in C:\\a.txt  4 ms", l);
    try std.testing.expectEqualStrings("missing properties: path", reason(a, "validating \"arguments\": required: missing properties: [\"path\"]"));
    i18n.init("en");
}
