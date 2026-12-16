//! File tools: open_workspace, open_default_workspace, read, write, mkdir,
//! move, edit, ls. Texts and limits follow devspace-go (internal/tools).

const std = @import("std");
const paths = @import("paths.zig");
const workspaces = @import("workspaces.zig");
const common = @import("tool_common.zig");
const Ctx = common.Ctx;
const Result = common.Result;
const Args = std.json.ObjectMap;

pub const default_read_limit_lines = 2000;
pub const max_read_limit_lines = 5000;
pub const max_read_output_bytes = 4 * 1024 * 1024;
pub const max_line_bytes = 1024 * 1024;
pub const max_edit_file_bytes = 64 * 1024 * 1024;

pub fn str(args: Args, key: []const u8) []const u8 {
    const v = args.get(key) orelse return "";
    return if (v == .string) v.string else "";
}
pub fn int(args: Args, key: []const u8) i64 {
    const v = args.get(key) orelse return 0;
    return switch (v) {
        .integer => |i| i,
        .float => |f| if (@abs(f) < 9e18) @intFromFloat(f) else 0,
        else => 0,
    };
}
pub fn boolean(args: Args, key: []const u8) bool {
    const v = args.get(key) orelse return false;
    return v == .bool and v.bool;
}

/// "<op> <path>: <message>" like Go's *fs.PathError.
fn pathErr(c: *const Ctx, op: []const u8, p: []const u8, e: anyerror) ![]const u8 {
    return std.fmt.allocPrint(c.a, "{s} {s}: {s}", .{ op, p, common.osErrorAt(c.a, e, p) });
}

// --------------------------------------------------------------- workspace

const open_zero = "{\"workspaceId\":\"\",\"root\":\"\",\"mode\":\"\",\"agentsFiles\":null,\"availableAgentsFiles\":null,\"instruction\":\"\"}";
pub const instruction_open = "Use this workspaceId in all subsequent tool calls for this project. Do not call open_workspace again for this same folder unless this workspaceId stops working, the user asks to reopen, or you switch to a different folder/worktree.";
pub const instruction_default = "Use this workspaceId in all subsequent tool calls for this project. You may also pass workspaceId 'default' or 'latest' if the exact ID is stale after reconnecting.";

fn openedResult(c: *const Ctx, o: workspaces.Opened, heading: []const u8, instruction: []const u8) !Result {
    var aw: std.Io.Writer.Allocating = .init(c.a);
    var s: std.json.Stringify = .{ .writer = &aw.writer };
    try s.beginObject();
    try s.objectField("workspaceId");
    try s.write(o.ws.id);
    try s.objectField("root");
    try s.write(try common.validUtf8(c.a, o.ws.root));
    try s.objectField("mode");
    try s.write(o.ws.mode);
    try s.objectField("agentsFiles");
    if (o.agents_files.len == 0) try s.write(null) else {
        try s.beginArray();
        for (o.agents_files) |f| {
            try s.beginObject();
            try s.objectField("path");
            try s.write(try common.validUtf8(c.a, f.path));
            try s.objectField("content");
            try s.write(try common.validUtf8(c.a, f.content));
            try s.endObject();
        }
        try s.endArray();
    }
    try s.objectField("availableAgentsFiles");
    if (o.available.len == 0) try s.write(null) else {
        try s.beginArray();
        for (o.available) |p| {
            try s.beginObject();
            try s.objectField("path");
            try s.write(try common.validUtf8(c.a, p));
            try s.endObject();
        }
        try s.endArray();
    }
    try s.objectField("instruction");
    try s.write(instruction);
    try s.endObject();
    const text = try std.fmt.allocPrint(c.a, "{s} {s}\nRoot: {s}\nMode: {s}\n{s}", .{ heading, o.ws.id, o.ws.root, o.ws.mode, instruction });
    return .{ .text = try common.validUtf8(c.a, text), .structured = aw.written() };
}

