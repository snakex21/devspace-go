//! Outside-workspace access policy (Go: internal/workspace/access.go, audit.go).
//!
//! Modes: `full` (any plain local path, small deny list), `roots` (only the
//! configured extra roots, broad deny list), `off` (workspace only). The
//! policy is immutable after `init`; only the audit log has state.

const std = @import("std");
const paths = @import("paths.zig");
const builtin = @import("builtin");
const log = @import("log.zig");

pub const Mode = enum { full, roots, off };
pub const Op = enum {
    read,
    write,
    move,
    exec,
    fn writes(o: Op) bool {
        return o != .read;
    }
};
pub const Origin = enum { local, remote };

pub const ExtraRoot = struct { path: []const u8, writable: bool };

pub const Settings = struct {
    mode: Mode,
    extra_roots: []const ExtraRoot = &.{},
    remote: bool = true,
    deny: []const []const u8 = &.{},
    deny_defaults: bool = true,
    audit: bool = true,
    /// DevSpace's own files that the AI must not touch (config file, token
    /// file, state folder, legacy Go folders).
    own_paths: []const []const u8 = &.{},
    state_dir: ?[]const u8 = null,
};

const DenyRule = struct { path: []const u8, reason: []const u8, system: bool = false };
pub const Root = struct { configured: []const u8, canonical: []const u8, writable: bool };

