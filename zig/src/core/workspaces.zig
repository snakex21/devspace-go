//! Workspace registry (Go: internal/workspace/workspace.go + store).
//!
//! IDs survive restarts through `<state>\workspaces.tsv` (id, root, mode,
//! last-used unix seconds), which replaces Go's SQLite database (decision D3).

const std = @import("std");
const paths = @import("paths.zig");
const access = @import("access.zig");
const log = @import("log.zig");

pub const Workspace = struct {
    id: []const u8,
    root: []const u8,
    mode: []const u8 = "checkout",
    last_used: i64 = 0,
};

pub const AgentsFile = struct { path: []const u8, content: []const u8 };

pub const Opened = struct {
    ws: Workspace,
    agents_files: []const AgentsFile,
    available: []const []const u8,
};

const max_rows = 500;
const touch_interval_s = 30;
const walk_max_files = 5000;
const walk_timeout_ns = 3 * std.time.ns_per_s;

const skipped_dirs = [_][]const u8{
    ".git", ".hg", ".svn", ".devspace", ".devspace-state", ".webcoder", ".webcoder-state",
    "node_modules", "dist", "build", ".next", ".turbo", ".cache",
};

pub fn isSkippedWorkspaceDir(name: []const u8) bool {
    for (skipped_dirs) |d| if (std.mem.eql(u8, d, name)) return true;
    return false;
}

