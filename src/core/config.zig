//! devspace.toml: loading, validation (with line numbers), the commented
//! first-run file, one-time import of the Go version's config.json, and
//! comment-preserving edits for the GUI.
//!
//! Every option lives here; command-line flags only override for one run.

const std = @import("std");
const toml = @import("toml.zig");
const access = @import("access.zig");

pub const file_name = "devspace.toml";
pub const default_port: u16 = 7676;
pub const secret_len = 32;

pub const Activity = enum { short, off };
pub const TunnelProvider = enum { auto, ngrok, cloudflare, quick, pinggy, off };

/// Names used in `tunnel.order` (the user's own provider order).
pub const OrderName = enum {
    cloudflare,
    ngrok,
    @"cloudflare-quick",
    pinggy,
};
pub const default_order = [_]OrderName{ .cloudflare, .ngrok, .@"cloudflare-quick", .pinggy };

pub const Config = struct {
    arena: std.heap.ArenaAllocator,
    /// Full path of devspace.toml.
    path: []const u8,
    /// Folder relative paths are resolved against (the exe folder).
    base_dir: []const u8,

    host: []const u8 = "127.0.0.1",
    port: u16 = default_port,
    secret_path: []const u8 = "",
    shell: []const u8 = "auto",
    roots: []const []const u8 = &.{},
    state_dir: []const u8 = "",
    agent_dir: []const u8 = "",

    access_mode: access.Mode = .full,
    access_remote: bool = true,
    read_write: []const []const u8 = &.{},
    read_only: []const []const u8 = &.{},
    deny: []const []const u8 = &.{},
    audit: bool = true,

    tunnel: TunnelProvider = .auto,
    /// The user's order (`tunnel.order`): only these providers, exactly in
    /// this order; empty = no tunnel. Null = the automatic chain (`provider`).
    tunnel_order: ?[]const OrderName = null,
    ngrok_domain: []const u8 = "",
    /// ngrok.exe location; "" = tools folder or PATH.
    ngrok_path: []const u8 = "",
    lang: []const u8 = "auto",
    /// One line per tool call on the console: short or off.
    activity: Activity = .short,

    verbose: bool = false,
    /// [gui] start_server: the window starts the server and tunnel when it opens.
    gui_start_server: bool = true,
    /// [gui] start_with_windows / start_minimized / tray (shortcut and tray: M3 extras).
    gui_start_with_windows: bool = false,
    gui_startup_run: bool = true,
    gui_tray: bool = false,
    /// [gui] update_check: look for a new release when the window opens (once a day).
    gui_update_check: bool = true,

    pub fn deinit(c: *Config) void {
        c.arena.deinit();
    }

    /// Access settings for access.Policy (slices live in the config arena).
    /// True when some tunnel may start: a non-empty `tunnel.order` (it wins
    /// over `provider`, also over provider = off) or a provider other than off.
    pub fn tunnelCanStart(c: *const Config) bool {
        if (c.tunnel_order) |o| return o.len > 0;
        return c.tunnel != .off;
    }

    pub fn accessSettings(c: *Config) !access.Settings {
        const a = c.arena.allocator();
        var extra: std.ArrayList(access.ExtraRoot) = .empty;
        for (c.read_write) |p| try extra.append(a, .{ .path = p, .writable = true });
        for (c.read_only) |p| try extra.append(a, .{ .path = p, .writable = false });
        const own = try a.dupe([]const u8, &.{
            c.path,
            c.state_dir,
            try std.fs.path.join(a, &.{ c.base_dir, ".devspace" }),
            try std.fs.path.join(a, &.{ c.base_dir, ".webcoder" }),
            try std.fs.path.join(a, &.{ c.base_dir, ".webcoder-state" }),
        });
        return .{
            .mode = c.access_mode,
            .extra_roots = extra.items,
            .remote = c.access_remote,
            .deny = c.deny,
            .audit = c.audit,
            .own_paths = own,
            .state_dir = c.state_dir,
        };
    }
};

pub const Problem = struct {
    /// 1-based line, 0 if unknown.
    line: usize = 0,
    message: []const u8 = "",
    buf: [256]u8 = undefined,

    fn set(p: *Problem, line: usize, comptime fmt: []const u8, args: anytype) error{InvalidConfig} {
        p.line = line;
        p.message = std.fmt.bufPrint(&p.buf, fmt, args) catch "invalid value";
        return error.InvalidConfig;
    }

    /// "devspace.toml line 7: ..." for the console and the GUI.
    pub fn format(p: *const Problem, a: std.mem.Allocator) ![]const u8 {
        if (p.line == 0) return std.fmt.allocPrint(a, "{s}: {s}", .{ file_name, p.message });
        return std.fmt.allocPrint(a, "{s} line {d}: {s}", .{ file_name, p.line, p.message });
    }
};

fn lineOf(doc: *const toml.Document, table: []const u8, key: []const u8) usize {
    const e = doc.findEntry(table, key) orelse return 0;
    return std.mem.count(u8, doc.text[0..e.line_start], "\n") + 1;
}