pub fn openWorkspace(c: *const Ctx, args: Args) !Result {
    var d: paths.Diag = .{};
    const o = c.reg.open(c.a, c.origin, str(args, "path"), str(args, "mode"), &d) catch |e| switch (e) {
        error.Denied => return common.fail(c, open_zero, "failed to open workspace: {s}", .{d.msg}),
        else => return e,
    };
    return openedResult(c, o, "Opened workspace", instruction_open);
}

pub fn openDefaultWorkspace(c: *const Ctx, _: Args) !Result {
    var d: paths.Diag = .{};
    const o = c.reg.openDefault(c.a, &d) catch |e| switch (e) {
        error.Denied => return common.fail(c, open_zero, "failed to open default workspace: {s}", .{d.msg}),
        else => return e,
    };
    return openedResult(c, o, "Opened default workspace", instruction_default);
}

/// Looks up the workspace and resolves `input` through the access guard.
/// On failure returns the error Result in `failure`.
fn resolve(c: *const Ctx, args: Args, input: []const u8, op: @import("access.zig").Op, zero: []const u8, failure: *?Result) !?struct { root: []const u8, path: []const u8, outside: bool } {
    var d: paths.Diag = .{};
    const ws = c.reg.get(c.a, str(args, "workspaceId"), c.origin, &d) catch |e| switch (e) {
        error.Denied => {
            failure.* = try common.failMsg(c, zero, d.msg);
            return null;
        },
        else => return e,
    };
    d = .{};
    const r = c.guard().resolve(c.a, ws.root, input, op, &d) catch |e| switch (e) {
        error.Denied => {
            failure.* = try common.failMsg(c, zero, d.msg);
            return null;
        },
        else => return e,
    };
    return .{ .root = ws.root, .path = r.path, .outside = r.outside };
}

// -------------------------------------------------------------------- read

pub fn read(c: *const Ctx, args: Args) !Result {
    const z = common.zero_result;
    const input = str(args, "path");
    var failure: ?Result = null;
    const r = (try resolve(c, args, input, .read, z, &failure)) orelse return failure.?;

    var file = std.fs.cwd().openFile(r.path, .{}) catch |e| switch (e) {
        error.IsDir => return common.fail(c, z, "path is a directory, not a file: {s}", .{input}),
        error.FileNotFound, error.NotDir, error.BadPathName => return common.fail(c, z, "file not found: {s}", .{input}),
        else => return common.fail(c, z, "failed to open file: {s}", .{try pathErr(c, "open", r.path, e)}),
    };
    defer file.close();
    const st = file.stat() catch |e| return common.fail(c, z, "file not found: {s} ({s})", .{ input, common.osError(e) });
    if (st.kind == .directory) return common.fail(c, z, "path is a directory, not a file: {s}", .{input});

    var offset: i64 = int(args, "offset");
    var limit: i64 = int(args, "limit");
    if (st.size > common.max_search_file_bytes and limit == 0)
        return common.fail(c, z, "file is too large ({d} bytes). Read with offset/limit or inspect with shell", .{st.size});
    if (offset <= 0) offset = 1;
    if (limit <= 0) limit = default_read_limit_lines;
    if (limit > max_read_limit_lines) limit = max_read_limit_lines;

    const buf = try c.a.alloc(u8, max_line_bytes + 1);
    var fr = file.reader(buf);
    const rd = &fr.interface;
    var out: std.ArrayList(u8) = .empty;
    var line_no: i64 = 0;
    var lines_read: i64 = 0;
    var trunc_lines = false;
    var trunc_bytes = false;
    while (true) {
        const line = rd.takeDelimiter('\n') catch |e| switch (e) {
            error.StreamTooLong => return common.fail(c, z, "failed to read file: bufio.Scanner: token too long", .{}),
            error.ReadFailed => return common.fail(c, z, "failed to read file: {s}", .{common.osError(fr.err orelse error.ReadFailed)}),
        } orelse break;
        line_no += 1;
        if (line_no < offset) continue;
        if (lines_read >= limit) {
            trunc_lines = true;
            break;
        }
        const text = if (line.len > 0 and line[line.len - 1] == '\r') line[0 .. line.len - 1] else line;
        if (out.items.len + text.len + 1 > max_read_output_bytes) {
            trunc_bytes = true;
            break;
        }
        if (lines_read > 0) try out.append(c.a, '\n');
        try out.appendSlice(c.a, text);
        lines_read += 1;
    }
    const body_len = out.items.len;
    if (trunc_bytes) {
        try out.print(c.a, "\n\n[truncated after {d} lines ({d} bytes); use offset={d} to read more]", .{ lines_read, body_len, offset + lines_read });
    } else if (trunc_lines) {
        try out.print(c.a, "\n\n[truncated after {d} lines; use offset/limit to read more]", .{limit});
    }
    return common.ok(c, out.items);
}