pub const Registry = struct {
    gpa: std.mem.Allocator,
    /// Owns all workspace strings (they live as long as the registry).
    arena: std.heap.ArenaAllocator,
    mutex: std.Thread.Mutex = .{},
    persist_mutex: std.Thread.Mutex = .{},
    map: std.StringHashMapUnmanaged(Workspace) = .empty,
    last_used_id: ?[]const u8 = null,
    allowed_roots: []const []const u8,
    policy: *const access.Policy,
    store_path: ?[]const u8,
    agent_dir: ?[]const u8,

    pub fn init(gpa: std.mem.Allocator, allowed_roots: []const []const u8, policy: *const access.Policy, state_dir: ?[]const u8, agent_dir: ?[]const u8) !*Registry {
        const r = try gpa.create(Registry);
        r.* = .{
            .gpa = gpa,
            .arena = .init(gpa),
            .allowed_roots = allowed_roots,
            .policy = policy,
            .store_path = null,
            .agent_dir = agent_dir,
        };
        if (state_dir) |dir| {
            r.store_path = try std.fs.path.join(r.arena.allocator(), &.{ dir, "workspaces.tsv" });
            r.load() catch |e| log.detail("workspaces.tsv not loaded: {s}", .{@errorName(e)});
        }
        return r;
    }

    pub fn deinit(r: *Registry) void {
        r.map.deinit(r.gpa);
        r.arena.deinit();
        r.gpa.destroy(r);
    }

    fn load(r: *Registry) !void {
        const a = r.arena.allocator();
        const text = std.fs.cwd().readFileAlloc(a, r.store_path.?, 4 << 20) catch |e| switch (e) {
            error.FileNotFound => return,
            else => return e,
        };
        var lines = std.mem.splitScalar(u8, text, '\n');
        var newest: i64 = -1;
        while (lines.next()) |line0| {
            const line = std.mem.trimRight(u8, line0, "\r");
            var f = std.mem.splitScalar(u8, line, '\t');
            const id = f.next() orelse continue;
            const root = f.next() orelse continue;
            const mode = f.next() orelse "checkout";
            const t = std.fmt.parseInt(i64, f.next() orelse "0", 10) catch 0;
            if (!std.mem.startsWith(u8, id, "ws_") or root.len == 0) continue;
            try r.map.put(r.gpa, id, .{ .id = id, .root = root, .mode = mode, .last_used = t });
            if (t > newest) {
                newest = t;
                r.last_used_id = null; // the latest row is the fallback, see defaultWorkspace
            }
        }
    }

    /// Writes the table (newest rows first, capped). Never under `mutex` (L6).
    fn persist(r: *Registry) void {
        const path = r.store_path orelse return;
        var arena = std.heap.ArenaAllocator.init(r.gpa);
        defer arena.deinit();
        const a = arena.allocator();
        var rows: std.ArrayList(Workspace) = .empty;
        {
            r.mutex.lock();
            defer r.mutex.unlock();
            var it = r.map.valueIterator();
            while (it.next()) |w| rows.append(a, w.*) catch return;
        }
        std.mem.sort(Workspace, rows.items, {}, struct {
            fn lt(_: void, x: Workspace, y: Workspace) bool {
                return x.last_used > y.last_used;
            }
        }.lt);
        var out: std.ArrayList(u8) = .empty;
        for (rows.items[0..@min(rows.items.len, max_rows)]) |w|
            out.print(a, "{s}\t{s}\t{s}\t{d}\n", .{ w.id, w.root, w.mode, w.last_used }) catch return;
        r.persist_mutex.lock();
        defer r.persist_mutex.unlock();
        const tmp = std.fmt.allocPrint(a, "{s}.tmp", .{path}) catch return;
        std.fs.cwd().writeFile(.{ .sub_path = tmp, .data = out.items }) catch |e| {
            log.detail("could not persist workspaces: {s}", .{@errorName(e)});
            return;
        };
        std.fs.cwd().rename(tmp, path) catch {};
    }

    /// Go allowRoot: inside a configured root, or (full access) any plain
    /// absolute folder that no deny rule covers.
    fn allowRoot(r: *Registry, a: std.mem.Allocator, root_path: []const u8, origin: access.Origin, d: *paths.Diag) paths.Error![]const u8 {
        const clean = try paths.clean(a, root_path);
        for (r.allowed_roots) |ar| if (paths.isInsideRoot(a, clean, ar)) return clean;
        if (!r.policy.fullAccess(origin)) return d.set(a, "path {s} is outside allowed roots", .{root_path});
        if (!paths.isAbs(root_path)) return d.set(a, "workspace path {s} must be absolute", .{root_path});
        try r.policy.checkWorkspaceRoot(a, clean, origin, d);
        return clean;
    }

    /// The folder of a workspace id ("default"/"latest" included), copied
    /// into `a`; no side effects (for the activity line).
    pub fn rootOf(r: *Registry, a: std.mem.Allocator, id0: []const u8) ?[]const u8 {
        const id = std.mem.trim(u8, id0, " \t");
        r.mutex.lock();
        defer r.mutex.unlock();
        const key = if (id.len == 0 or std.ascii.eqlIgnoreCase(id, "default") or std.ascii.eqlIgnoreCase(id, "latest") or std.ascii.eqlIgnoreCase(id, "last"))
            (r.last_used_id orelse return null)
        else
            id;
        const w = r.map.get(key) orelse return null;
        return a.dupe(u8, w.root) catch null;
    }

    pub fn defaultRoot(r: *Registry, a: std.mem.Allocator) []const u8 {
        if (r.allowed_roots.len > 0 and std.mem.trim(u8, r.allowed_roots[0], " ").len > 0) return r.allowed_roots[0];
        return std.process.getCwdAlloc(a) catch ".";
    }

    /// Go OpenWorkspaceAs. Results are allocated in `a` (the request arena).
    pub fn open(r: *Registry, a: std.mem.Allocator, origin: access.Origin, path0: []const u8, mode: []const u8, d: *paths.Diag) paths.Error!Opened {
        var path = path0;
        const trimmed = std.mem.trim(u8, path, " \t");
        if (trimmed.len == 0 or std.ascii.eqlIgnoreCase(trimmed, "default")) path = r.defaultRoot(a);
        if (std.mem.eql(u8, mode, "worktree")) return d.set(a, "worktree mode not yet implemented in Go version", .{});
        return r.openCheckout(a, path, origin, d);
    }

    pub fn openDefault(r: *Registry, a: std.mem.Allocator, d: *paths.Diag) paths.Error!Opened {
        return r.openCheckout(a, r.defaultRoot(a), .remote, d);
    }

    fn openCheckout(r: *Registry, a: std.mem.Allocator, root_path: []const u8, origin: access.Origin, d: *paths.Diag) paths.Error!Opened {
        var d2: paths.Diag = .{};
        const root = r.allowRoot(a, root_path, origin, &d2) catch |e| switch (e) {
            error.Denied => return d.set(a, "workspace root not allowed: {s}", .{d2.msg}),
            else => return e,
        };
        std.fs.cwd().makePath(root) catch |e| return d.set(a, "create workspace root: {s}", .{@errorName(e)});
        if (paths.lstat(a, root).kind != .dir) return d.set(a, "workspace root must be a directory: {s}", .{root_path});

        const ra = r.arena.allocator();
        const ws: Workspace = blk: {
            r.mutex.lock();
            defer r.mutex.unlock();
            const w: Workspace = .{
                .id = try newId(ra),
                .root = try ra.dupe(u8, root),
                .last_used = std.time.timestamp(),
            };
            try r.map.put(r.gpa, w.id, w);
            r.last_used_id = w.id;
            break :blk w;
        };
        r.persist();
        const agents = try r.loadAgentsFiles(a, root);
        const available = try findAvailableAgentsFiles(a, root, agents);
        return .{ .ws = ws, .agents_files = agents, .available = available };
    }

    /// Go GetWorkspaceAs.
    pub fn get(r: *Registry, a: std.mem.Allocator, id0: []const u8, origin: access.Origin, d: *paths.Diag) paths.Error!Workspace {
        const id = std.mem.trim(u8, id0, " \t");
        if (id.len == 0 or std.ascii.eqlIgnoreCase(id, "default") or std.ascii.eqlIgnoreCase(id, "latest") or std.ascii.eqlIgnoreCase(id, "last"))
            return r.defaultWorkspace(a, origin, d);
        const found: ?Workspace = blk: {
            r.mutex.lock();
            defer r.mutex.unlock();
            break :blk r.map.get(id);
        };
        const ws = found orelse return d.set(a, "unknown workspaceId: {s}. Call open_workspace first", .{id});
        var d2: paths.Diag = .{};
        _ = r.allowRoot(a, ws.root, origin, &d2) catch |e| switch (e) {
            error.Denied => return d.set(a, "workspace root not allowed: {s}", .{d2.msg}),
            else => return e,
        };
        r.markUsed(ws.id);
        return ws;
    }

    fn markUsed(r: *Registry, id: []const u8) void {
        const now = std.time.timestamp();
        var do_persist = false;
        {
            r.mutex.lock();
            defer r.mutex.unlock();
            const changed = r.last_used_id == null or !std.mem.eql(u8, r.last_used_id.?, id);
            if (r.map.getPtr(id)) |w| {
                if (changed or now - w.last_used >= touch_interval_s) {
                    w.last_used = now;
                    do_persist = true;
                }
                r.last_used_id = w.id;
            }
        }
        if (do_persist) r.persist();
    }

    fn defaultWorkspace(r: *Registry, a: std.mem.Allocator, origin: access.Origin, d: *paths.Diag) paths.Error!Workspace {
        const pick: ?[]const u8 = blk: {
            r.mutex.lock();
            defer r.mutex.unlock();
            if (r.last_used_id) |id| break :blk id;
            var best: ?Workspace = null;
            var it = r.map.valueIterator();
            while (it.next()) |w| if (best == null or w.last_used > best.?.last_used) {
                best = w.*;
            };
            break :blk if (best) |b| b.id else null;
        };
        if (pick) |id| return r.get(a, id, origin, d);
        const opened = try r.openDefault(a, d);
        return opened.ws;
    }

    fn loadAgentsFiles(r: *Registry, a: std.mem.Allocator, root: []const u8) ![]const AgentsFile {
        var files: std.ArrayList(AgentsFile) = .empty;
        var seen: std.ArrayList([]const u8) = .empty; // canonical paths (Windows names are case-insensitive)
        const names = [_][]const u8{ "AGENTS.md", "AGENTS.MD", "CLAUDE.md", "CLAUDE.MD" };
        for (names) |name| {
            for ([_]?[]const u8{ root, r.agent_dir }, 0..) |dir_opt, k| {
                const dir = dir_opt orelse continue;
                if (k == 1 and paths.samePath(a, dir, root)) continue;
                const p = try std.fs.path.join(a, &.{ dir, name });
                const content = std.fs.cwd().readFileAlloc(a, p, 4 << 20) catch continue;
                const canon = paths.realPath(a, p) catch p;
                var dup = false;
                for (seen.items) |s| if (std.mem.eql(u8, s, canon)) {
                    dup = true;
                };
                if (dup) continue;
                try seen.append(a, canon);
                try files.append(a, .{ .path = try paths.formatPath(a, p, root), .content = content });
            }
        }
        return files.items;
    }
};