pub const Policy = struct {
    arena: std.heap.ArenaAllocator,
    mode: Mode,
    remote: bool,
    roots: []Root = &.{},
    deny: []DenyRule = &.{},
    names_full: bool = false,
    names_on: bool = false,
    audit: ?Audit = null,
    problems: std.ArrayList([]const u8) = .empty,

    pub fn init(gpa: std.mem.Allocator, s: Settings) !*Policy {
        const p = try gpa.create(Policy);
        p.* = .{ .arena = .init(gpa), .mode = s.mode, .remote = s.remote };
        const a = p.arena.allocator();
        var deny: std.ArrayList(DenyRule) = .empty;
        const loc = try Locations.get(a);
        if (s.deny_defaults) {
            if (s.mode == .full) {
                try fullModeDenyRules(a, loc, &deny);
                p.names_full = true;
            } else {
                try builtinDenyRules(a, loc, &deny);
            }
            p.names_on = true;
            for (s.own_paths) |own| try deny.append(a, .{ .path = own, .reason = "DevSpace settings and state" });
        }
        for (s.deny) |entry0| {
            const entry = std.mem.trim(u8, entry0, " \t");
            if (entry.len == 0) continue;
            if (!paths.isAbs(entry)) {
                try p.problems.append(a, try std.fmt.allocPrint(a, "deny entry \"{s}\" is not an absolute path and is ignored", .{entry}));
                continue;
            }
            try deny.append(a, .{ .path = entry, .reason = "configured deny entry" });
        }
        // Add canonical forms (8.3 names, links) of every rule.
        const n = deny.items.len;
        for (0..n) |i| {
            var rule = deny.items[i];
            rule.path = try paths.clean(a, rule.path);
            deny.items[i] = rule;
            if (paths.canonicalize(a, rule.path)) |canon| {
                if (!paths.eqlFold(a, canon, rule.path)) {
                    rule.path = canon;
                    try deny.append(a, rule);
                }
            } else |_| {}
        }
        p.deny = deny.items;
        if (s.mode == .roots) try p.addRoots(a, s.extra_roots);
        if ((s.mode == .full or p.roots.len > 0) and s.audit) {
            if (s.state_dir) |dir| p.audit = .{ .path = try std.fs.path.join(a, &.{ dir, "outside-access.log" }) };
        }
        return p;
    }

    pub fn deinit(p: *Policy, gpa: std.mem.Allocator) void {
        p.arena.deinit();
        gpa.destroy(p);
    }

    fn addRoots(p: *Policy, a: std.mem.Allocator, roots: []const ExtraRoot) !void {
        var list: std.ArrayList(Root) = .empty;
        for (roots) |r| {
            const configured0 = std.mem.trim(u8, r.path, " \t");
            var d: paths.Diag = .{};
            paths.checkPlainAbsolute(a, configured0, &d) catch {
                try p.problems.append(a, try std.fmt.allocPrint(a, "extra root \"{s}\" ignored: {s}", .{ configured0, d.msg }));
                continue;
            };
            const configured = try paths.clean(a, configured0);
            if (std.fs.path.dirname(configured) == null) {
                try p.problems.append(a, try std.fmt.allocPrint(a, "extra root {s} ignored: a whole drive or filesystem root is too broad; add the folders you need", .{configured}));
                continue;
            }
            if (paths.lstat(a, configured).kind != .dir) {
                try p.problems.append(a, try std.fmt.allocPrint(a, "extra root {s} ignored: not an existing directory", .{configured}));
                continue;
            }
            const canonical = paths.canonicalize(a, configured) catch |e| {
                try p.problems.append(a, try std.fmt.allocPrint(a, "extra root {s} ignored: {s}", .{ configured, @errorName(e) }));
                continue;
            };
            if (p.matchDeny(a, canonical, canonical)) |rule| if (!rule.system) {
                try p.problems.append(a, try std.fmt.allocPrint(a, "extra root {s} ignored: it is inside a protected location ({s})", .{ configured, rule.reason }));
                continue;
            };
            if (p.names(a, canonical)) |reason| {
                try p.problems.append(a, try std.fmt.allocPrint(a, "extra root {s} ignored: it is inside a protected location ({s})", .{ configured, reason }));
                continue;
            }
            try list.append(a, .{ .configured = configured, .canonical = canonical, .writable = r.writable });
        }
        // Most specific first.
        std.mem.sort(Root, list.items, {}, struct {
            fn lt(_: void, x: Root, y: Root) bool {
                return x.canonical.len > y.canonical.len;
            }
        }.lt);
        p.roots = list.items;
    }

    pub fn fullAccess(p: *const Policy, origin: Origin) bool {
        return p.mode == .full and (origin == .local or p.remote);
    }

    /// Extra roots visible to this origin (for the instructions text).
    pub fn rootsFor(p: *const Policy, origin: Origin) []const Root {
        if (p.mode != .roots or (origin != .local and !p.remote)) return &.{};
        return p.roots;
    }

    fn hasDeny(p: *const Policy) bool {
        return p.deny.len > 0 or p.names_on;
    }

    fn names(p: *const Policy, a: std.mem.Allocator, path: []const u8) ?[]const u8 {
        if (!p.names_on) return null;
        return if (p.names_full) deniedNameFull(a, path) else deniedName(a, path);
    }

    fn matchDeny(p: *const Policy, a: std.mem.Allocator, canonical: []const u8, lexical: []const u8) ?DenyRule {
        for (p.deny) |rule| {
            if (paths.isInsideFold(a, canonical, rule.path) or paths.isInsideFold(a, lexical, rule.path)) return rule;
        }
        return null;
    }

    /// "a protected location (<reason>)" or null.
    fn denied(p: *const Policy, a: std.mem.Allocator, canonical: []const u8, lexical: []const u8) !?[]const u8 {
        if (p.matchDeny(a, canonical, lexical)) |rule| return try std.fmt.allocPrint(a, "a protected location ({s})", .{rule.reason});
        if (p.names(a, canonical)) |r| return try std.fmt.allocPrint(a, "a protected location ({s})", .{r});
        if (p.names(a, lexical)) |r| return try std.fmt.allocPrint(a, "a protected location ({s})", .{r});
        return null;
    }

    fn rootFor(p: *const Policy, a: std.mem.Allocator, path: []const u8) ?Root {
        for (p.roots) |r| if (paths.isInsideRoot(a, path, r.canonical)) return r;
        return null;
    }

    /// May `path` be a workspace root in full mode? (Go CheckWorkspaceRoot)
    pub fn checkWorkspaceRoot(p: *const Policy, a: std.mem.Allocator, path: []const u8, origin: Origin, d: *paths.Diag) paths.Error!void {
        if (!p.fullAccess(origin)) return d.set(a, "path {s} is outside the allowed roots: access denied", .{path});
        paths.checkPlainAbsolute(a, path, d) catch return d.set(a, "{s}: access denied", .{d.msg});
        const canonical = paths.canonicalize(a, path) catch |e| return d.set(a, "{s}", .{@errorName(e)});
        if (try p.denied(a, canonical, try paths.clean(a, path))) |reason|
            return d.set(a, "path {s} is {s}: access denied", .{ path, reason });
    }

    /// Go resolveOutside: returns the canonical path, or sets `denial`.
    fn resolveOutside(p: *const Policy, a: std.mem.Allocator, ws_root: []const u8, input: []const u8, op: Op, origin: Origin, denial: *?[]const u8) ![]const u8 {
        if (origin != .local and !p.remote) {
            denial.* = "access outside the workspace is disabled for requests through the tunnel (outsideAccess.remote is false)";
            return "";
        }
        const clean_root = try paths.clean(a, ws_root);
        var d: paths.Diag = .{};
        const candidate = paths.lexicalCandidate(a, clean_root, input, &d) catch |e| switch (e) {
            error.Denied => {
                denial.* = d.msg;
                return "";
            },
            else => return e,
        };
        paths.checkPlainAbsolute(a, candidate, &d) catch |e| switch (e) {
            error.Denied => {
                denial.* = d.msg;
                return "";
            },
            else => return e,
        };
        const canonical = paths.canonicalize(a, candidate) catch |e| {
            denial.* = try std.fmt.allocPrint(a, "it cannot be resolved: {s}", .{@errorName(e)});
            return "";
        };
        if (op == .move) {
            if (paths.canonicalize(a, clean_root)) |real_ws| {
                if (paths.isInsideRoot(a, real_ws, canonical)) {
                    denial.* = "it contains the workspace root";
                    return canonical;
                }
            } else |_| {}
        }
        if (devspaceSecret(a, canonical) orelse devspaceSecret(a, candidate)) |reason| {
            denial.* = try std.fmt.allocPrint(a, "it is a protected location ({s})", .{reason});
            return canonical;
        }
        if (p.mode == .full) {
            if (try p.denied(a, canonical, candidate)) |reason| denial.* = try std.fmt.allocPrint(a, "it is {s}", .{reason});
            return canonical;
        }
        const root = p.rootFor(a, canonical) orelse {
            denial.* = "not inside a configured extra root";
            return canonical;
        };
        if (p.matchDeny(a, canonical, candidate)) |rule| {
            if (!(rule.system and paths.isInsideRoot(a, root.canonical, rule.path))) {
                denial.* = try std.fmt.allocPrint(a, "it is a protected location ({s})", .{rule.reason});
                return canonical;
            }
        }
        if (p.names(a, canonical) orelse p.names(a, candidate)) |reason| {
            denial.* = try std.fmt.allocPrint(a, "it is a protected location ({s})", .{reason});
            return canonical;
        }
        if (op.writes() and !root.writable) {
            denial.* = try std.fmt.allocPrint(a, "extra root {s} is read-only", .{root.configured});
            return canonical;
        }
        if (op == .move) {
            for (p.roots) |other| if (paths.isInsideRoot(a, other.canonical, canonical)) {
                denial.* = "an extra root cannot be moved or replaced";
                return canonical;
            };
        }
        return canonical;
    }
};

