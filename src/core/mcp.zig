//! MCP over Streamable HTTP, stateless JSON-response mode (as devspace-go
//! configures the Go SDK: Stateless + JSONResponse). One POST carries one
//! JSON-RPC message; requests get `application/json`, notifications get 202.
//! No SSE stream is needed: the server never sends server-initiated messages.

const std = @import("std");
const access = @import("access.zig");
const workspaces = @import("workspaces.zig");
const common = @import("tool_common.zig");
const validate = @import("validate.zig");
const activity = @import("activity.zig");

/// Characters for the subject part of activity lines (the console sets it
/// from its window width).
pub var activity_width: usize = 100;
const log = @import("log.zig");
const fs_tools = @import("tools_fs.zig");
const search_tools = @import("tools_search.zig");
const shell_tools = @import("tools_shell.zig");
const watchdog = @import("watchdog.zig");

pub const server_name = "devspace";
pub const server_version = "3.1.0";
pub const latest_protocol = "2025-11-25";
pub const supported_protocols = [_][]const u8{ "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05" };

const base_instructions =
    "Use DevSpace as a local coding workspace. Call open_workspace once per project folder or worktree to obtain a workspaceId; if local absolute paths are blocked by the client, call open_default_workspace instead. Reuse that same workspaceId for all later file, search, edit, write, mkdir, move, and shell tools in that folder. If the workspaceId becomes stale after reconnecting, pass workspaceId 'default' or 'latest' to use the most recent/default workspace. Follow instructions returned by open_workspace. Before working under a path listed in availableAgentsFiles, use read to inspect that instruction file and follow it. Prefer read, grep, glob, and ls for file inspection. Prefer edit for targeted modifications, write only for new files or complete rewrites, mkdir for directory creation, move for moves/renames, and bash for tests, builds, git inspection, package scripts, and commands that are better executed by the shell. Do not create, move, rename, or modify files with bash. On Windows, bash uses PowerShell.exe; on Unix, bash.";

/// Addition to the Go text (intended difference): background jobs.
const jobs_instructions = " Run long-running processes such as dev servers or watchers with bash background: true and manage them with bash_jobs.";

const full_access_instructions = " Full disk access is enabled: besides the open workspace, file tools (read, ls, grep, glob, write, edit, mkdir, move) and the shell workingDirectory accept absolute paths anywhere on this machine's local drives, read-write, and open_workspace accepts any local folder. Relative paths still resolve against the workspace; paths outside it are shown absolute. Use plain drive paths (C:\\... or /...); UNC and device paths are refused, and a few credential stores (SSH private keys, Windows Credential Manager, browser password databases, GitHub CLI tokens) and DevSpace's own settings and state (devspace.toml and its copies, .devspace-state) stay blocked.";

pub fn instructionsFor(a: std.mem.Allocator, policy: *const access.Policy, origin: access.Origin) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(a, base_instructions);
    if (policy.fullAccess(origin)) {
        try out.appendSlice(a, full_access_instructions);
    } else {
        const roots = policy.rootsFor(origin);
        if (roots.len > 0) {
            try out.appendSlice(a, " Besides the open workspace, file tools also accept absolute paths inside these folders: ");
            for (roots, 0..) |r, i| {
                if (i > 0) try out.appendSlice(a, "; ");
                try out.print(a, "{s} ({s})", .{ r.canonical, if (r.writable) "read-write" else "read-only" });
            }
            try out.appendSlice(a, ". Paths there are always shown absolute; credential and system locations inside them stay blocked.");
        }
    }
    try out.appendSlice(a, jobs_instructions);
    return out.items;
}

pub const definitions_json = @embedFile("tool_defs.json");

pub const Reply = struct {
    status: std.http.Status,
    content_type: []const u8 = "application/json",
    body: []const u8 = "",
    /// Send a fresh Mcp-Session-Id header (initialize only; the Go SDK does
    /// this even in stateless mode, and clients ignore it otherwise).
    session_id: bool = false,
};

const ToolFn = *const fn (c: *const common.Ctx, args: std.json.ObjectMap) anyerror!common.Result;

const tool_table = [_]struct { name: []const u8, f: ToolFn }{
    .{ .name = "open_workspace", .f = fs_tools.openWorkspace },
    .{ .name = "open_default_workspace", .f = fs_tools.openDefaultWorkspace },
    .{ .name = "read", .f = fs_tools.read },
    .{ .name = "write", .f = fs_tools.write },
    .{ .name = "mkdir", .f = fs_tools.mkdir },
    .{ .name = "move", .f = fs_tools.move },
    .{ .name = "edit", .f = fs_tools.edit },
    .{ .name = "ls", .f = fs_tools.ls },
    .{ .name = "grep", .f = search_tools.grep },
    .{ .name = "glob", .f = search_tools.glob },
    .{ .name = "bash", .f = shell_tools.bash },
    .{ .name = "bash_jobs", .f = shell_tools.bashJobs },
};

