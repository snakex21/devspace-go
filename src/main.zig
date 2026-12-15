//! devspace (proof): `devspace [serve] [--host H] [--port N] [--root DIR]`.
//! With no arguments (double-click) it reads devspace.toml next to the exe
//! and creates a commented one on first run. Flags are optional overrides.

const std = @import("std");
const core = @import("devspace_core");

const default_config =
    \\# DevSpace configuration. Edit by hand or in the GUI; both stay in sync.
    \\# Strings in single quotes are literal (good for Windows paths).
    \\
    \\# Address of the local MCP server (ChatGPT reaches it through the tunnel).
    \\host = '127.0.0.1'
    \\port = 7676
    \\
    \\# Folders ChatGPT may work in. The first one is the default workspace.
    \\# Example: roots = ['D:\Projects', 'C:\Users\me\code']
    \\roots = []
    \\
;

const Config = struct {
    host: []const u8 = "127.0.0.1",
    port: u16 = 7676,
    roots: std.ArrayList([]const u8) = .empty,
};

fn parseValueString(v: []const u8) ?[]const u8 {
    if (v.len >= 2 and ((v[0] == '\'' and v[v.len - 1] == '\'') or (v[0] == '"' and v[v.len - 1] == '"'))) return v[1 .. v.len - 1];
    return null;
}

/// Tiny TOML subset for the proof: `key = 'str' | "str" | int | ['a', 'b']`.
fn loadConfig(arena: std.mem.Allocator, path: []const u8, cfg: *Config) !void {
    const text = try std.fs.cwd().readFileAlloc(arena, path, 1 << 20);
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const eq = std.mem.indexOfScalar(u8, line, '=') orelse continue;
        const key = std.mem.trim(u8, line[0..eq], " \t");
        const val = std.mem.trim(u8, line[eq + 1 ..], " \t");
        if (std.mem.eql(u8, key, "host")) {
            cfg.host = parseValueString(val) orelse cfg.host;
        } else if (std.mem.eql(u8, key, "port")) {
            cfg.port = std.fmt.parseInt(u16, val, 10) catch cfg.port;
        } else if (std.mem.eql(u8, key, "roots")) {
            if (val.len < 2 or val[0] != '[') continue;
            const inner = val[1 .. std.mem.lastIndexOfScalar(u8, val, ']') orelse val.len];
            var items = std.mem.splitScalar(u8, inner, ',');
            while (items.next()) |item| {
                if (parseValueString(std.mem.trim(u8, item, " \t"))) |s| try cfg.roots.append(arena, s);
            }
        }
    }
}

pub fn main() !void {
    var arena_state = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    var stdout_buf: [1024]u8 = undefined;
    var stdout_w = std.fs.File.stdout().writer(&stdout_buf);
    const out = &stdout_w.interface;

    var cfg: Config = .{};
    const exe_dir = try std.fs.selfExeDirPathAlloc(arena);
    const cfg_path = try std.fs.path.join(arena, &.{ exe_dir, "devspace.toml" });
    std.fs.cwd().access(cfg_path, .{}) catch {
        std.fs.cwd().writeFile(.{ .sub_path = cfg_path, .data = default_config }) catch {};
    };
    loadConfig(arena, cfg_path, &cfg) catch {};

    // Optional overrides.
    var cli_roots: std.ArrayList([]const u8) = .empty;
    const args = try std.process.argsAlloc(arena);
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (std.mem.eql(u8, a, "serve")) continue;
        if (i + 1 < args.len and std.mem.eql(u8, a, "--port")) {
            i += 1;
            cfg.port = try std.fmt.parseInt(u16, args[i], 10);
        } else if (i + 1 < args.len and std.mem.eql(u8, a, "--host")) {
            i += 1;
            cfg.host = args[i];
        } else if (i + 1 < args.len and std.mem.eql(u8, a, "--root")) {
            i += 1;
            try cli_roots.append(arena, args[i]);
        } else {
            try out.print("unknown argument: {s}\nusage: devspace [serve] [--host H] [--port N] [--root DIR]\n", .{a});
            try out.flush();
            std.process.exit(2);
        }
    }
    if (cli_roots.items.len > 0) cfg.roots = cli_roots;

    if (cfg.roots.items.len == 0) {
        try out.print("No folders configured. Add one to roots in:\n  {s}\nthen start DevSpace again.\n", .{cfg_path});
        try out.flush();
        std.Thread.sleep(15 * std.time.ns_per_s); // keep a double-clicked console readable
        std.process.exit(1);
    }

    const app = try arena.create(core.mcp.App);
    app.* = try core.mcp.App.init(arena, cfg.roots.items[0]);
    var server = core.http_server.Server.listen(app, cfg.host, cfg.port) catch |err| {
        try out.print("Cannot listen on {s}:{d}: {s}\n", .{ cfg.host, cfg.port, @errorName(err) });
        try out.flush();
        std.process.exit(1);
    };
    try out.print("DevSpace (Zig proof) on http://{s}:{d}/mcp  root: {s}\n", .{ cfg.host, server.port(), app.workspace.root });
    try out.flush();
    server.serveForever();
}