fn resolvePath(a: std.mem.Allocator, base: []const u8, p: []const u8) ![]const u8 {
    if (p.len == 0) return p;
    if (std.fs.path.isAbsolute(p)) return a.dupe(u8, p);
    return std.fs.path.join(a, &.{ base, p });
}

fn strings(a: std.mem.Allocator, doc: *const toml.Document, table: []const u8, key: []const u8, base: ?[]const u8, prob: *Problem) ![]const []const u8 {
    const v = doc.get(table, key) orelse return &.{};
    if (v != .array) return prob.set(lineOf(doc, table, key), "{s} must be a list of strings, like [\"C:\\\\Projects\"]", .{key});
    var out: std.ArrayList([]const u8) = .empty;
    for (v.array) |item| {
        if (item != .string) return prob.set(lineOf(doc, table, key), "{s} must contain only strings", .{key});
        const s = std.mem.trim(u8, item.string, " \t");
        if (s.len == 0) continue;
        try out.append(a, if (base) |b| try resolvePath(a, b, s) else try a.dupe(u8, s));
    }
    return out.items;
}

fn str(doc: *const toml.Document, table: []const u8, key: []const u8, prob: *Problem) error{InvalidConfig}!?[]const u8 {
    const v = doc.get(table, key) orelse return null;
    if (v != .string) return prob.set(lineOf(doc, table, key), "{s} must be text in quotes", .{key});
    return v.string;
}

fn boolean(doc: *const toml.Document, table: []const u8, key: []const u8, prob: *Problem) error{InvalidConfig}!?bool {
    const v = doc.get(table, key) orelse return null;
    if (v != .boolean) return prob.set(lineOf(doc, table, key), "{s} must be true or false", .{key});
    return v.boolean;
}

/// Parses and validates config text. On error.InvalidConfig `prob` says why
/// and where.
pub fn parse(gpa: std.mem.Allocator, text: []const u8, path: []const u8, base_dir: []const u8, prob: *Problem) !Config {
    var c: Config = .{ .arena = .init(gpa), .path = "", .base_dir = "" };
    errdefer c.arena.deinit();
    const a = c.arena.allocator();
    c.path = try a.dupe(u8, path);
    c.base_dir = try a.dupe(u8, base_dir);

    var diag: toml.Diagnostic = .{};
    var doc = toml.Document.parseDiag(gpa, text, &diag) catch |e| switch (e) {
        error.InvalidToml => return prob.set(diag.line, "{s}", .{diag.message}),
        else => return e,
    };
    defer doc.deinit();

    if (try str(&doc, "server", "host", prob)) |h| c.host = try a.dupe(u8, std.mem.trim(u8, h, " "));
    if (doc.get("server", "port")) |v| {
        if (v != .integer or v.integer < 1 or v.integer > 65535)
            return prob.set(lineOf(&doc, "server", "port"), "port must be a number from 1 to 65535", .{});
        c.port = @intCast(v.integer);
    }
    if (try str(&doc, "server", "secret_path", prob)) |s| {
        const t = std.mem.trim(u8, s, " /");
        for (t) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_')
            return prob.set(lineOf(&doc, "server", "secret_path"), "secret_path may contain only letters, digits, - and _", .{});
        if (t.len > 0 and t.len < 16)
            return prob.set(lineOf(&doc, "server", "secret_path"), "secret_path is too short to be secret (at least 16 characters, or '' to turn it off)", .{});
        c.secret_path = try a.dupe(u8, t);
    }
    if (try str(&doc, "server", "shell", prob)) |s| {
        const ok = for ([_][]const u8{ "auto", "powershell", "pwsh", "cmd", "bash", "sh" }) |k| {
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, s, " "), k)) break true;
        } else false;
        if (!ok) return prob.set(lineOf(&doc, "server", "shell"), "shell must be auto, powershell, pwsh, cmd, bash or sh", .{});
        c.shell = try a.dupe(u8, std.mem.trim(u8, s, " "));
    }
    c.state_dir = try resolvePath(a, base_dir, (try str(&doc, "server", "state_dir", prob)) orelse ".devspace-state");
    if (c.state_dir.len == 0) c.state_dir = try std.fs.path.join(a, &.{ base_dir, ".devspace-state" });
    c.agent_dir = try resolvePath(a, base_dir, (try str(&doc, "server", "agent_dir", prob)) orelse ".codex");

    c.roots = try strings(a, &doc, "workspaces", "roots", base_dir, prob);

    if (try str(&doc, "access", "mode", prob)) |m| {
        c.access_mode = std.meta.stringToEnum(access.Mode, std.mem.trim(u8, m, " ")) orelse
            return prob.set(lineOf(&doc, "access", "mode"), "mode must be \"full\", \"roots\" or \"off\"", .{});
    }
    if (try boolean(&doc, "access", "remote", prob)) |b| c.access_remote = b;
    c.read_write = try strings(a, &doc, "access", "read_write", null, prob);
    c.read_only = try strings(a, &doc, "access", "read_only", null, prob);
    c.deny = try strings(a, &doc, "access", "deny", null, prob);
    if (try boolean(&doc, "access", "audit", prob)) |b| c.audit = b;

    if (try str(&doc, "tunnel", "provider", prob)) |p| {
        c.tunnel = std.meta.stringToEnum(TunnelProvider, std.mem.trim(u8, p, " ")) orelse
            return prob.set(lineOf(&doc, "tunnel", "provider"), "provider must be auto, ngrok, cloudflare, quick, pinggy or off", .{});
    }
    if (doc.get("tunnel", "order")) |v| {
        if (v != .array) return prob.set(lineOf(&doc, "tunnel", "order"), "order must be a list, like ['ngrok', 'cloudflare-quick', 'pinggy']", .{});
        var list: std.ArrayList(OrderName) = .empty;
        for (v.array) |item| {
            const name = if (item == .string) std.mem.trim(u8, item.string, " ") else "";
            const o = std.meta.stringToEnum(OrderName, name) orelse
                return prob.set(lineOf(&doc, "tunnel", "order"), "order may contain only 'cloudflare', 'ngrok', 'cloudflare-quick' and 'pinggy'", .{});
            if (std.mem.indexOfScalar(OrderName, list.items, o) == null) try list.append(a, o);
        }
        c.tunnel_order = list.items;
    }
    if (try str(&doc, "tunnel.ngrok", "domain", prob)) |d| {
        var dom = std.mem.trim(u8, d, " /");
        if (std.mem.startsWith(u8, dom, "https://")) dom = dom["https://".len..];
        if (dom.len > 0 and !isHostName(dom))
            return prob.set(lineOf(&doc, "tunnel.ngrok", "domain"), "domain must be a host name such as name.ngrok-free.app", .{});
        c.ngrok_domain = try a.dupe(u8, dom);
    }
    if (try str(&doc, "tunnel.ngrok", "path", prob)) |p| c.ngrok_path = try resolvePath(a, base_dir, std.mem.trim(u8, p, " "));
    if (try boolean(&doc, "logging", "verbose", prob)) |b| c.verbose = b;
    if (try boolean(&doc, "gui", "start_server", prob)) |b| c.gui_start_server = b;
    if (try boolean(&doc, "gui", "start_with_windows", prob)) |b| c.gui_start_with_windows = b;
    if (try boolean(&doc, "gui", "startup_run", prob)) |b| c.gui_startup_run = b;
    if (try boolean(&doc, "gui", "tray", prob)) |b| c.gui_tray = b;
    if (try boolean(&doc, "gui", "update_check", prob)) |b| c.gui_update_check = b;
    if (try str(&doc, "logging", "activity", prob)) |v| {
        c.activity = std.meta.stringToEnum(Activity, std.mem.trim(u8, v, " ")) orelse
            return prob.set(lineOf(&doc, "logging", "activity"), "activity must be short or off", .{});
    }
    if (try str(&doc, "server", "lang", prob)) |l| c.lang = try a.dupe(u8, std.mem.trim(u8, l, " "));
    return c;
}