/// Walks the root (bounded) and lists AGENTS.md / CLAUDE.md files that were
/// not loaded, as slash paths relative to the root, in Go's walk order.
fn findAvailableAgentsFiles(a: std.mem.Allocator, root: []const u8, loaded: []const AgentsFile) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var timer = std.time.Timer.start() catch return out.items;
    var files_seen: usize = 0;
    var stack: std.ArrayList([]const u8) = .empty;
    try stack.append(a, "");
    // Depth-first in lexical order, like filepath.Walk.
    walk: while (stack.pop()) |rel_dir| {
        const abs = if (rel_dir.len == 0) root else try std.fs.path.join(a, &.{ root, rel_dir });
        var dir = std.fs.cwd().openDir(abs, .{ .iterate = true }) catch continue;
        defer dir.close();
        var entries: std.ArrayList(std.fs.Dir.Entry) = .empty;
        var it = dir.iterate();
        while (it.next() catch null) |e| try entries.append(a, .{ .name = try a.dupe(u8, e.name), .kind = e.kind });
        std.mem.sort(std.fs.Dir.Entry, entries.items, {}, struct {
            fn lt(_: void, x: std.fs.Dir.Entry, y: std.fs.Dir.Entry) bool {
                return std.mem.lessThan(u8, x.name, y.name);
            }
        }.lt);
        var subdirs: std.ArrayList([]const u8) = .empty;
        for (entries.items) |e| {
            if (timer.read() >= walk_timeout_ns) break :walk;
            const rel = if (rel_dir.len == 0) e.name else try std.fmt.allocPrint(a, "{s}/{s}", .{ rel_dir, e.name });
            if (e.kind == .directory) {
                // Zig reports junctions as directories; Go's walk does not
                // follow them (a junction to a parent would loop).
                const link = paths.lstat(a, try std.fs.path.join(a, &.{ root, rel })).link;
                if (!link and !isSkippedWorkspaceDir(e.name)) try subdirs.append(a, rel);
                continue;
            }
            files_seen += 1;
            if (files_seen > walk_max_files) break :walk;
            if (!std.mem.eql(u8, e.name, "AGENTS.md") and !std.mem.eql(u8, e.name, "CLAUDE.md")) continue;
            var is_loaded = false;
            for (loaded) |l| if (paths.eqlFold(a, l.path, rel)) {
                is_loaded = true;
            };
            if (!is_loaded) try out.append(a, rel);
        }
        // Push in reverse so the lexically first subdirectory is visited next.
        // (Go visits a directory's files and subdirectories interleaved in
        // name order; listing files before deeper levels matches it for
        // the AGENTS/CLAUDE names, which sort before most directory names.)
        var i = subdirs.items.len;
        while (i > 0) {
            i -= 1;
            try stack.append(a, subdirs.items[i]);
        }
    }
    return out.items;
}

