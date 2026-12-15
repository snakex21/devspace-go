//! MCP over Streamable HTTP, stateless JSON-response mode (as devspace-go
//! configures the Go SDK: Stateless + JSONResponse). One POST carries one
//! JSON-RPC message; requests get `application/json`, notifications get 202.
//! No SSE stream is needed: the server never sends server-initiated messages.

const std = @import("std");
const tools = @import("tools.zig");

pub const server_name = "devspace-go"; // kept for parity until the switch (M4)
pub const server_version = "2.4.0-zig";
pub const latest_protocol = "2025-11-25";
pub const supported_protocols = [_][]const u8{ "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05" };

pub const instructions =
    "Use Dev Space Go as a local coding workspace. Call open_workspace once per project folder or worktree to obtain a workspaceId; if local absolute paths are blocked by the client, call open_default_workspace instead. Reuse that same workspaceId for all later file, search, edit, write, mkdir, move, and shell tools in that folder. If the workspaceId becomes stale after reconnecting, pass workspaceId 'default' or 'latest' to use the most recent/default workspace. Follow instructions returned by open_workspace. Before working under a path listed in availableAgentsFiles, use read to inspect that instruction file and follow it. Prefer read, grep, glob, and ls for file inspection. Prefer edit for targeted modifications, write only for new files or complete rewrites, mkdir for directory creation, move for moves/renames, and bash for tests, builds, git inspection, package scripts, and commands that are better executed by the shell. Do not create, move, rename, or modify files with bash. On Windows, bash uses PowerShell.exe; on Unix, bash.";

pub const Reply = struct {
    status: std.http.Status,
    content_type: []const u8 = "application/json",
    body: []const u8 = "",
    /// Send a fresh Mcp-Session-Id header (initialize only; the Go SDK does
    /// this even in stateless mode, and clients ignore it otherwise).
    session_id: bool = false,
};