/// Reads and parses the file.
pub fn load(gpa: std.mem.Allocator, path: []const u8, base_dir: []const u8, prob: *Problem) !Config {
    const text = std.fs.cwd().readFileAlloc(gpa, path, 1 << 20) catch |e| {
        prob.line = 0;
        prob.message = std.fmt.bufPrint(&prob.buf, "cannot read the file: {s}", .{@errorName(e)}) catch "cannot read the file";
        return error.InvalidConfig;
    };
    defer gpa.free(text);
    return parse(gpa, text, path, base_dir, prob);
}

// ------------------------------------------------------------- first run

pub fn newSecret() [secret_len]u8 {
    const alphabet = "abcdefghijklmnopqrstuvwxyz234567";
    var raw: [secret_len]u8 = undefined;
    std.crypto.random.bytes(&raw);
    var out: [secret_len]u8 = undefined;
    for (raw, 0..) |b, i| out[i] = alphabet[b & 31];
    return out;
}

pub const Initial = struct {
    host: []const u8 = "127.0.0.1",
    port: u16 = default_port,
    shell: []const u8 = "auto",
    roots: []const []const u8 = &.{},
    mode: []const u8 = "full",
    remote: bool = true,
    read_write: []const []const u8 = &.{},
    read_only: []const []const u8 = &.{},
    deny: []const []const u8 = &.{},
    tunnel: []const u8 = "auto",
    ngrok_domain: []const u8 = "",
    /// Where the values came from (a comment at the top), or "".
    imported_from: []const u8 = "",
};

/// TOML string: literal '...' when possible (Windows paths stay readable).
fn tomlString(out: *std.ArrayList(u8), a: std.mem.Allocator, s: []const u8) !void {
    if (std.mem.indexOfAny(u8, s, "'\n\r") == null) return out.print(a, "'{s}'", .{s});
    try out.append(a, '"');
    for (s) |ch| switch (ch) {
        '"' => try out.appendSlice(a, "\\\""),
        '\\' => try out.appendSlice(a, "\\\\"),
        '\n' => try out.appendSlice(a, "\\n"),
        '\r' => try out.appendSlice(a, "\\r"),
        else => try out.append(a, ch),
    };
    try out.append(a, '"');
}

