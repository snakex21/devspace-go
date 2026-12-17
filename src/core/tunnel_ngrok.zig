//! ngrok helpers for the tunnel chain (tunnel.zig): DevSpace runs the
//! user's own ngrok and authtoken (it never reads them). The public URL
//! comes from ngrok's local API (`/api/tunnels`, loopback only), not from
//! its console; ERR_NGROK codes are explained in plain words.

const std = @import("std");
const i18n = @import("i18n.zig");
const netutil = @import("netutil.zig");

/// `msg="starting web service" ... addr=127.0.0.1:4040` -> the address.
pub fn webAddr(a: std.mem.Allocator, line: []const u8) ?[]const u8 {
    if (std.mem.indexOf(u8, line, "msg=\"starting web service\"") == null) return null;
    const i = std.mem.indexOf(u8, line, " addr=") orelse return null;
    const rest = line[i + 6 ..];
    const end = std.mem.indexOfAny(u8, rest, " \t") orelse rest.len;
    return a.dupe(u8, rest[0..end]) catch null;
}

fn containsAny(lines: []const []const u8, needles: []const []const u8, ignore_case: bool) bool {
    for (lines) |l| for (needles) |n| {
        if (ignore_case) {
            if (std.ascii.indexOfIgnoreCase(l, n) != null) return true;
        } else if (std.mem.indexOf(u8, l, n) != null) return true;
    };
    return false;
}

const limit_codes = [_][]const u8{ "ERR_NGROK_108", "ERR_NGROK_334" };
const auth_codes = [_][]const u8{ "ERR_NGROK_4018", "ERR_NGROK_105", "ERR_NGROK_107" };
const domain_codes = [_][]const u8{ "ERR_NGROK_313", "ERR_NGROK_314", "ERR_NGROK_315", "ERR_NGROK_319", "ERR_NGROK_320", "ERR_NGROK_15002", "ERR_NGROK_15013" };
const limit_words = [_][]const u8{ "simultaneous ngrok agent sessions", "already online" };
const auth_words = [_][]const u8{ "authtoken", "authentication failed" };
const domain_words = [_][]const u8{"domain"};

/// Lines ngrok marks as errors (keywords are only trusted there: ordinary
/// info lines mention "authtoken" or "domain" too).
fn errorLines(a: std.mem.Allocator, lines: []const []const u8) []const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (lines) |l| {
        if (std.mem.indexOf(u8, l, "lvl=eror") != null or std.mem.indexOf(u8, l, "lvl=crit") != null or
            std.mem.indexOf(u8, l, "ERROR") != null or std.mem.indexOf(u8, l, "ERR_NGROK") != null)
            out.append(a, l) catch {};
    }
    return out.items;
}
const offline_markers = [_][]const u8{ "no such host", "could not resolve hostname", "network is unreachable", "no route to host", "i/o timeout", "connection timed out", "operation timed out", "connection refused", "connectex", "actively refused" };

pub const Kind = enum { offline, limit, auth, domain, other };

/// Go's tunnelFailureKey for ngrok. Exact ERR_NGROK codes win over words;
/// words count only on error lines.
pub fn kindOf(a: std.mem.Allocator, lines: []const []const u8) Kind {
    if (containsAny(lines, &limit_codes, false)) return .limit;
    if (containsAny(lines, &auth_codes, false)) return .auth;
    if (containsAny(lines, &domain_codes, false)) return .domain;
    const errs = errorLines(a, lines);
    if (containsAny(errs, &offline_markers, true)) return .offline;
    if (containsAny(errs, &limit_words, false)) return .limit;
    if (containsAny(errs, &auth_words, true)) return .auth;
    if (containsAny(errs, &domain_words, true)) return .domain;
    return .other;
}

pub fn classify(a: std.mem.Allocator, lines: []const []const u8, exit_code: ?u32) []const u8 {
    switch (kindOf(a, lines)) {
        .offline => return i18n.get("tunnel.reason.offline"),
        .limit => return i18n.get("tunnel.reason.ngrok_limit"),
        .auth => return i18n.get("tunnel.reason.ngrok_auth"),
        .domain => return i18n.get("tunnel.reason.ngrok_domain"),
        .other => {},
    }
    var code_buf: [32]u8 = undefined;
    const code = std.fmt.bufPrint(&code_buf, "ngrok (exit code {d})", .{exit_code orelse 0}) catch "ngrok";
    return i18n.t(a, "tunnel.reason.crashed", &.{ code, "devspace.log" });
}