/// Per-request view of the policy (Go Guard).
pub const Guard = struct {
    policy: *const Policy,
    origin: Origin,
    tool: []const u8,

    pub const Resolved = struct { path: []const u8, outside: bool };

    fn full(g: Guard) bool {
        return g.policy.fullAccess(g.origin);
    }

    pub fn resolve(g: Guard, a: std.mem.Allocator, ws_root: []const u8, input: []const u8, op: Op, d: *paths.Diag) paths.Error!Resolved {
        const p = g.policy;
        if (paths.resolveInRoot(a, ws_root, input, d)) |path| {
            // DevSpace's own secrets: blocked in every mode, also inside the workspace.
            if (devspaceSecret(a, path) orelse devspaceSecret(a, paths.canonicalize(a, path) catch path)) |reason| {
                g.record(a, op, input, path, false, reason);
                return d.set(a, "path {s} is a protected location ({s}): access denied", .{ input, reason });
            }
            if (g.full() and p.hasDeny()) {
                const canonical = paths.canonicalize(a, path) catch |e| return d.set(a, "resolve path {s}: {s}", .{ input, @errorName(e) });
                if (try p.denied(a, canonical, path)) |reason| {
                    g.record(a, op, input, canonical, false, reason);
                    return d.set(a, "path {s} is {s}: access denied", .{ input, reason });
                }
            }
            return .{ .path = path, .outside = false };
        } else |err| {
            if (err != error.Denied or !d.outside_root) return err;
        }
        if (p.mode == .off or (p.mode == .roots and p.roots.len == 0)) return error.Denied;
        var denial: ?[]const u8 = null;
        const path = try p.resolveOutside(a, ws_root, input, op, g.origin, &denial);
        g.record(a, op, input, path, denial == null, denial orelse "");
        if (denial) |why| {
            d.outside_root = false;
            return d.set(a, "path {s} is outside the workspace and {s}: access denied", .{ input, why });
        }
        return .{ .path = path, .outside = true };
    }

    /// Whether walking tools must check `hidden` (the access mode's rules).
    /// DevSpace's own secret files are a separate check: `skipWhileWalking`.
    pub fn hidesWhileWalking(g: Guard, outside: bool) bool {
        if (g.full()) return g.policy.hasDeny();
        return outside;
    }

    /// Entries ls, glob and grep skip: DevSpace's own secret files by name
    /// (always, in every mode), then the access mode's rules when
    /// `mode_hides` (from `hidesWhileWalking`). The name check never makes
    /// anything visible or hidden beyond those names.
    pub fn skipWhileWalking(g: Guard, a: std.mem.Allocator, path: []const u8, mode_hides: bool) bool {
        if (devspaceSecretName(std.fs.path.basename(path)) != null) return true;
        return mode_hides and g.hidden(a, path);
    }

    /// Go Guard.Hidden: entries a walking tool must skip.
    pub fn hidden(g: Guard, a: std.mem.Allocator, path: []const u8) bool {
        const p = g.policy;
        if (g.full()) return (p.denied(a, path, path) catch return true) != null;
        const root = p.rootFor(a, path) orelse return true;
        if (p.matchDeny(a, path, path)) |rule| {
            if (!(rule.system and paths.isInsideRoot(a, root.canonical, rule.path))) return true;
        }
        return p.names(a, path) != null;
    }

    fn record(g: Guard, a: std.mem.Allocator, op: Op, input: []const u8, path: []const u8, allow: bool, reason: []const u8) void {
        log.detail("outside_workspace_access origin={s} tool={s} op={s} path={s} allow={} reason={s}", .{ @tagName(g.origin), g.tool, @tagName(op), path, allow, reason });
        if (g.policy.audit) |*au| @constCast(au).record(a, .{
            .origin = @tagName(g.origin),
            .tool = g.tool,
            .op = @tagName(op),
            .input = input,
            .path = path,
            .allow = allow,
            .reason = reason,
        });
    }
};