fn tomlList(out: *std.ArrayList(u8), a: std.mem.Allocator, items: []const []const u8) !void {
    try out.append(a, '[');
    for (items, 0..) |s, i| {
        if (i > 0) try out.appendSlice(a, ", ");
        try tomlString(out, a, s);
    }
    try out.append(a, ']');
}

/// The commented file written on first run.
/// A DNS host name: dot-separated labels of letters, digits and '-' (not
/// at either end of a label), at most 253 characters.
pub fn isHostName(h: []const u8) bool {
    if (h.len == 0 or h.len > 253) return false;
    var labels = std.mem.splitScalar(u8, h, '.');
    while (labels.next()) |l| {
        if (l.len == 0 or l.len > 63 or l[0] == '-' or l[l.len - 1] == '-') return false;
        for (l) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-') return false;
    }
    return true;
}

test "config: ngrok domain must be a host name" {
    try std.testing.expect(isHostName("name.ngrok-free.app"));
    try std.testing.expect(isHostName("a-b.example.invalid"));
    for ([_][]const u8{ "x.app; touch /tmp/p", "x.app $(id)", "x.app`id`", "a b.app", "-x.app", "x..app", "x.app'", "x.app/path", "" }) |bad|
        try std.testing.expect(!isHostName(bad));
    var prob: Problem = .{};
    try std.testing.expectError(error.InvalidConfig, parse(std.testing.allocator, "[tunnel.ngrok]\ndomain = 'x.app; touch /tmp/p'\n", "devspace.toml", ".", &prob));
}

pub fn template(a: std.mem.Allocator, v: Initial, secret: []const u8) ![]const u8 {
    var o: std.ArrayList(u8) = .empty;
    try o.appendSlice(a,
        \\# DevSpace settings. You can edit them here or in the DevSpace window;
        \\# both stay in sync, and changes here are picked up while DevSpace runs.
        \\# Lines starting with # are comments.
        \\
    );
    if (v.imported_from.len > 0) try o.print(a, "# First values imported from {s}.\n", .{v.imported_from});
    try o.appendSlice(a, "\n[server]\n# Address and port of the local MCP server.\nhost = ");
    try tomlString(&o, a, v.host);
    try o.print(a, "\nport = {d}\n", .{v.port});
    try o.appendSlice(a,
        \\# Secret part of the address. Clients that come through the tunnel must
        \\# use https://<public address>/mcp/<secret_path>; everything else gets
        \\# "404". It keeps strangers out, not the AI. '' turns it off.
        \\secret_path = '
    );
    try o.appendSlice(a, secret);
    try o.appendSlice(a, "'\n# Shell for the bash tool: auto (Windows: PowerShell; Linux, macOS: bash),\n# powershell, pwsh, cmd, bash, sh.\nshell = ");
    try tomlString(&o, a, v.shell);
    try o.appendSlice(a, "\n# Language of messages: auto (the system language), en, pl, de, ...\nlang = 'auto'");
    try o.appendSlice(a,
        \\
        \\
        \\[workspaces]
        \\# Folders the AI may open as projects; the first one is the default.
        \\# Empty: the folder DevSpace was started from.
        \\roots =
    );
    try o.append(a, ' ');
    try tomlList(&o, a, v.roots);
    try o.appendSlice(a,
        \\
        \\
        \\[access]
        \\# What the AI may reach outside the open project:
        \\#   "full"  - any folder on this computer's drives, read-write (default)
        \\#   "roots" - only the folders in read_write and read_only
        \\#   "off"   - only the open project
        \\# Credential stores (SSH keys, browser passwords, ...) and DevSpace's
        \\# own settings are always blocked.
        \\mode =
    );
    try o.append(a, ' ');
    try tomlString(&o, a, v.mode);
    try o.print(a, "\n# Give the same access to clients that come through the tunnel.\nremote = {}\n", .{v.remote});
    try o.appendSlice(a, "# Folders for mode = \"roots\".\nread_write = ");
    try tomlList(&o, a, v.read_write);
    try o.appendSlice(a, "\nread_only = ");
    try tomlList(&o, a, v.read_only);
    try o.appendSlice(a, "\n# More folders to block.\ndeny = ");
    try tomlList(&o, a, v.deny);
    try o.appendSlice(a,
        \\
        \\# Record every access outside the project in .devspace-state\outside-access.log.
        \\audit = true
        \\
        \\[tunnel]
        \\# The public address ChatGPT connects to.
        \\#   auto: your permanent Cloudflare address if set up, then ngrok (when
        \\#         ngrok.exe and a domain are present), then a quick Cloudflare
        \\#         tunnel, then pinggy
        \\#   or one of: ngrok, cloudflare, quick, pinggy, off (local only)
        \\provider =
    );
    try o.append(a, ' ');
    try tomlString(&o, a, v.tunnel);
    try o.appendSlice(a,
        \\
        \\
        \\[tunnel.ngrok]
        \\# Your free static ngrok domain, e.g. "name.ngrok-free.app" (set it once;
        \\# the DevSpace window has a field for it). The authtoken stays in ngrok's
        \\# own settings ("ngrok config add-authtoken ...").
        \\domain =
    );
    try o.append(a, ' ');
    try tomlString(&o, a, v.ngrok_domain);
    try o.appendSlice(a,
        \\
        \\# Where ngrok.exe is; empty: the tools folder next to DevSpace, or PATH.
        \\path = ''
        \\
        \\[logging]
        \\# Show detailed lines (requests, tunnel output) in the console and window.
        \\verbose = false
        \\# One short line per tool call ChatGPT makes (tool, file or command,
        \\# result, time): short or off. Always kept in logs\devspace.log.
        \\activity = 'short'
        \\
    );
    return o.items;
}

