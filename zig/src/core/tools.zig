//! MCP tools (proof subset: open_default_workspace, read). Text and limits
//! match devspace-go so ChatGPT sees the same behaviour.

const std = @import("std");
const pathguard = @import("pathguard.zig");

pub const default_read_limit_lines = 2000;
pub const max_read_limit_lines = 5000;
pub const max_search_file_bytes = 2 * 1024 * 1024;
pub const max_read_output_bytes = 4 * 1024 * 1024;
/// Proof: files are read whole up to this size (streaming in M1).
const max_read_file_bytes = 64 * 1024 * 1024;

pub const Workspace = struct {
    id: []const u8,
    /// Root as shown to the client.
    root: []const u8,
    /// Canonical root used for containment checks.
    root_real: []const u8,
};

/// Result of a tool call: text content plus optional structured content
/// (already serialized JSON). `is_error` maps to `isError: true`.
pub const ToolResult = struct {
    text: []const u8,
    structured_json: ?[]const u8 = null,
    is_error: bool = false,
};

/// Tool definitions as served by tools/list (same schemas as devspace-go).
pub const definitions_json = @embedFile("tool_defs.json");

pub const open_instruction = "Use this workspaceId in all subsequent tool calls for this project. You may also pass workspaceId 'default' or 'latest' if the exact ID is stale after reconnecting.";

fn jsonString(arena: std.mem.Allocator, s: []const u8) ![]const u8 {
    return std.json.Stringify.valueAlloc(arena, s, .{});
}

fn errorResult(arena: std.mem.Allocator, comptime fmt: []const u8, args: anytype) !ToolResult {
    return .{
        .text = try std.fmt.allocPrint(arena, fmt, args),
        .structured_json = "{\"result\":\"\"}",
        .is_error = true,
    };
}

pub fn openDefaultWorkspace(arena: std.mem.Allocator, ws: *const Workspace) !ToolResult {
    var aw: std.Io.Writer.Allocating = .init(arena);
    var s: std.json.Stringify = .{ .writer = &aw.writer };
    try s.beginObject();
    try s.objectField("agentsFiles");
    try s.write(null);
    try s.objectField("availableAgentsFiles");
    try s.write(null);
    try s.objectField("instruction");
    try s.write(open_instruction);
    try s.objectField("mode");
    try s.write("checkout");
    try s.objectField("root");
    try s.write(ws.root);
    try s.objectField("workspaceId");
    try s.write(ws.id);
    try s.endObject();
    return .{
        .text = try std.fmt.allocPrint(arena, "Opened default workspace {s}\nRoot: {s}\nMode: checkout\n{s}", .{ ws.id, ws.root, open_instruction }),
        .structured_json = aw.written(),
    };
}

pub const ReadArgs = struct {
    path: []const u8,
    offset: i64 = 0,
    limit: i64 = 0,
};