pub const App = struct {
    workspace: tools.Workspace,

    pub fn init(arena: std.mem.Allocator, root: []const u8) !App {
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        const real = try std.fs.cwd().realpath(root, &buf);
        const real_owned = try arena.dupe(u8, real);
        return .{ .workspace = .{
            .id = try newWorkspaceId(arena),
            .root = real_owned,
            .root_real = real_owned,
        } };
    }

    fn findWorkspace(self: *const App, id: []const u8) ?*const tools.Workspace {
        if (std.mem.eql(u8, id, "default") or std.mem.eql(u8, id, "latest") or std.mem.eql(u8, id, self.workspace.id))
            return &self.workspace;
        return null;
    }

    /// Handles one POST body. All allocations go to `arena` (per request).
    pub fn handle(self: *const App, arena: std.mem.Allocator, body: []const u8) !Reply {
        const parsed = std.json.parseFromSliceLeaky(std.json.Value, arena, body, .{}) catch |err| {
            return .{ .status = .bad_request, .content_type = "text/plain; charset=utf-8", .body = try std.fmt.allocPrint(arena, "malformed payload: {s}\n", .{@errorName(err)}) };
        };
        const msg = switch (parsed) {
            .object => |o| o,
            else => return .{ .status = .bad_request, .content_type = "text/plain; charset=utf-8", .body = "malformed payload: expected a JSON-RPC object\n" },
        };
        const method_v = msg.get("method") orelse
            // A response from the client (to a server request we never send).
            return .{ .status = .accepted };
        const method = switch (method_v) {
            .string => |s| s,
            else => return .{ .status = .bad_request, .content_type = "text/plain; charset=utf-8", .body = "malformed payload: method must be a string\n" },
        };
        const id = msg.get("id") orelse return .{ .status = .accepted }; // notification
        const params: ?std.json.ObjectMap = if (msg.get("params")) |p| switch (p) {
            .object => |o| o,
            else => null,
        } else null;

        if (std.mem.eql(u8, method, "initialize")) {
            return .{ .status = .ok, .session_id = true, .body = try self.initialize(arena, id, params) };
        } else if (std.mem.eql(u8, method, "ping")) {
            return ok(arena, id, "{}");
        } else if (std.mem.eql(u8, method, "tools/list")) {
            return ok(arena, id, try std.fmt.allocPrint(arena, "{{\"tools\":{s}}}", .{tools.definitions_json}));
        } else if (std.mem.eql(u8, method, "resources/list")) {
            return ok(arena, id, "{\"resources\":[]}");
        } else if (std.mem.eql(u8, method, "resources/templates/list")) {
            return ok(arena, id, "{\"resourceTemplates\":[]}");
        } else if (std.mem.eql(u8, method, "prompts/list")) {
            return ok(arena, id, "{\"prompts\":[]}");
        } else if (std.mem.eql(u8, method, "tools/call")) {
            return self.toolsCall(arena, id, params);
        }
        // Intentional difference from the Go SDK (which answers HTTP 400 with
        // plain text): a proper JSON-RPC "method not found".
        return rpcError(arena, id, -32601, try std.fmt.allocPrint(arena, "method not found: {s}", .{method}));
    }

    fn initialize(self: *const App, arena: std.mem.Allocator, id: std.json.Value, params: ?std.json.ObjectMap) ![]const u8 {
        _ = self;
        var version: []const u8 = latest_protocol;
        if (params) |p| if (p.get("protocolVersion")) |v| if (v == .string) {
            for (supported_protocols) |sv| if (std.mem.eql(u8, sv, v.string)) {
                version = sv;
            };
        };
        var aw: std.Io.Writer.Allocating = .init(arena);
        var s: std.json.Stringify = .{ .writer = &aw.writer };
        try s.beginObject();
        try s.objectField("capabilities");
        try s.beginWriteRaw();
        try s.writer.writeAll("{\"logging\":{},\"tools\":{\"listChanged\":true}}");
        s.endWriteRaw();
        try s.objectField("instructions");
        try s.write(instructions);
        try s.objectField("protocolVersion");
        try s.write(version);
        try s.objectField("serverInfo");
        try s.beginObject();
        try s.objectField("name");
        try s.write(server_name);
        try s.objectField("version");
        try s.write(server_version);
        try s.endObject();
        try s.endObject();
        return envelope(arena, id, "result", aw.written());
    }

    fn toolsCall(self: *const App, arena: std.mem.Allocator, id: std.json.Value, params: ?std.json.ObjectMap) !Reply {
        const p = params orelse return rpcError(arena, id, -32602, "missing params");
        const name_v = p.get("name") orelse return rpcError(arena, id, -32602, "missing tool name");
        if (name_v != .string) return rpcError(arena, id, -32602, "tool name must be a string");
        const name = name_v.string;
        const args: std.json.ObjectMap = if (p.get("arguments")) |a| switch (a) {
            .object => |o| o,
            else => std.json.ObjectMap.init(arena),
        } else std.json.ObjectMap.init(arena);

        var result: tools.ToolResult = undefined;
        if (std.mem.eql(u8, name, "open_default_workspace")) {
            result = try tools.openDefaultWorkspace(arena, &self.workspace);
        } else if (std.mem.eql(u8, name, "read")) {
            if (try missingRequired(arena, args, &.{ "workspaceId", "path" })) |r| {
                result = r;
            } else {
                const ws_id = stringArg(args, "workspaceId") orelse "";
                if (self.findWorkspace(ws_id)) |ws| {
                    result = try tools.read(arena, ws, .{
                        .path = stringArg(args, "path") orelse "",
                        .offset = intArg(args, "offset"),
                        .limit = intArg(args, "limit"),
                    });
                } else {
                    result = .{
                        .text = try std.fmt.allocPrint(arena, "unknown workspaceId: {s}. Call open_workspace first", .{ws_id}),
                        .structured_json = "{\"result\":\"\"}",
                        .is_error = true,
                    };
                }
            }
        } else {
            return rpcError(arena, id, -32602, try std.fmt.allocPrint(arena, "unknown tool \"{s}\"", .{name}));
        }
        return ok(arena, id, try toolResultJson(arena, result));
    }
};

fn missingRequired(arena: std.mem.Allocator, args: std.json.ObjectMap, required: []const []const u8) !?tools.ToolResult {
    var list: std.ArrayList(u8) = .empty;
    for (required) |key| {
        if (args.get(key) == null) {
            if (list.items.len > 0) try list.append(arena, ',');
            try list.print(arena, "\"{s}\"", .{key});
        }
    }
    if (list.items.len == 0) return null;
    return .{
        .text = try std.fmt.allocPrint(arena, "validating \"arguments\": validating root: required: missing properties: [{s}]", .{list.items}),
        .is_error = true,
    };
}