/// Values from the Go version's .devspace\config.json (or .webcoder), if any.
pub fn importLegacy(a: std.mem.Allocator, base_dir: []const u8) ?Initial {
    for ([_][]const u8{ ".devspace", ".webcoder" }) |dir| {
        const p = std.fs.path.join(a, &.{ base_dir, dir, "config.json" }) catch return null;
        const data = std.fs.cwd().readFileAlloc(a, p, 1 << 20) catch continue;
        const v = std.json.parseFromSliceLeaky(std.json.Value, a, data, .{}) catch continue;
        if (v != .object) continue;
        var init: Initial = .{ .imported_from = std.fmt.allocPrint(a, "{s}\\config.json", .{dir}) catch "" };
        const o = v.object;
        if (o.get("host")) |h| if (h == .string and h.string.len > 0) {
            init.host = h.string;
        };
        if (o.get("port")) |x| if (x == .integer and x.integer > 0 and x.integer < 65536) {
            init.port = @intCast(x.integer);
        };
        if (o.get("shell")) |x| if (x == .string and x.string.len > 0) {
            init.shell = x.string;
        };
        init.roots = jsonStrings(a, o.get("allowedRoots"));
        if (o.get("tunnel")) |x| if (x == .string and x.string.len > 0) {
            init.tunnel = if (std.mem.eql(u8, x.string, "named")) "cloudflare" else x.string;
        };
        if (o.get("ngrok")) |n| if (n == .object) if (n.object.get("domain")) |d| if (d == .string) {
            init.ngrok_domain = d.string;
        };
        if (o.get("outsideAccess")) |oa| if (oa == .object) {
            if (oa.object.get("mode")) |m| if (m == .string and m.string.len > 0) {
                init.mode = m.string;
            };
            if (oa.object.get("remote")) |r| if (r == .bool) {
                init.remote = r.bool;
            };
            init.deny = jsonStrings(a, oa.object.get("deny"));
            if (oa.object.get("roots")) |rs| if (rs == .array) {
                var rw: std.ArrayList([]const u8) = .empty;
                var ro: std.ArrayList([]const u8) = .empty;
                for (rs.array.items) |r| if (r == .object) {
                    const path = r.object.get("path") orelse continue;
                    if (path != .string) continue;
                    const acc = r.object.get("access");
                    const read_only = acc != null and acc.? == .string and std.mem.eql(u8, acc.?.string, "read");
                    (if (read_only) &ro else &rw).append(a, path.string) catch {};
                };
                init.read_write = rw.items;
                init.read_only = ro.items;
            };
        };
        return init;
    }
    return null;
}

fn jsonStrings(a: std.mem.Allocator, v: ?std.json.Value) []const []const u8 {
    const arr = v orelse return &.{};
    if (arr != .array) return &.{};
    var out: std.ArrayList([]const u8) = .empty;
    for (arr.array.items) |x| if (x == .string) out.append(a, x.string) catch {};
    return out.items;
}

/// Creates devspace.toml if it does not exist. Returns true if created.
/// Where devspace.toml lives when no --config is given. Windows: next to
/// the exe. Linux and macOS: next to the program if a devspace.toml is
/// already there (a portable folder), else the per-user settings folder:
/// `$XDG_CONFIG_HOME/devspace` (default `~/.config/devspace`) on Linux,
/// `~/Library/Application Support/DevSpace` on macOS (made owner-only).
pub fn defaultPath(a: std.mem.Allocator, exe_dir: []const u8) ![]const u8 {
    const os = @import("os.zig");
    const portable = try std.fs.path.join(a, &.{ exe_dir, file_name });
    if (os.is_windows) return portable;
    if (std.fs.cwd().access(portable, .{})) |_| return portable else |_| {}
    const dir = userConfigDir(a) orelse return portable;
    os.makePrivateDir(dir) catch return portable;
    return std.fs.path.join(a, &.{ dir, file_name });
}

fn userConfigDir(a: std.mem.Allocator) ?[]const u8 {
    const home = std.process.getEnvVarOwned(a, "HOME") catch return null;
    if (home.len == 0 or !std.fs.path.isAbsolute(home)) return null;
    if (@import("builtin").os.tag.isDarwin())
        return std.fs.path.join(a, &.{ home, "Library", "Application Support", "DevSpace" }) catch null;
    if (std.process.getEnvVarOwned(a, "XDG_CONFIG_HOME")) |x| {
        if (x.len > 0 and std.fs.path.isAbsolute(x)) return std.fs.path.join(a, &.{ x, "devspace" }) catch null;
    } else |_| {}
    return std.fs.path.join(a, &.{ home, ".config", "devspace" }) catch null;
}