// ------------------------------------------------------------------ audit

const Audit = struct {
    path: []const u8,
    mutex: std.Thread.Mutex = .{},
    const max_bytes = 5 << 20;

    const Entry = struct {
        time: []const u8 = "",
        origin: []const u8,
        tool: []const u8,
        op: []const u8,
        input: []const u8,
        path: []const u8,
        allow: bool,
        reason: []const u8,
    };

    fn record(au: *Audit, a: std.mem.Allocator, e0: Entry) void {
        var e = e0;
        e.time = rfc3339Now(a) catch "";
        // Format outside the lock; the lock only covers the append.
        var aw: std.Io.Writer.Allocating = .init(a);
        var s: std.json.Stringify = .{ .writer = &aw.writer };
        s.beginObject() catch return;
        inline for (.{ "time", "origin", "tool", "op", "input" }) |f| {
            s.objectField(f) catch return;
            s.write(@field(e, f)) catch return;
        }
        if (e.path.len > 0) {
            s.objectField("path") catch return;
            s.write(e.path) catch return;
        }
        s.objectField("allow") catch return;
        s.write(e.allow) catch return;
        if (e.reason.len > 0) {
            s.objectField("reason") catch return;
            s.write(e.reason) catch return;
        }
        s.endObject() catch return;
        aw.writer.writeByte('\n') catch return;
        const line = aw.written();

        au.mutex.lock();
        defer au.mutex.unlock();
        if (std.fs.cwd().statFile(au.path)) |st| {
            if (st.size + line.len > max_bytes) {
                const old = std.fmt.allocPrint(a, "{s}.1", .{au.path}) catch return;
                std.fs.cwd().rename(au.path, old) catch {};
            }
        } else |_| {}
        const f = std.fs.cwd().createFile(au.path, .{ .truncate = false }) catch return;
        defer f.close();
        f.seekFromEnd(0) catch return;
        f.writeAll(line) catch {};
    }
};