pub const App = struct {
    arena: std.heap.ArenaAllocator,
    reg: *workspaces.Registry,
    policy: *const access.Policy,
    shell: *shell_tools.Shell,
    schemas: std.StringHashMapUnmanaged(std.json.Value) = .empty,
    instructions_local: []const u8 = "",
    instructions_remote: []const u8 = "",

    pub fn init(gpa: std.mem.Allocator, reg: *workspaces.Registry, policy: *const access.Policy, shell: *shell_tools.Shell) !*App {
        const self = try gpa.create(App);
        self.* = .{ .arena = .init(gpa), .reg = reg, .policy = policy, .shell = shell };
        const a = self.arena.allocator();
        const defs = try std.json.parseFromSliceLeaky(std.json.Value, a, definitions_json, .{});
        for (defs.array.items) |d| {
            try self.schemas.put(a, d.object.get("name").?.string, d.object.get("inputSchema").?);
        }
        self.instructions_local = try instructionsFor(a, policy, .local);
        self.instructions_remote = try instructionsFor(a, policy, .remote);
        return self;
    }

    pub fn deinit(self: *App) void {
        const gpa = self.arena.child_allocator;
        self.arena.deinit();
        gpa.destroy(self);
    }

    /// Handles one POST body. All allocations go to `arena` (per request).
    /// `cancel_event` is signalled when the client disconnects.
    pub fn handle(self: *const App, arena: std.mem.Allocator, body: []const u8, origin: access.Origin, cancel_event: ?@import("os.zig").Event) !Reply {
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
            return .{ .status = .ok, .session_id = true, .body = try self.initialize(arena, id, params, origin) };
        } else if (std.mem.eql(u8, method, "ping")) {
            return ok(arena, id, "{}");
        } else if (std.mem.eql(u8, method, "tools/list")) {
            return ok(arena, id, try std.fmt.allocPrint(arena, "{{\"tools\":{s}}}", .{definitions_json}));
        } else if (std.mem.eql(u8, method, "resources/list")) {
            return ok(arena, id, "{\"resources\":[]}");
        } else if (std.mem.eql(u8, method, "resources/templates/list")) {
            return ok(arena, id, "{\"resourceTemplates\":[]}");
        } else if (std.mem.eql(u8, method, "prompts/list")) {
            return ok(arena, id, "{\"prompts\":[]}");
        } else if (std.mem.eql(u8, method, "tools/call")) {
            return self.toolsCall(arena, id, params, origin, cancel_event);
        }
        // Intentional difference from the Go SDK (which answers HTTP 400 with
        // plain text): a proper JSON-RPC "method not found".
        return rpcError(arena, id, -32601, try std.fmt.allocPrint(arena, "method not found: {s}", .{method}));
    }

    fn initialize(self: *const App, arena: std.mem.Allocator, id: std.json.Value, params: ?std.json.ObjectMap, origin: access.Origin) ![]const u8 {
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
        try s.write(if (origin == .local) self.instructions_local else self.instructions_remote);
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

    /// The activity line for one call (activity.zig).
    fn report(self: *const App, arena: std.mem.Allocator, name: []const u8, args: std.json.ObjectMap, r: common.Result, ms: u64) void {
        const ws = if (args.get("workspaceId")) |v| (if (v == .string) v.string else "default") else "default";
        const root = if (std.mem.eql(u8, name, "open_workspace")) null else self.reg.rootOf(arena, ws);
        log.activity(activity.line(arena, .{
            .tool = name,
            .args = args,
            .root = root,
            .is_error = r.is_error,
            .error_text = if (r.is_error) r.text else "",
            .exit_code = r.exit_code,
            .timed_out = r.timed_out,
            .ms = ms,
            .width = activity_width,
        }));
    }

    fn toolsCall(self: *const App, arena: std.mem.Allocator, id: std.json.Value, params: ?std.json.ObjectMap, origin: access.Origin, cancel_event: ?@import("os.zig").Event) !Reply {
        const p = params orelse return rpcError(arena, id, -32602, "missing params");
        const name_v = p.get("name") orelse return rpcError(arena, id, -32602, "missing tool name");
        if (name_v != .string) return rpcError(arena, id, -32602, "tool name must be a string");
        const name = name_v.string;
        const args_v: std.json.Value = p.get("arguments") orelse .{ .object = std.json.ObjectMap.init(arena) };

        const f: ToolFn = for (tool_table) |t| {
            if (std.mem.eql(u8, t.name, name)) break t.f;
        } else return rpcError(arena, id, -32602, try std.fmt.allocPrint(arena, "unknown tool \"{s}\"", .{name}));

        const c: common.Ctx = .{ .a = arena, .reg = self.reg, .policy = self.policy, .origin = origin, .tool = name, .cancel_event = cancel_event, .shell = self.shell };
        if (self.schemas.get(name)) |schema| {
            if (try validate.validateArguments(arena, schema, args_v)) |msg| {
                const r: common.Result = .{ .text = msg, .is_error = true };
                self.report(arena, name, if (args_v == .object) args_v.object else std.json.ObjectMap.init(arena), r, 0);
                return ok(arena, id, try toolResultJson(arena, r));
            }
        }
        const args = if (args_v == .object) args_v.object else std.json.ObjectMap.init(arena);
        var timer = std.time.Timer.start() catch null;
        const wd = watchdog.begin(std.fmt.allocPrint(arena, "tool {s}", .{name}) catch name, toolBudgetMs(name, args));
        defer watchdog.end(wd);
        const result = f(&c, args) catch |e| blk: {
            log.err("tool {s} failed: {s}", .{ name, @errorName(e) });
            break :blk common.Result{ .text = try std.fmt.allocPrint(arena, "internal error: {s}", .{@errorName(e)}), .is_error = true };
        };
        const ms = if (timer) |*t| t.read() / std.time.ns_per_ms else 0;
        self.report(arena, name, args, result, ms);
        return ok(arena, id, try toolResultJson(arena, result));
    }
};