pub fn newId(a: std.mem.Allocator) ![]const u8 {
    var b: [16]u8 = undefined;
    std.crypto.random.bytes(&b);
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    const h = std.fmt.bytesToHex(b, .lower);
    return std.fmt.allocPrint(a, "ws_{s}-{s}-{s}-{s}-{s}", .{ h[0..8], h[8..12], h[12..16], h[16..20], h[20..32] });
}

test "open, get by id/default, persistence" {
    if (!paths.is_windows) return error.SkipZigTest;
    const gpa = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.makePath("root/deep");
    try tmp.dir.makePath("state");
    try tmp.dir.writeFile(.{ .sub_path = "root/AGENTS.md", .data = "top" });
    try tmp.dir.writeFile(.{ .sub_path = "root/deep/AGENTS.md", .data = "deep" });
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const base = try a.dupe(u8, try tmp.dir.realpath(".", &buf));
    const root = try std.fs.path.join(a, &.{ base, "root" });
    const state = try std.fs.path.join(a, &.{ base, "state" });
    const policy = try access.Policy.init(gpa, .{ .mode = .off, .audit = false });
    defer policy.deinit(gpa);

    const roots = [_][]const u8{root};
    var reg = try Registry.init(gpa, &roots, policy, state, null);
    var d: paths.Diag = .{};
    const o = try reg.openDefault(a, &d);
    try std.testing.expectEqual(@as(usize, 1), o.agents_files.len); // AGENTS.MD is the same file on Windows
    try std.testing.expectEqualStrings("AGENTS.md", o.agents_files[0].path);
    try std.testing.expectEqual(@as(usize, 1), o.available.len);
    try std.testing.expectEqualStrings("deep/AGENTS.md", o.available[0]);
    const id = try a.dupe(u8, o.ws.id);
    _ = try reg.get(a, id, .remote, &d);
    _ = try reg.get(a, "latest", .remote, &d);
    try std.testing.expectError(error.Denied, reg.get(a, "ws_nope", .remote, &d));
    try std.testing.expectError(error.Denied, reg.open(a, .remote, base, "checkout", &d));
    reg.deinit();

    // A new registry restores the ID from workspaces.tsv.
    reg = try Registry.init(gpa, &roots, policy, state, null);
    defer reg.deinit();
    const again = try reg.get(a, id, .remote, &d);
    try std.testing.expectEqualStrings(root, again.root);
}