// ------------------------------------------------------------ write, mkdir

pub fn write(c: *const Ctx, args: Args) !Result {
    const z = common.zero_result;
    const input = str(args, "path");
    var failure: ?Result = null;
    const r = (try resolve(c, args, input, .write, z, &failure)) orelse return failure.?;
    const content = str(args, "content");
    if (std.fs.path.dirname(r.path)) |dir| std.fs.cwd().makePath(dir) catch |e|
        return common.fail(c, z, "failed to create directory: {s}", .{try pathErr(c, "mkdir", dir, e)});
    std.fs.cwd().writeFile(.{ .sub_path = r.path, .data = content }) catch |e|
        return common.fail(c, z, "failed to write file: {s}", .{try pathErr(c, "open", r.path, e)});
    return common.ok(c, try std.fmt.allocPrint(c.a, "Wrote {s} ({d} bytes).", .{ input, content.len }));
}

pub fn mkdir(c: *const Ctx, args: Args) !Result {
    const z = common.zero_result;
    const input = str(args, "path");
    var failure: ?Result = null;
    const r = (try resolve(c, args, input, .write, z, &failure)) orelse return failure.?;
    std.fs.cwd().makePath(r.path) catch |e|
        return common.fail(c, z, "failed to create directory: {s}", .{try pathErr(c, "mkdir", r.path, e)});
    return common.ok(c, try std.fmt.allocPrint(c.a, "Created directory {s}.", .{input}));
}

// -------------------------------------------------------------------- move

pub fn move(c: *const Ctx, args: Args) !Result {
    const z = common.zero_result;
    const src_in = str(args, "sourcePath");
    const dst_in = str(args, "targetPath");
    var failure: ?Result = null;
    const s = (try resolve(c, args, src_in, .move, z, &failure)) orelse return failure.?;
    const t = (try resolve(c, args, dst_in, .move, z, &failure)) orelse return failure.?;
    const root = try paths.clean(c.a, s.root);
    if (paths.isInsideRoot(c.a, root, s.path) or paths.isInsideRoot(c.a, root, t.path))
        return common.fail(c, z, "cannot move the workspace root or one of its parents", .{});
    if (paths.isInsideRoot(c.a, t.path, s.path) and !paths.samePath(c.a, t.path, s.path))
        return common.fail(c, z, "cannot move {s} into itself", .{src_in});
    if (paths.lstat(c.a, s.path).kind == .missing) return common.fail(c, z, "source not found: {s}", .{src_in});
    if (paths.lstat(c.a, t.path).kind != .missing) {
        if (!boolean(args, "overwrite")) return common.fail(c, z, "target already exists: {s}", .{dst_in});
        std.fs.cwd().deleteTree(t.path) catch |e|
            return common.fail(c, z, "failed to remove existing target: {s}", .{try pathErr(c, "unlinkat", t.path, e)});
    }
    if (std.fs.path.dirname(t.path)) |dir| std.fs.cwd().makePath(dir) catch |e|
        return common.fail(c, z, "failed to create target parent directory: {s}", .{try pathErr(c, "mkdir", dir, e)});
    std.fs.cwd().rename(s.path, t.path) catch |e|
        return common.fail(c, z, "failed to move path: rename {s} {s}: {s}", .{ s.path, t.path, common.osErrorAt(c.a, e, s.path) });
    return common.ok(c, try std.fmt.allocPrint(c.a, "Moved {s} to {s}.", .{ src_in, dst_in }));
}

// -------------------------------------------------------------------- edit