fn isLoopbackAddr(addr: []const u8) bool {
    const colon = std.mem.lastIndexOfScalar(u8, addr, ':') orelse return false;
    const host = std.mem.trim(u8, addr[0..colon], "[]");
    if (std.mem.eql(u8, host, "localhost")) return true;
    const ip = std.net.Address.parseIp(host, 0) catch return false;
    return switch (ip.any.family) {
        std.posix.AF.INET => @as(*const [4]u8, @ptrCast(&ip.in.sa.addr))[0] == 127,
        std.posix.AF.INET6 => std.mem.eql(u8, &ip.in6.sa.addr, &([_]u8{0} ** 15 ++ [_]u8{1})),
        else => false,
    };
}

/// GET http://<api>/api/tunnels and pick the https tunnel for our port.
pub fn publicUrl(a: std.mem.Allocator, api: []const u8, origin: []const u8) ?[]const u8 {
    if (!isLoopbackAddr(api)) return null;
    const colon = std.mem.lastIndexOfScalar(u8, api, ':') orelse return null;
    const port = std.fmt.parseInt(u16, api[colon + 1 ..], 10) catch return null;
    const host = std.mem.trim(u8, api[0..colon], "[]");
    const addr = std.net.Address.parseIp(if (std.mem.eql(u8, host, "localhost")) "127.0.0.1" else host, port) catch return null;
    const body = netutil.get(a, addr, "/api/tunnels", 1 << 20) orelse return null;
    const v = std.json.parseFromSliceLeaky(std.json.Value, a, body, .{}) catch return null;
    if (v != .object) return null;
    const tunnels = v.object.get("tunnels") orelse return null;
    if (tunnels != .array) return null;
    const want_port = origin[(std.mem.lastIndexOfScalar(u8, origin, ':') orelse return null) + 1 ..];
    for (tunnels.array.items) |tu| {
        if (tu != .object) continue;
        const pu = tu.object.get("public_url") orelse continue;
        if (pu != .string or !std.mem.startsWith(u8, pu.string, "https://")) continue;
        if (tu.object.get("config")) |cfg| if (cfg == .object) if (cfg.object.get("addr")) |ad| if (ad == .string) {
            const addr_s = std.mem.trimRight(u8, ad.string, "/");
            if (!std.mem.endsWith(u8, addr_s, want_port) or addr_s.len <= want_port.len or addr_s[addr_s.len - want_port.len - 1] != ':') continue;
        };
        const host_part = pu.string["https://".len..];
        const end = std.mem.indexOfAny(u8, host_part, "/?#") orelse host_part.len;
        return std.fmt.allocPrint(a, "https://{s}", .{host_part[0..end]}) catch null;
    }
    return null;
}

/// ngrok's own reconnect, from its logfmt lines: the agent keeps running
/// and rebuilds its session to the ngrok edge (same address) after a
/// network change. `down` while it does, `up` when the session is back.
pub const Session = enum { down, up };

const session_down = [_][]const u8{ "msg=\"session closed", "msg=\"heartbeat timeout", "msg=\"failed to reconnect session", "msg=\"reconnecting" };
const session_up = [_][]const u8{ "msg=\"client session established", "msg=\"tunnel session started" };

pub fn sessionEvent(line: []const u8) ?Session {
    for (session_up) |m| if (std.mem.indexOf(u8, line, m) != null) return .up;
    for (session_down) |m| if (std.mem.indexOf(u8, line, m) != null) return .down;
    return null;
}

pub const Found = struct { path: []const u8, in_path: bool };

/// The program file name on this system: "ngrok" -> "ngrok.exe" on Windows.
pub fn exeName(comptime base: []const u8) []const u8 {
    return if (@import("builtin").os.tag == .windows) base ++ ".exe" else base;
}

/// The tunnel's lookup, also used by the Settings status line, in this
/// order: `<exe dir>/tools`, `<exe dir>`, `<settings dir>/tools`, then the
/// PATH folders. Parent folders are never searched: a program dropped one
/// level up (a Downloads folder, a shared drive) must not be picked up.
pub fn locateProgram(a: std.mem.Allocator, exe_dir: []const u8, base_dir: []const u8, name: []const u8) ?Found {
    const local = [_][2][]const u8{ .{ exe_dir, "tools" }, .{ exe_dir, "" }, .{ base_dir, "tools" } };
    for (local) |l| {
        if (l[0].len == 0) continue;
        const p = (if (l[1].len > 0) std.fs.path.join(a, &.{ l[0], l[1], name }) else std.fs.path.join(a, &.{ l[0], name })) catch return null;
        if (isProgramFile(p)) return .{ .path = p, .in_path = false };
    }
    return .{ .path = searchPath(a, name) orelse return null, .in_path = true };
}