fn stringArg(args: std.json.ObjectMap, key: []const u8) ?[]const u8 {
    const v = args.get(key) orelse return null;
    return if (v == .string) v.string else null;
}

fn intArg(args: std.json.ObjectMap, key: []const u8) i64 {
    const v = args.get(key) orelse return 0;
    return switch (v) {
        .integer => |i| i,
        .float => |f| @intFromFloat(f),
        else => 0,
    };
}

fn toolResultJson(arena: std.mem.Allocator, r: tools.ToolResult) ![]const u8 {
    var aw: std.Io.Writer.Allocating = .init(arena);
    var s: std.json.Stringify = .{ .writer = &aw.writer };
    try s.beginObject();
    try s.objectField("content");
    try s.beginArray();
    try s.beginObject();
    try s.objectField("type");
    try s.write("text");
    try s.objectField("text");
    try s.write(r.text);
    try s.endObject();
    try s.endArray();
    if (r.structured_json) |sj| {
        try s.objectField("structuredContent");
        try s.beginWriteRaw();
        try s.writer.writeAll(sj);
        s.endWriteRaw();
    }
    if (r.is_error) {
        try s.objectField("isError");
        try s.write(true);
    }
    try s.endObject();
    return aw.written();
}

fn envelope(arena: std.mem.Allocator, id: std.json.Value, comptime field: []const u8, raw: []const u8) ![]const u8 {
    var aw: std.Io.Writer.Allocating = .init(arena);
    var s: std.json.Stringify = .{ .writer = &aw.writer };
    try s.beginObject();
    try s.objectField("jsonrpc");
    try s.write("2.0");
    try s.objectField("id");
    try s.write(id);
    try s.objectField(field);
    try s.beginWriteRaw();
    try s.writer.writeAll(raw);
    s.endWriteRaw();
    try s.endObject();
    return aw.written();
}

fn ok(arena: std.mem.Allocator, id: std.json.Value, raw_result: []const u8) !Reply {
    return .{ .status = .ok, .body = try envelope(arena, id, "result", raw_result) };
}

fn rpcError(arena: std.mem.Allocator, id: std.json.Value, code: i32, message: []const u8) !Reply {
    const err = try std.fmt.allocPrint(arena, "{{\"code\":{d},\"message\":{s}}}", .{ code, try std.json.Stringify.valueAlloc(arena, message, .{}) });
    return .{ .status = .ok, .body = try envelope(arena, id, "error", err) };
}

pub fn newWorkspaceId(arena: std.mem.Allocator) ![]const u8 {
    var b: [16]u8 = undefined;
    std.crypto.random.bytes(&b);
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    const h = std.fmt.bytesToHex(b, .lower);
    return std.fmt.allocPrint(arena, "ws_{s}-{s}-{s}-{s}-{s}", .{ h[0..8], h[8..12], h[12..16], h[16..20], h[20..32] });
}

pub fn newSessionId(buf: *[26]u8) []const u8 {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    var r: [26]u8 = undefined;
    std.crypto.random.bytes(&r);
    for (buf, r) |*o, x| o.* = alphabet[x & 31];
    return buf;
}

test "initialize, notification, tools/list, tools/call" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(.{ .sub_path = "hello.txt", .data = "hi\n" });
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const app = try App.init(arena, try tmp.dir.realpath(".", &buf));

    const init_reply = try app.handle(arena, "{\"jsonrpc\":\"2.0\",\"id\":0,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-06-18\"}}");
    try std.testing.expect(init_reply.session_id);
    try std.testing.expect(std.mem.indexOf(u8, init_reply.body, "\"protocolVersion\":\"2025-06-18\"") != null);

    const note = try app.handle(arena, "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}");
    try std.testing.expectEqual(std.http.Status.accepted, note.status);

    const list = try app.handle(arena, "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}");
    _ = try std.json.parseFromSliceLeaky(std.json.Value, arena, list.body, .{});

    const call = try app.handle(arena, "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"read\",\"arguments\":{\"workspaceId\":\"default\",\"path\":\"hello.txt\"}}}");
    try std.testing.expectEqualStrings("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"content\":[{\"type\":\"text\",\"text\":\"hi\"}],\"structuredContent\":{\"result\":\"hi\"}}}", call.body);
}