pub fn rfc3339Now(a: std.mem.Allocator) ![]const u8 {
    const ns = std.time.nanoTimestamp();
    const secs: u64 = @intCast(@divFloor(ns, std.time.ns_per_s));
    const frac: u64 = @intCast(@mod(ns, std.time.ns_per_s));
    const es = std.time.epoch.EpochSeconds{ .secs = secs };
    const day = es.getEpochDay().calculateYearDay();
    const md = day.calculateMonthDay();
    const ds = es.getDaySeconds();
    return std.fmt.allocPrint(a, "{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}.{d:0>9}Z", .{
        day.year, md.month.numeric(), md.day_index + 1, ds.getHoursIntoDay(), ds.getMinutesIntoHour(), ds.getSecondsIntoMinute(), frac,
    });
}

// ------------------------------------------------------------- deny rules

const Locations = struct {
    home: []const u8,
    app_data: []const u8,
    local_app_data: []const u8,
    system_root: []const u8,
    program_dirs: []const []const u8,

    fn get(a: std.mem.Allocator) !Locations {
        const env = struct {
            fn v(al: std.mem.Allocator, name: []const u8) []const u8 {
                return std.process.getEnvVarOwned(al, name) catch "";
            }
        }.v;
        var progs: std.ArrayList([]const u8) = .empty;
        for ([_][]const u8{ "ProgramFiles", "ProgramFiles(x86)", "ProgramW6432", "ProgramData" }) |n| {
            const d = env(a, n);
            if (d.len > 0) try progs.append(a, d);
        }
        const sr = env(a, "SystemRoot");
        return .{
            .home = paths.homeDir(a) catch "",
            .app_data = env(a, "APPDATA"),
            .local_app_data = env(a, "LOCALAPPDATA"),
            .system_root = if (sr.len > 0) sr else if (paths.is_windows) "C:\\Windows" else "",
            .program_dirs = progs.items,
        };
    }
};

fn addRule(a: std.mem.Allocator, list: *std.ArrayList(DenyRule), base: []const u8, sub: []const []const u8, reason: []const u8, system: bool) !void {
    if (base.len == 0) return;
    var parts: std.ArrayList([]const u8) = .empty;
    try parts.append(a, base);
    try parts.appendSlice(a, sub);
    try list.append(a, .{ .path = try std.fs.path.join(a, parts.items), .reason = reason, .system = system });
}

fn fullModeDenyRules(a: std.mem.Allocator, loc: Locations, list: *std.ArrayList(DenyRule)) !void {
    const r = "credential store";
    try addRule(a, list, loc.app_data, &.{ "Microsoft", "Credentials" }, r, false);
    try addRule(a, list, loc.app_data, &.{ "Microsoft", "Protect" }, r, false);
    try addRule(a, list, loc.app_data, &.{ "Microsoft", "Vault" }, r, false);
    try addRule(a, list, loc.local_app_data, &.{ "Microsoft", "Credentials" }, r, false);
    try addRule(a, list, loc.local_app_data, &.{ "Microsoft", "Vault" }, r, false);
    if (!paths.is_windows) try posixCredentialRules(a, loc, list, r);
}

/// Linux and macOS key stores and DevSpace's own settings folder (both
/// modes; SSH, GnuPG and similar folders are blocked by name everywhere).
fn posixCredentialRules(a: std.mem.Allocator, loc: Locations, list: *std.ArrayList(DenyRule), r: []const u8) !void {
    try addRule(a, list, loc.home, &.{ "Library", "Keychains" }, r, false);
    try addRule(a, list, loc.home, &.{ ".local", "share", "keyrings" }, r, false);
    try addRule(a, list, loc.home, &.{ ".config", "devspace" }, "DevSpace settings and state", false);
    try addRule(a, list, loc.home, &.{ "Library", "Application Support", "DevSpace" }, "DevSpace settings and state", false);
    try addRule(a, list, loc.home, &.{ ".local", "state", "devspace" }, "DevSpace settings and state", false);
}