pub fn ensureExists(gpa: std.mem.Allocator, path: []const u8, base_dir: []const u8) !bool {
    if (std.fs.cwd().access(path, .{})) |_| return false else |_| {}
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const init = importLegacy(a, base_dir) orelse Initial{};
    const secret = newSecret();
    const text = try template(a, init, &secret);
    const tmp = try std.fmt.allocPrint(a, "{s}.tmp", .{path});
    try std.fs.cwd().writeFile(.{ .sub_path = tmp, .data = text, .flags = @import("os.zig").private_file });
    try std.fs.cwd().rename(tmp, path);
    return true;
}

/// "Restore default settings": copies the file to <name>.bak-<date-time>
/// next to it, then writes the default template. The secret path is kept
/// (so the AI app's address keeps working) unless `new_secret` is set or
/// the file cannot be read. Returns the backup path.
pub fn resetToDefaults(gpa: std.mem.Allocator, a: std.mem.Allocator, path: []const u8, base_dir: []const u8, new_secret: bool) ![]const u8 {
    const st = @import("os.zig").localTime();
    var bak = try std.fmt.allocPrint(a, "{s}.bak-{d:0>4}{d:0>2}{d:0>2}-{d:0>2}{d:0>2}{d:0>2}", .{ path, st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond });
    var n: u32 = 2;
    while (if (std.fs.cwd().access(bak, .{})) |_| true else |_| false) : (n += 1) {
        bak = try std.fmt.allocPrint(a, "{s}.bak-{d:0>4}{d:0>2}{d:0>2}-{d:0>2}{d:0>2}{d:0>2}-{d}", .{ path, st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond, n });
    }
    var keep: ?[]const u8 = null;
    if (!new_secret) {
        var prob: Problem = .{};
        if (load(gpa, path, base_dir, &prob)) |cfg0| {
            var cfg = cfg0;
            defer cfg.deinit();
            if (cfg.secret_path.len > 0) keep = try a.dupe(u8, cfg.secret_path);
        } else |_| {}
    }
    try std.fs.cwd().copyFile(path, std.fs.cwd(), bak, .{});
    const fresh = newSecret();
    const text = try template(a, .{}, keep orelse &fresh);
    const tmp = try std.fmt.allocPrint(a, "{s}.tmp", .{path});
    try std.fs.cwd().writeFile(.{ .sub_path = tmp, .data = text, .flags = @import("os.zig").private_file });
    try std.fs.cwd().rename(tmp, path);
    return bak;
}


// --------------------------------------------------------------- editing

/// Changes one value in the file, keeping comments and layout. Re-reads the
/// file first so manual edits are never lost; refuses if the file does not
/// parse (the user is in the middle of editing it).
pub fn setValue(gpa: std.mem.Allocator, path: []const u8, table: []const u8, key: []const u8, value: toml.Value, prob: *Problem) !void {
    // Respect a read-only file (a rename would replace it anyway).
    if (isReadOnly(gpa, path)) return prob.set(0, "the settings file is read-only; nothing was changed", .{});
    const text = try std.fs.cwd().readFileAlloc(gpa, path, 1 << 20);
    defer gpa.free(text);
    var diag: toml.Diagnostic = .{};
    var doc = toml.Document.parseDiag(gpa, text, &diag) catch |e| switch (e) {
        error.InvalidToml => return prob.set(diag.line, "{s} (fix the file first)", .{diag.message}),
        else => return e,
    };
    defer doc.deinit();
    try doc.set(table, key, value, null);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const tmp = try std.fmt.allocPrint(arena.allocator(), "{s}.tmp", .{path});
    // F1: write the new text next to the file, then swap it in; on any
    // failure (disk full, read-only) the old file stays as it was.
    errdefer std.fs.cwd().deleteFile(tmp) catch {};
    try std.fs.cwd().writeFile(.{ .sub_path = tmp, .data = doc.render(), .flags = @import("os.zig").private_file });
    try std.fs.cwd().rename(tmp, path);
}

/// One edit for `setValues`: a new value, or null to remove the key.
pub const Change = struct {
    table: []const u8,
    key: []const u8,
    value: ?toml.Value,
};

/// Applies several edits in one write (the settings view's Save), keeping
/// comments, layout and unknown keys. Re-reads the file first, and checks
/// the result parses as a valid config before replacing the file; on a
/// problem nothing is written and `prob` says why.
pub fn setValues(gpa: std.mem.Allocator, path: []const u8, base_dir: []const u8, changes: []const Change, prob: *Problem) !void {
    if (isReadOnly(gpa, path)) return prob.set(0, "the settings file is read-only; nothing was changed", .{});
    const text = std.fs.cwd().readFileAlloc(gpa, path, 1 << 20) catch |e| switch (e) {
        error.FileNotFound => try gpa.dupe(u8, ""),
        else => return e,
    };
    defer gpa.free(text);
    var diag: toml.Diagnostic = .{};
    var doc = toml.Document.parseDiag(gpa, text, &diag) catch |e| switch (e) {
        error.InvalidToml => return prob.set(diag.line, "{s} (fix the file first)", .{diag.message}),
        else => return e,
    };
    defer doc.deinit();
    for (changes) |c| {
        if (c.value) |v| try doc.set(c.table, c.key, v, null) else _ = try doc.remove(c.table, c.key);
    }
    var check = try parse(gpa, doc.render(), path, base_dir, prob);
    check.deinit();
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const tmp = try std.fmt.allocPrint(arena.allocator(), "{s}.tmp", .{path});
    errdefer std.fs.cwd().deleteFile(tmp) catch {};
    try std.fs.cwd().writeFile(.{ .sub_path = tmp, .data = doc.render(), .flags = @import("os.zig").private_file });
    try std.fs.cwd().rename(tmp, path);
}