/// Stall budget of one call: shell commands may run up to their timeout.
fn toolBudgetMs(name: []const u8, args: std.json.ObjectMap) u64 {
    if (std.mem.eql(u8, name, "bash") or std.mem.eql(u8, name, "bash_jobs")) {
        var t: i64 = fs_tools.int(args, "timeout");
        if (t <= 0) t = shell_tools.default_timeout_s;
        if (t > shell_tools.max_timeout_s) t = shell_tools.max_timeout_s;
        return @as(u64, @intCast(t)) * 1000 + 15_000;
    }
    return 60_000;
}

fn toolResultJson(arena: std.mem.Allocator, r: common.Result) ![]const u8 {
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
    if (r.structured) |sj| {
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

pub fn newSessionId(buf: *[26]u8) []const u8 {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    var r: [26]u8 = undefined;
    std.crypto.random.bytes(&r);
    for (buf, r) |*o, x| o.* = alphabet[x & 31];
    return buf;
}

test "initialize, notification, tools/list, tools/call, validation" {
    const gpa = std.testing.allocator;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(.{ .sub_path = "hello.txt", .data = "hi\n" });
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const root = try tmp.dir.realpath(".", &buf);
    const policy = try access.Policy.init(gpa, .{ .mode = .off });
    defer policy.deinit(gpa);
    const reg = try workspaces.Registry.init(gpa, &.{root}, policy, null, null);
    defer reg.deinit();
    const shell = try shell_tools.Shell.init(gpa, "auto", null);
    defer shell.deinit();
    const app = try App.init(gpa, reg, policy, shell);
    defer app.deinit();

    const init_reply = try app.handle(arena, "{\"jsonrpc\":\"2.0\",\"id\":0,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-06-18\"}}", .local, null);
    try std.testing.expect(init_reply.session_id);
    try std.testing.expect(std.mem.indexOf(u8, init_reply.body, "\"protocolVersion\":\"2025-06-18\"") != null);

    const note = try app.handle(arena, "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}", .local, null);
    try std.testing.expectEqual(std.http.Status.accepted, note.status);

    const list = try app.handle(arena, "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}", .local, null);
    _ = try std.json.parseFromSliceLeaky(std.json.Value, arena, list.body, .{});

    const call = try app.handle(arena, "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"read\",\"arguments\":{\"workspaceId\":\"default\",\"path\":\"hello.txt\"}}}", .local, null);
    try std.testing.expectEqualStrings("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"content\":[{\"type\":\"text\",\"text\":\"hi\"}],\"structuredContent\":{\"result\":\"hi\"}}}", call.body);

    const bad = try app.handle(arena, "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"read\",\"arguments\":{\"path\":\"hello.txt\"}}}", .local, null);
    try std.testing.expect(std.mem.indexOf(u8, bad.body, "required: missing properties: [\\\"workspaceId\\\"]") != null);
}