fn builtinDenyRules(a: std.mem.Allocator, loc: Locations, list: *std.ArrayList(DenyRule)) !void {
    const c = "credentials or browser profile";
    try addRule(a, list, loc.home, &.{ ".config", "gh" }, c, false);
    try addRule(a, list, loc.home, &.{ ".claude", ".credentials.json" }, c, false);
    try addRule(a, list, loc.home, &.{ ".codex", "auth.json" }, c, false);
    const roaming = [_][]const []const u8{
        &.{ "Microsoft", "Credentials" }, &.{ "Microsoft", "Protect" }, &.{ "Microsoft", "Crypto" },
        &.{ "Microsoft", "Vault" },       &.{ "Microsoft", "SystemCertificates" },
        &.{"Mozilla"},                    &.{"Opera Software"}, &.{"GitHub CLI"}, &.{"gh"},
    };
    for (roaming) |sub| try addRule(a, list, loc.app_data, sub, c, false);
    const local = [_][]const []const u8{
        &.{ "Microsoft", "Credentials" }, &.{ "Microsoft", "Vault" }, &.{ "Microsoft", "Edge", "User Data" },
        &.{ "Google", "Chrome", "User Data" }, &.{"BraveSoftware"}, &.{"Chromium"}, &.{"Vivaldi"}, &.{"Mozilla"},
    };
    for (local) |sub| try addRule(a, list, loc.local_app_data, sub, c, false);
    try addRule(a, list, loc.system_root, &.{}, "Windows system folder", true);
    for (loc.program_dirs) |d| try addRule(a, list, d, &.{}, "installed programs", true);
    if (paths.is_windows) return;
    try posixCredentialRules(a, loc, list, c);
    const home_subs = [_][]const []const u8{
        // Linux browsers and key stores
        &.{".mozilla"}, &.{".pki"}, &.{ ".config", "google-chrome" }, &.{ ".config", "chromium" },
        &.{ ".config", "BraveSoftware" }, &.{ ".config", "microsoft-edge" }, &.{ ".config", "vivaldi" },
        &.{ ".config", "opera" }, &.{ ".config", "GitHub CLI" },
        // macOS
        &.{ "Library", "Cookies" }, &.{ "Library", "Safari" },
        &.{ "Library", "Application Support", "Google", "Chrome" }, &.{ "Library", "Application Support", "Chromium" },
        &.{ "Library", "Application Support", "BraveSoftware" }, &.{ "Library", "Application Support", "Microsoft Edge" },
        &.{ "Library", "Application Support", "Firefox" }, &.{ "Library", "Application Support", "Vivaldi" },
        &.{ "Library", "Application Support", "com.operasoftware.Opera" },
    };
    for (home_subs) |sub| try addRule(a, list, loc.home, sub, c, false);
    const system = [_][]const u8{ "/etc", "/usr", "/bin", "/sbin", "/lib", "/lib64", "/boot", "/System", "/Library", "/private/etc" };
    for (system) |d| try list.append(a, .{ .path = d, .reason = "system folder", .system = true });
    try list.append(a, .{ .path = "/Applications", .reason = "installed programs", .system = true });
    try list.append(a, .{ .path = "/opt", .reason = "installed programs", .system = true });
}

const denied_dir_names = std.StaticStringMap([]const u8).initComptime(.{
    .{ ".ssh", "SSH keys" },                 .{ ".gnupg", "GnuPG keys" },               .{ ".aws", "AWS credentials" },
    .{ ".azure", "Azure credentials" },      .{ ".kube", "Kubernetes credentials" },    .{ ".docker", "Docker credentials" },
    .{ ".password-store", "password store" }, .{ ".devspace", "DevSpace settings" }, .{ ".devspace-state", "DevSpace state" },
    .{ ".webcoder", "DevSpace settings" }, .{ ".webcoder-state", "DevSpace state" },
});
const denied_file_names = std.StaticStringMap([]const u8).initComptime(.{
    .{ ".git-credentials", "git credentials" }, .{ ".netrc", "netrc credentials" }, .{ "_netrc", "netrc credentials" },
    .{ ".npmrc", "npm token" },                 .{ ".pypirc", "PyPI token" },       .{ ".pgpass", "PostgreSQL passwords" },
});
const key_prefixes = [_][]const u8{ "id_rsa", "id_dsa", "id_ecdsa", "id_ed25519" };