test "setValues writes several keys at once and refuses invalid ones" {
    const gpa = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(.{ .sub_path = "devspace.toml", .data = "# keep me\n[server]\nport = 7676 # mine\nfuture_key = 1\n" });
    const path = try tmp.dir.realpathAlloc(gpa, "devspace.toml");
    defer gpa.free(path);
    const dir = std.fs.path.dirname(path).?;
    var prob: Problem = .{};
    try setValues(gpa, path, dir, &.{
        .{ .table = "server", .key = "port", .value = .{ .integer = 7700 } },
        .{ .table = "workspaces", .key = "roots", .value = .{ .array = &.{.{ .string = "C:\\A" }} } },
        .{ .table = "gui", .key = "theme", .value = .{ .string = "dark" } },
    }, &prob);
    const text = try tmp.dir.readFileAlloc(gpa, "devspace.toml", 4096);
    defer gpa.free(text);
    try std.testing.expect(std.mem.indexOf(u8, text, "# keep me") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "port = 7700 # mine") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "future_key = 1") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "theme = ") != null);
    try std.testing.expectError(error.InvalidConfig, setValues(gpa, path, dir, &.{.{ .table = "server", .key = "port", .value = .{ .integer = 0 } }}, &prob));
    const after = try tmp.dir.readFileAlloc(gpa, "devspace.toml", 4096);
    defer gpa.free(after);
    try std.testing.expectEqualStrings(text, after);
}

test "resetToDefaults keeps a backup and the secret path" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const dir = try tmp.dir.realpathAlloc(a, ".");
    const path = try std.fs.path.join(a, &.{ dir, file_name });
    const secret = "abcdefghijklmnopqrstuvwxyz234567";
    const before = try template(a, .{ .port = 1234, .tunnel = "ngrok" }, secret);
    try std.fs.cwd().writeFile(.{ .sub_path = path, .data = before });
    const bak = try resetToDefaults(std.testing.allocator, a, path, dir, false);
    try std.testing.expectEqualStrings(before, try std.fs.cwd().readFileAlloc(a, bak, 1 << 20));
    var prob: Problem = .{};
    var cfg = try load(std.testing.allocator, path, dir, &prob);
    defer cfg.deinit();
    try std.testing.expectEqual(default_port, cfg.port);
    try std.testing.expectEqualStrings(secret, cfg.secret_path);
    const bak2 = try resetToDefaults(std.testing.allocator, a, path, dir, true);
    try std.testing.expect(!std.mem.eql(u8, bak, bak2));
    var cfg2 = try load(std.testing.allocator, path, dir, &prob);
    defer cfg2.deinit();
    try std.testing.expect(!std.mem.eql(u8, secret, cfg2.secret_path));
}

test "template parses back to the defaults" {
    const gpa = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const secret = newSecret();
    const os = @import("os.zig");
    const root = if (os.is_windows) "C:\\Projects" else "/home/u/Projects";
    const base = if (os.is_windows) "C:\\x" else "/x";
    const text = try template(arena.allocator(), .{ .roots = &.{root}, .ngrok_domain = "x.ngrok-free.app" }, &secret);
    var prob: Problem = .{};
    var c = parse(gpa, text, base ++ std.fs.path.sep_str ++ "devspace.toml", base, &prob) catch |e| {
        std.debug.print("{s}\n", .{try prob.format(arena.allocator())});
        return e;
    };
    defer c.deinit();
    try std.testing.expectEqual(@as(u16, 7676), c.port);
    try std.testing.expectEqualStrings(&secret, c.secret_path);
    try std.testing.expectEqual(access.Mode.full, c.access_mode);
    try std.testing.expectEqualStrings(root, c.roots[0]);
    try std.testing.expectEqualStrings("x.ngrok-free.app", c.ngrok_domain);
    try std.testing.expectEqualStrings(base ++ std.fs.path.sep_str ++ ".devspace-state", c.state_dir);
    try std.testing.expectEqual(TunnelProvider.auto, c.tunnel);
}

test "problems carry line numbers" {
    const gpa = std.testing.allocator;
    var prob: Problem = .{};
    try std.testing.expectError(error.InvalidConfig, parse(gpa, "[server]\nhost = \"a\"\nport = 99999\n", "p", "C:\\x", &prob));
    try std.testing.expectEqual(@as(usize, 3), prob.line);
    try std.testing.expectError(error.InvalidConfig, parse(gpa, "[access]\n\nmode = \"everything\"\n", "p", "C:\\x", &prob));
    try std.testing.expectEqual(@as(usize, 3), prob.line);
    try std.testing.expectError(error.InvalidConfig, parse(gpa, "[server]\nport = \n", "p", "C:\\x", &prob));
    try std.testing.expectEqual(@as(usize, 2), prob.line);
}