const edit_zero = "{\"status\":\"\",\"result\":\"\"}";

pub fn edit(c: *const Ctx, args: Args) !Result {
    const input = str(args, "path");
    var failure: ?Result = null;
    const r = (try resolve(c, args, input, .write, edit_zero, &failure)) orelse return failure.?;
    if (std.fs.cwd().statFile(r.path)) |st| {
        if (st.size > max_edit_file_bytes)
            return common.fail(c, edit_zero, "file is too large to edit ({d} bytes, limit {d})", .{ st.size, max_edit_file_bytes });
    } else |_| {}
    const data = std.fs.cwd().readFileAlloc(c.a, r.path, max_edit_file_bytes) catch |e| switch (e) {
        error.FileNotFound => return common.fail(c, edit_zero, "file not found: {s}", .{input}),
        else => return common.fail(c, edit_zero, "failed to read file: {s}", .{try pathErr(c, "open", r.path, e)}),
    };
    var content: []const u8 = data;
    const edits: []const std.json.Value = if (args.get("edits")) |e| (if (e == .array) e.array.items else &.{}) else &.{};
    for (edits, 1..) |e, i| {
        const old = if (e == .object) str(e.object, "oldText") else "";
        const new = if (e == .object) str(e.object, "newText") else "";
        const count = if (old.len == 0) content.len + 1 else std.mem.count(u8, content, old);
        if (count == 0) return common.fail(c, edit_zero, "edit {d}: oldText not found in file", .{i});
        if (count > 1) return common.fail(c, edit_zero, "edit {d}: oldText matches {d} times, must be unique", .{ i, count });
        const at = std.mem.indexOf(u8, content, old).?;
        content = try std.mem.concat(c.a, u8, &.{ content[0..at], new, content[at + old.len ..] });
    }
    if (std.mem.eql(u8, content, data)) return common.fail(c, edit_zero, "no changes made to file", .{});
    std.fs.cwd().writeFile(.{ .sub_path = r.path, .data = content }) catch |e|
        return common.fail(c, edit_zero, "failed to write file: {s}", .{try pathErr(c, "open", r.path, e)});
    const text = try std.fmt.allocPrint(c.a, "Edited {s}: {d} edit(s) applied.", .{ input, edits.len });
    const t = try common.validUtf8(c.a, text);
    return .{ .text = t, .structured = try std.fmt.allocPrint(c.a, "{{\"status\":\"applied\",\"result\":{f}}}", .{std.json.fmt(t, .{})}) };
}

// ---------------------------------------------------------------------- ls

pub fn ls(c: *const Ctx, args: Args) !Result {
    const z = common.zero_result;
    var failure: ?Result = null;
    const r = (try resolve(c, args, str(args, "path"), .read, z, &failure)) orelse return failure.?;
    const hide = c.guard().hidesWhileWalking(r.outside);
    var dir = std.fs.cwd().openDir(r.path, .{ .iterate = true }) catch |e|
        return common.fail(c, z, "failed to read directory: {s}", .{try pathErr(c, "open", r.path, e)});
    defer dir.close();
    var names: std.ArrayList(std.fs.Dir.Entry) = .empty;
    var it = dir.iterate();
    while (it.next() catch null) |e| try names.append(c.a, .{ .name = try c.a.dupe(u8, e.name), .kind = e.kind });
    std.mem.sort(std.fs.Dir.Entry, names.items, {}, struct {
        fn lt(_: void, x: std.fs.Dir.Entry, y: std.fs.Dir.Entry) bool {
            return std.mem.lessThan(u8, x.name, y.name);
        }
    }.lt);
    var out: std.ArrayList(u8) = .empty;
    for (names.items) |e| {
        if (c.guard().skipWhileWalking(c.a, try std.fs.path.join(c.a, &.{ r.path, e.name }), hide)) continue;
        if (out.items.len > 0) try out.append(c.a, '\n');
        const st = lstatInfo(c.a, try std.fs.path.join(c.a, &.{ r.path, e.name })) orelse {
            try out.appendSlice(c.a, e.name);
            continue;
        };
        try out.print(c.a, "{s} {s: >8} {s} {s}{s}", .{
            if (st.is_dir) "d" else "-", try formatSize(c.a, st.size), try formatMtime(c.a, st.mtime_ns), e.name, if (st.is_dir) "/" else "",
        });
    }
    var text = try common.truncateOutput(c.a, out.items);
    if (text.len == 0) text = "Empty directory";
    return common.ok(c, text);
}