fn deniedName(a: std.mem.Allocator, path: []const u8) ?[]const u8 {
    var parts: std.ArrayList([]const u8) = .empty;
    var it = std.mem.tokenizeAny(u8, path, if (paths.is_windows) "\\/" else "/");
    while (it.next()) |part| parts.append(a, part) catch return null;
    for (parts.items, 0..) |part, i| {
        const name = paths.foldDeny(a, part) catch part;
        if (denied_dir_names.get(name)) |r| return r;
        if (denied_file_names.get(name)) |r| return r;
        for (key_prefixes) |pre| if (std.mem.startsWith(u8, name, pre)) return "SSH private key";
        if (std.mem.eql(u8, name, ".git") and i + 1 < parts.items.len and std.ascii.eqlIgnoreCase(parts.items[i + 1], "config"))
            return "git config (may contain credentials)";
    }
    return null;
}

/// DevSpace's own secrets, by name, in every mode and every folder: the
/// settings file and every copy of it (devspace.toml.bak-*, .tmp, ...), the
/// state folders (instance token, tunnel token) and cloudflare-tunnel.json.
pub fn devspaceSecret(a: std.mem.Allocator, path: []const u8) ?[]const u8 {
    _ = a;
    var it = std.mem.tokenizeAny(u8, path, if (paths.is_windows) "\\/" else "/");
    while (it.next()) |part| if (devspaceSecretName(part)) |why| return why;
    return null;
}

/// One path part: `devspace.toml*`, `.webcoder*`, `.devspace`,
/// `.devspace-state`, `cloudflare-tunnel.json` (case ignored).
pub fn devspaceSecretName(name: []const u8) ?[]const u8 {
    if (std.ascii.startsWithIgnoreCase(name, "devspace.toml")) return "DevSpace settings, contain the secret address";
    if (std.ascii.eqlIgnoreCase(name, "cloudflare-tunnel.json")) return "Cloudflare tunnel token";
    if (std.ascii.startsWithIgnoreCase(name, ".webcoder")) return "DevSpace state";
    if (std.ascii.eqlIgnoreCase(name, ".devspace") or std.ascii.eqlIgnoreCase(name, ".devspace-state")) return "DevSpace state";
    return null;
}

const browser_secret_files = [_][]const u8{ "login data", "login data for account", "cookies", "logins.json", "key4.db", "cookies.sqlite" };

fn deniedNameFull(a: std.mem.Allocator, path: []const u8) ?[]const u8 {
    var parts: std.ArrayList([]const u8) = .empty;
    var it = std.mem.tokenizeAny(u8, path, if (paths.is_windows) "\\/" else "/");
    while (it.next()) |part| parts.append(a, part) catch return null;
    for (parts.items, 0..) |part, i| {
        const name = paths.foldDeny(a, part) catch part;
        if (std.mem.eql(u8, name, ".git-credentials")) return "git credentials";
        for (browser_secret_files) |b| if (std.ascii.eqlIgnoreCase(name, b)) return "browser passwords or cookies";
        if (std.ascii.eqlIgnoreCase(name, "hosts.yml") and i > 0 and (std.ascii.eqlIgnoreCase(parts.items[i - 1], "gh") or std.ascii.eqlIgnoreCase(parts.items[i - 1], "GitHub CLI")))
            return "GitHub CLI token";
        for (key_prefixes) |pre| if (std.mem.startsWith(u8, name, pre) and !std.mem.endsWith(u8, name, ".pub")) return "SSH private key";
    }
    return null;
}

// ------------------------------------------------------------------ tests

const testing = std.testing;

/// Test paths in the platform's own form: `C:\\x\\a\\b` or `/x/a/b`.
fn tp(comptime parts: []const []const u8) []const u8 {
    comptime {
        var out: []const u8 = if (paths.is_windows) "C:" else "";
        for (parts) |p| out = out ++ std.fs.path.sep_str ++ p;
        return out;
    }
}