/// PATH only (no current folder, no system folders first: unlike
/// SearchPathW, a program in the folder DevSpace was started from is not
/// picked up).
fn searchPath(a: std.mem.Allocator, name: []const u8) ?[]const u8 {
    const windows = @import("builtin").os.tag == .windows;
    const path_env = std.process.getEnvVarOwned(a, "PATH") catch return null;
    var it = std.mem.tokenizeScalar(u8, path_env, if (windows) ';' else ':');
    while (it.next()) |d0| {
        const d = std.mem.trim(u8, d0, if (windows) " \"" else "");
        if (d.len == 0 or !std.fs.path.isAbsolute(d)) continue; // a relative entry means the current folder
        const p = std.fs.path.join(a, &.{ d, name }) catch return null;
        if (isProgramFile(p)) return p;
    }
    return null;
}

/// An existing regular file (POSIX: also executable).
fn isProgramFile(p: []const u8) bool {
    const st = std.fs.cwd().statFile(p) catch return false;
    if (st.kind != .file) return false;
    if (@import("builtin").os.tag == .windows) return true;
    return st.mode & 0o111 != 0;
}

test "web address, classification, loopback" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("127.0.0.1:4041", webAddr(a, "t=2026 lvl=info msg=\"starting web service\" obj=web addr=127.0.0.1:4041 allow_hosts=[]").?);
    try std.testing.expect(webAddr(a, "t=2026 lvl=info msg=\"started tunnel\"") == null);
    i18n.init("en");
    try std.testing.expect(std.mem.indexOf(u8, classify(a, &.{"t=1 lvl=eror msg=\"session closed\" err=\"authentication failed: ERR_NGROK_108\""}, 1), "another ngrok agent") != null);
    try std.testing.expect(std.mem.indexOf(u8, classify(a, &.{"ERR_NGROK_4018 authtoken missing"}, 1), "add-authtoken") != null);
    try std.testing.expect(std.mem.indexOf(u8, classify(a, &.{ "lvl=info msg=\"using config\" authtoken=x", "lvl=eror err=\"failed to bind the domain. ERR_NGROK_320\"" }, 1), "domain") != null);
    try std.testing.expect(isLoopbackAddr("127.0.0.1:4040"));
    try std.testing.expect(isLoopbackAddr("[::1]:4040"));
    try std.testing.expect(!isLoopbackAddr("10.0.0.5:4040"));
}

/// "ngrok version 3.22.1", "cloudflared version 2025.8.0 (built ...)".
pub fn parseVersion(out: []const u8) ?[]const u8 {
    const at = std.ascii.indexOfIgnoreCase(out, "version ") orelse return null;
    const rest = std.mem.trimLeft(u8, out[at + 8 ..], " ");
    const end = std.mem.indexOfAny(u8, rest, " \t\r\n,()") orelse rest.len;
    const v = rest[0..end];
    if (v.len == 0 or !std.ascii.isDigit(v[0])) return null;
    return v;
}

test "ngrok session lines: its own reconnect" {
    try std.testing.expectEqual(Session.down, sessionEvent("t=2026 lvl=eror msg=\"heartbeat timeout, terminating session\" obj=tunnels.session").?);
    try std.testing.expectEqual(Session.down, sessionEvent("t=2026 lvl=eror msg=\"session closed, starting reconnect loop\" obj=tunnels.session err=\"EOF\"").?);
    try std.testing.expectEqual(Session.down, sessionEvent("t=2026 lvl=eror msg=\"failed to reconnect session\" obj=tunnels.session err=\"dial tcp: i/o timeout\"").?);
    try std.testing.expectEqual(Session.up, sessionEvent("t=2026 lvl=info msg=\"client session established\" obj=tunnels.session").?);
    try std.testing.expectEqual(Session.up, sessionEvent("t=2026 lvl=info msg=\"tunnel session started\" obj=tunnels.session").?);
    // Traffic and other lines say nothing about the session.
    try std.testing.expect(sessionEvent("t=2026 lvl=info msg=\"join connections\" obj=join l=127.0.0.1:7677 r=203.0.113.7:5000") == null);
    try std.testing.expect(sessionEvent("t=2026 lvl=info msg=\"update available\" obj=updater") == null);
}

test "tool versions" {
    try std.testing.expectEqualStrings("3.22.1", parseVersion("ngrok version 3.22.1\n").?);
    try std.testing.expectEqualStrings("2025.8.0", parseVersion("cloudflared version 2025.8.0 (built 2025-08-01)").?);
    try std.testing.expect(parseVersion("usage: x") == null);
}