pub fn read(arena: std.mem.Allocator, ws: *const Workspace, args: ReadArgs) !ToolResult {
    const abs = pathguard.resolveInside(arena, ws.root_real, args.path) catch |err| switch (err) {
        error.OutsideRoot, error.InvalidPath => return errorResult(arena, "path {s} is outside workspace root: outside workspace root", .{args.path}),
        error.OutsideViaLink => return errorResult(arena, "path {s} resolves outside workspace root through a link: outside workspace root", .{args.path}),
        error.OutOfMemory => return error.OutOfMemory,
    };

    var file = std.fs.cwd().openFile(abs, .{}) catch |err| switch (err) {
        error.IsDir => return errorResult(arena, "path is a directory, not a file: {s}", .{args.path}),
        error.FileNotFound => return errorResult(arena, "file not found: {s}", .{args.path}),
        else => return errorResult(arena, "failed to open file: {s}", .{@errorName(err)}),
    };
    defer file.close();
    const st = file.stat() catch |err| return errorResult(arena, "failed to open file: {s}", .{@errorName(err)});
    if (st.kind == .directory) return errorResult(arena, "path is a directory, not a file: {s}", .{args.path});
    if (st.size > max_search_file_bytes and args.limit == 0)
        return errorResult(arena, "file is too large ({d} bytes). Read with offset/limit or inspect with shell", .{st.size});

    const data = file.readToEndAlloc(arena, max_read_file_bytes) catch |err|
        return errorResult(arena, "failed to read file: {s}", .{@errorName(err)});

    const offset: usize = if (args.offset <= 0) 1 else @intCast(args.offset);
    var limit: usize = if (args.limit <= 0) default_read_limit_lines else @intCast(args.limit);
    if (limit > max_read_limit_lines) limit = max_read_limit_lines;

    var out: std.ArrayList(u8) = .empty;
    var line_no: usize = 0;
    var lines_read: usize = 0;
    var truncated_lines = false;
    var truncated_bytes = false;
    var it = LineIterator{ .data = data };
    while (it.next()) |raw| {
        line_no += 1;
        if (line_no < offset) continue;
        if (lines_read >= limit) {
            truncated_lines = true;
            break;
        }
        if (out.items.len + raw.len + 1 > max_read_output_bytes) {
            truncated_bytes = true;
            break;
        }
        if (lines_read > 0) try out.append(arena, '\n');
        try out.appendSlice(arena, raw);
        lines_read += 1;
    }
    const body_len = out.items.len;
    if (truncated_bytes) {
        try out.print(arena, "\n\n[truncated after {d} lines ({d} bytes); use offset={d} to read more]", .{ lines_read, body_len, offset + lines_read });
    } else if (truncated_lines) {
        try out.print(arena, "\n\n[truncated after {d} lines; use offset/limit to read more]", .{limit});
    }
    const text = out.items;
    return .{
        .text = text,
        .structured_json = try std.fmt.allocPrint(arena, "{{\"result\":{s}}}", .{try jsonString(arena, text)}),
    };
}

/// Splits like Go's bufio.ScanLines: `\n` separated, one trailing `\r`
/// dropped, no empty final line after a trailing newline.
const LineIterator = struct {
    data: []const u8,
    pos: usize = 0,

    fn next(self: *LineIterator) ?[]const u8 {
        if (self.pos >= self.data.len) return null;
        const rest = self.data[self.pos..];
        const end = std.mem.indexOfScalar(u8, rest, '\n') orelse rest.len;
        var line = rest[0..end];
        self.pos += end + 1;
        if (line.len > 0 and line[line.len - 1] == '\r') line = line[0 .. line.len - 1];
        return line;
    }
};

test "line iterator matches bufio.ScanLines" {
    var it = LineIterator{ .data = "a\r\nb\n\nc\n" };
    try std.testing.expectEqualStrings("a", it.next().?);
    try std.testing.expectEqualStrings("b", it.next().?);
    try std.testing.expectEqualStrings("", it.next().?);
    try std.testing.expectEqualStrings("c", it.next().?);
    try std.testing.expect(it.next() == null);
}

test "read inside root, refuse outside" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.makePath("root");
    try tmp.dir.writeFile(.{ .sub_path = "root/a.txt", .data = "one\ntwo\nthree\n" });
    try tmp.dir.writeFile(.{ .sub_path = "secret.txt", .data = "s" });
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const root = try tmp.dir.realpath("root", &buf);
    const ws: Workspace = .{ .id = "ws_test", .root = root, .root_real = root };

    const r1 = try read(arena, &ws, .{ .path = "a.txt" });
    try std.testing.expect(!r1.is_error);
    try std.testing.expectEqualStrings("one\ntwo\nthree", r1.text);

    const r2 = try read(arena, &ws, .{ .path = "a.txt", .offset = 2, .limit = 1 });
    try std.testing.expectEqualStrings("two\n\n[truncated after 1 lines; use offset/limit to read more]", r2.text);

    const r3 = try read(arena, &ws, .{ .path = "../secret.txt" });
    try std.testing.expect(r3.is_error);
    try std.testing.expect(std.mem.indexOf(u8, r3.text, "outside workspace root") != null);
}