test "setValue keeps comments" {
    const gpa = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(.{ .sub_path = "devspace.toml", .data = "# mine\n[tunnel.ngrok]\n# my domain\ndomain = ''\n" });
    const path = try tmp.dir.realpathAlloc(gpa, "devspace.toml");
    defer gpa.free(path);
    var prob: Problem = .{};
    try setValue(gpa, path, "tunnel.ngrok", "domain", .{ .string = "a.ngrok-free.app" }, &prob);
    const text = try tmp.dir.readFileAlloc(gpa, "devspace.toml", 4096);
    defer gpa.free(text);
    std.testing.expect(std.mem.indexOf(u8, text, "# my domain\ndomain = 'a.ngrok-free.app'") != null) catch |e| {
        std.debug.print("[{s}]\n", .{text});
        return e;
    };
    try std.testing.expect(std.mem.startsWith(u8, text, "# mine\n"));
}

test "F1: a failed save keeps the old file" {
    const gpa = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(.{ .sub_path = "devspace.toml", .data = "[server]\nport = 1\n" });
    const path = try tmp.dir.realpathAlloc(gpa, "devspace.toml");
    defer gpa.free(path);
    try setReadOnly(gpa, path, true);
    defer setReadOnly(gpa, path, false) catch {};
    var prob: Problem = .{};
    try std.testing.expect(std.meta.isError(setValue(gpa, path, "server", "port", .{ .integer = 2 }, &prob)));
    const text = try tmp.dir.readFileAlloc(gpa, "devspace.toml", 4096);
    defer gpa.free(text);
    try std.testing.expectEqualStrings("[server]\nport = 1\n", text);
    try std.testing.expectError(error.FileNotFound, tmp.dir.access("devspace.toml.tmp", .{}));
}

fn isReadOnly(gpa: std.mem.Allocator, path: []const u8) bool {
    if (@import("builtin").os.tag == .windows) {
        const w = std.unicode.wtf8ToWtf16LeAllocZ(gpa, path) catch return false;
        defer gpa.free(w);
        const attrs = GetFileAttributesW(w.ptr);
        return attrs != 0xFFFFFFFF and attrs & 1 != 0;
    }
    const st = std.fs.cwd().statFile(path) catch return false;
    return st.mode & 0o222 == 0;
}

fn setReadOnly(gpa: std.mem.Allocator, path: []const u8, on: bool) !void {
    if (@import("builtin").os.tag == .windows) {
        const w = try std.unicode.utf8ToUtf16LeAllocZ(gpa, path);
        defer gpa.free(w);
        _ = SetFileAttributesW(w.ptr, if (on) 1 else 0x80);
        return;
    }
    const f = try std.fs.cwd().openFile(path, .{});
    defer f.close();
    try f.chmod(if (on) 0o444 else 0o644);
}

extern "kernel32" fn GetFileAttributesW([*:0]const u16) callconv(.winapi) u32;
extern "kernel32" fn SetFileAttributesW([*:0]const u16, u32) callconv(.winapi) i32;

test "tunnel.order: names, duplicates, empty, bad name" {
    const gpa = std.testing.allocator;
    var prob: Problem = .{};
    var c = try parse(gpa, "[tunnel]\norder = ['ngrok', 'pinggy', 'ngrok']\n", "C:\\x\\devspace.toml", "C:\\x", &prob);
    defer c.deinit();
    try std.testing.expectEqualSlices(OrderName, &.{ .ngrok, .pinggy }, c.tunnel_order.?);
    var e = try parse(gpa, "[tunnel]\norder = []\n", "C:\\x\\devspace.toml", "C:\\x", &prob);
    defer e.deinit();
    try std.testing.expectEqual(@as(usize, 0), e.tunnel_order.?.len);
    var d = try parse(gpa, "[tunnel]\nprovider = 'auto'\n", "C:\\x\\devspace.toml", "C:\\x", &prob);
    defer d.deinit();
    try std.testing.expect(d.tunnel_order == null);
    try std.testing.expect(d.tunnelCanStart());
    try std.testing.expect(!e.tunnelCanStart());
    var off = try parse(gpa, "[tunnel]\nprovider = 'off'\n", "C:\\x\\devspace.toml", "C:\\x", &prob);
    defer off.deinit();
    try std.testing.expect(!off.tunnelCanStart());
    var off_order = try parse(gpa, "[tunnel]\nprovider = 'off'\norder = ['pinggy']\n", "C:\\x\\devspace.toml", "C:\\x", &prob);
    defer off_order.deinit();
    try std.testing.expect(off_order.tunnelCanStart());
    try std.testing.expectError(error.InvalidConfig, parse(gpa, "[tunnel]\norder = ['ftp']\n", "C:\\x\\devspace.toml", "C:\\x", &prob));
}