const WIN32_FILE_ATTRIBUTE_DATA = extern struct {
    attrs: u32,
    created: FILETIME,
    accessed: FILETIME,
    written: FILETIME,
    size_high: u32,
    size_low: u32,
};
extern "kernel32" fn GetFileAttributesExW([*:0]const u16, c_int, *WIN32_FILE_ATTRIBUTE_DATA) callconv(.winapi) i32;

/// Go's Lstat as ls shows it: a junction or symlink is not a directory and
/// has size 0; directories have size 0.
fn lstatInfo(a: std.mem.Allocator, p: []const u8) ?struct { is_dir: bool, size: u64, mtime_ns: i128 } {
    if (!paths.is_windows) {
        const pz = a.dupeZ(u8, p) catch return null;
        const st = std.posix.fstatatZ(std.posix.AT.FDCWD, pz, std.posix.AT.SYMLINK_NOFOLLOW) catch return null;
        const kind = st.mode & std.posix.S.IFMT;
        const is_dir = kind == std.posix.S.IFDIR;
        const size: u64 = if (kind == std.posix.S.IFREG) @intCast(st.size) else 0;
        const mt = st.mtime();
        return .{ .is_dir = is_dir, .size = size, .mtime_ns = @as(i128, mt.sec) * std.time.ns_per_s + mt.nsec };
    }
    const w = paths.toW(a, p) catch return null;
    var d: WIN32_FILE_ATTRIBUTE_DATA = undefined;
    if (GetFileAttributesExW(w.ptr, 0, &d) == 0) return null;
    const reparse = d.attrs & 0x400 != 0;
    const is_dir = d.attrs & 0x10 != 0 and !reparse;
    const size: u64 = if (is_dir or reparse) 0 else (@as(u64, d.size_high) << 32) | d.size_low;
    const ticks: i128 = (@as(i128, d.written.hi) << 32) | d.written.lo;
    return .{ .is_dir = is_dir, .size = size, .mtime_ns = (ticks - 116444736000000000) * 100 };
}

/// Go formatSize: "512 B", "1.5 KB" (base 1024).
pub fn formatSize(a: std.mem.Allocator, size: u64) ![]const u8 {
    if (size < 1024) return std.fmt.allocPrint(a, "{d} B", .{size});
    var div: u64 = 1024;
    var exp: usize = 0;
    var n = size / 1024;
    while (n >= 1024) : (n /= 1024) {
        div *= 1024;
        exp += 1;
    }
    const v = @as(f64, @floatFromInt(size)) / @as(f64, @floatFromInt(div));
    return std.fmt.allocPrint(a, "{d:.1} {c}B", .{ v, "KMGT"[exp] });
}

const FILETIME = extern struct { lo: u32, hi: u32 };

/// Go's "Jan 02 15:04" in local time.
pub fn formatMtime(a: std.mem.Allocator, mtime_ns: i128) ![]const u8 {
    const local = @import("os.zig").localTimeAt(@intCast(@divFloor(mtime_ns, std.time.ns_per_ms)));
    if (local.wMonth == 0) return "Jan 01 00:00";
    const months = [_][]const u8{ "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
    return std.fmt.allocPrint(a, "{s} {d:0>2} {d:0>2}:{d:0>2}", .{ months[(local.wMonth -% 1) % 12], local.wDay, local.wHour, local.wMinute });
}

test "formatSize" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("14 B", try formatSize(a, 14));
    try std.testing.expectEqualStrings("1.5 KB", try formatSize(a, 1536));
    try std.testing.expectEqualStrings("2.0 MB", try formatSize(a, 2 * 1024 * 1024));
}

test {
    std.testing.refAllDecls(@This());
}