test "DevSpace secrets by name" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_][]const u8{
        comptime tp(&.{ "x", "devspace.toml" }),      comptime tp(&.{ "x", "DevSpace.toml.bak-20261216-131213" }), comptime tp(&.{ "x", "devspace.toml.tmp" }),
        comptime tp(&.{ "x", "devspace.toml~" }),     comptime tp(&.{ "x", ".devspace-state", "instance.json" }),   comptime tp(&.{ "x", "cloudflare-tunnel.json" }),
        comptime tp(&.{ "x", ".devspace", "config.json" }),
    }) |p|
        try testing.expect(devspaceSecret(a, p) != null);
    try testing.expect(devspaceSecret(a, comptime tp(&.{ "x", "devspace-notes.md" })) == null);
    try testing.expect(devspaceSecret(a, comptime tp(&.{ "x", "src", "main.zig" })) == null);
}

test "names" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualStrings("SSH private key", deniedNameFull(a, comptime tp(&.{ "u", ".ssh", "id_ed25519" })).?);
    try testing.expect(deniedNameFull(a, comptime tp(&.{ "u", ".ssh", "id_ed25519.pub" })) == null);
    // Case-insensitive where the file system is (Windows, macOS).
    const ssh_dir = if (builtin.os.tag == .linux) ".ssh" else ".SSH";
    try testing.expectEqualStrings("SSH keys", deniedName(a, comptime tp(&.{ "u", ssh_dir, "known_hosts" })).?);
    try testing.expectEqualStrings("git config (may contain credentials)", deniedName(a, comptime tp(&.{ "p", ".git", "config" })).?);
    try testing.expectEqualStrings("GitHub CLI token", deniedNameFull(a, comptime tp(&.{ "u", "AppData", "Roaming", "GitHub CLI", "hosts.yml" })).?);
    try testing.expectEqualStrings("GitHub CLI token", deniedNameFull(a, comptime tp(&.{ "u", ".config", "gh", "hosts.yml" })).?);
}

test "modes" {
    if (!paths.is_windows) return error.SkipZigTest;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.makePath("ws");
    try tmp.dir.makePath("extra/.ssh");
    try tmp.dir.writeFile(.{ .sub_path = "extra/a.txt", .data = "x" });
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const base = try a.dupe(u8, try tmp.dir.realpath(".", &buf));
    const ws = try std.fs.path.join(a, &.{ base, "ws" });
    const extra = try std.fs.path.join(a, &.{ base, "extra" });
    const outside_file = try std.fs.path.join(a, &.{ extra, "a.txt" });

    const off = try Policy.init(testing.allocator, .{ .mode = .off, .audit = false });
    defer off.deinit(testing.allocator);
    var d: paths.Diag = .{};
    try testing.expectError(error.Denied, (Guard{ .policy = off, .origin = .remote, .tool = "read" }).resolve(a, ws, outside_file, .read, &d));
    try testing.expect(std.mem.indexOf(u8, d.msg, "outside workspace root") != null);

    const roots = try Policy.init(testing.allocator, .{ .mode = .roots, .audit = false, .extra_roots = &.{.{ .path = extra, .writable = false }} });
    defer roots.deinit(testing.allocator);
    const g = Guard{ .policy = roots, .origin = .remote, .tool = "read" };
    const r = try g.resolve(a, ws, outside_file, .read, &d);
    try testing.expect(r.outside);
    d = .{};
    try testing.expectError(error.Denied, g.resolve(a, ws, outside_file, .write, &d));
    try testing.expect(std.mem.indexOf(u8, d.msg, "is read-only") != null);
    d = .{};
    const ssh = try std.fs.path.join(a, &.{ extra, ".ssh", "id_rsa" });
    try testing.expectError(error.Denied, g.resolve(a, ws, ssh, .read, &d));
    try testing.expect(std.mem.indexOf(u8, d.msg, "SSH keys") != null);

    const full = try Policy.init(testing.allocator, .{ .mode = .full, .audit = false });
    defer full.deinit(testing.allocator);
    const gf = Guard{ .policy = full, .origin = .local, .tool = "read" };
    _ = try gf.resolve(a, ws, outside_file, .read, &d);
    d = .{};
    try testing.expectError(error.Denied, gf.resolve(a, ws, ssh, .read, &d));
}
