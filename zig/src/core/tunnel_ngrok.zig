//! Simple ngrok tunnel (M1): `ngrok http <addr> --log stdout --log-format
//! logfmt [--url https://<domain>]` with the user's own ngrok and authtoken
//! (DevSpace never reads them). The public URL comes from ngrok's local API
//! (`/api/tunnels`, loopback only), not from its console. If ngrok stops, it
//! is started again with backoff; account problems (another agent running,
//! authtoken, domain) are explained once and retried slowly.
//! The full provider chain and health probing arrive in M2.

const std = @import("std");
const proc = @import("proc_windows.zig");
const log = @import("log.zig");
const i18n = @import("i18n.zig");
const netutil = @import("netutil.zig");

pub const connect_timeout_ms = 30_000;
const ring_bytes = 256 * 1024;

pub const State = enum { starting, online, failed, stopped };

pub const Event = struct {
    state: State,
    /// https://host (no path) when online.
    url: []const u8 = "",
    /// Short reason when failed.
    reason: []const u8 = "",
};

pub const Options = struct {
    /// ngrok.exe path; null: search tools folders and PATH.
    exe: ?[]const u8 = null,
    domain: []const u8 = "",
    /// Local address ngrok forwards to, e.g. 127.0.0.1:7676.
    origin: []const u8,
    /// Where to look for tools\ngrok.exe (the DevSpace exe folder).
    base_dir: []const u8,
    on_event: ?*const fn (ctx: ?*anyopaque, ev: Event) void = null,
    ctx: ?*anyopaque = null,
};

pub const Tunnel = struct {
    gpa: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,
    opts: Options,
    exe: []const u8,
    stopping: std.atomic.Value(bool) = .init(false),
    thread: ?std.Thread = null,
    mutex: std.Thread.Mutex = .{},
    job: ?*proc.Job = null,
    url_buf: [256]u8 = undefined,
    url_len: usize = 0,

    /// Null when ngrok.exe cannot be found.
    pub fn start(gpa: std.mem.Allocator, opts: Options) !?*Tunnel {
        const t = try gpa.create(Tunnel);
        t.* = .{ .gpa = gpa, .arena = .init(gpa), .opts = undefined, .exe = "" };
        const a = t.arena.allocator();
        t.opts = opts;
        t.opts.domain = try a.dupe(u8, opts.domain);
        t.opts.origin = try a.dupe(u8, opts.origin);
        t.opts.base_dir = try a.dupe(u8, opts.base_dir);
        t.exe = (if (opts.exe) |e| (if (e.len > 0) try a.dupe(u8, e) else null) else null) orelse
            (findTool(a, opts.base_dir, "ngrok.exe") orelse {
                t.arena.deinit();
                gpa.destroy(t);
                return null;
            });
        if (std.fs.cwd().access(t.exe, .{})) |_| {} else |_| {
            t.arena.deinit();
            gpa.destroy(t);
            return null;
        }
        t.thread = try std.Thread.spawn(.{ .stack_size = 256 * 1024 }, supervise, .{t});
        return t;
    }

    pub fn stop(t: *Tunnel) void {
        t.stopping.store(true, .release);
        t.mutex.lock();
        if (t.job) |j| j.cancel();
        t.mutex.unlock();
        if (t.thread) |th| th.join(); // bounded: every wait in supervise is <= 500 ms or cancellable
        t.arena.deinit();
        t.gpa.destroy(t);
    }

    pub fn url(t: *Tunnel) []const u8 {
        return t.url_buf[0..t.url_len];
    }

    fn emit(t: *Tunnel, ev: Event) void {
        if (t.opts.on_event) |f| f(t.opts.ctx, ev);
    }

    fn sleepUnlessStopping(t: *Tunnel, ms: u64) void {
        var left = ms;
        while (left > 0 and !t.stopping.load(.acquire)) {
            const step: u64 = @min(left, 200);
            std.Thread.sleep(step * std.time.ns_per_ms);
            left -= step;
        }
    }

    fn supervise(t: *Tunnel) void {
        var backoff_ms: u64 = 5_000;
        log.detail("ngrok: {s}", .{t.exe});
        while (!t.stopping.load(.acquire)) {
            var arena = std.heap.ArenaAllocator.init(t.gpa);
            defer arena.deinit();
            const outcome = t.runOnce(arena.allocator()) catch |e| Outcome{ .reason = @errorName(e), .slow = false };
            if (t.stopping.load(.acquire)) break;
            t.url_len = 0;
            t.emit(.{ .state = .failed, .reason = outcome.reason });
            const wait = if (outcome.slow) 60_000 else backoff_ms;
            var buf: [16]u8 = undefined;
            const secs = std.fmt.bufPrint(&buf, "{d}s", .{wait / 1000}) catch "";
            log.status("{s}", .{i18n.t(arena.allocator(), "tunnel.stopped_restarting", &.{ outcome.reason, secs })});
            t.sleepUnlessStopping(wait);
            backoff_ms = if (outcome.was_online) 5_000 else @min(backoff_ms * 2, 60_000);
        }
        t.emit(.{ .state = .stopped });
    }

    const Outcome = struct { reason: []const u8, slow: bool, was_online: bool = false };

    fn runOnce(t: *Tunnel, a: std.mem.Allocator) !Outcome {
        var cmd: std.ArrayList(u8) = .empty;
        try proc.appendQuotedArg(a, &cmd, t.exe);
        try cmd.appendSlice(a, " http ");
        try cmd.appendSlice(a, t.opts.origin);
        try cmd.appendSlice(a, " --log stdout --log-format logfmt");
        if (t.opts.domain.len > 0) try cmd.print(a, " --url https://{s}", .{t.opts.domain});
        t.emit(.{ .state = .starting });
        log.status("{s}", .{i18n.t(a, "tunnel.starting", &.{"ngrok"})});

        const job = try proc.Job.start(t.gpa, .{ .command_line = cmd.items, .output = .{ .ring = ring_bytes } });
        t.mutex.lock();
        t.job = job;
        t.mutex.unlock();
        defer {
            t.mutex.lock();
            t.job = null;
            t.mutex.unlock();
            const r = job.finish(.cancelled) catch null;
            if (r) |res| t.gpa.free(res.output);
        }

        var offset: u64 = 0;
        var pending: std.ArrayList(u8) = .empty;
        var tail: std.ArrayList([]const u8) = .empty; // last lines, for the reason
        var api_addr: ?[]const u8 = null;
        var online = false;
        var timer = try std.time.Timer.start();
        var last_probe: u64 = 0;
        while (!t.stopping.load(.acquire)) {
            const exited = job.waitExit(200, null) != .timed_out;
            // Read new output, line by line.
            const chunk = try job.readOutput(a, offset, 64 * 1024);
            offset = chunk.next;
            try pending.appendSlice(a, chunk.data);
            while (std.mem.indexOfScalar(u8, pending.items, '\n')) |nl| {
                const line = std.mem.trimRight(u8, pending.items[0..nl], "\r");
                log.raw("ngrok", line);
                const owned = try a.dupe(u8, line);
                try tail.append(a, owned);
                if (tail.items.len > 20) _ = tail.orderedRemove(0);
                if (api_addr == null) api_addr = webAddr(a, owned);
                const rest = try a.dupe(u8, pending.items[nl + 1 ..]);
                pending.clearRetainingCapacity();
                try pending.appendSlice(a, rest);
            }
            if (exited) {
                return .{ .reason = classify(a, tail.items, job.exitCode()), .slow = isAccountProblem(tail.items), .was_online = online };
            }
            if (!online) {
                const now = timer.read() / std.time.ns_per_ms;
                if (api_addr != null and now - last_probe >= 500) {
                    last_probe = now;
                    if (publicUrl(a, api_addr.?, t.opts.origin)) |u| {
                        const n = @min(u.len, t.url_buf.len);
                        @memcpy(t.url_buf[0..n], u[0..n]);
                        t.url_len = n;
                        online = true;
                        t.emit(.{ .state = .online, .url = t.url() });
                    }
                }
                if (!online and now > connect_timeout_ms) {
                    return .{ .reason = i18n.t(a, "tunnel.reason.no_url", &.{"30"}), .slow = false };
                }
            }
        }
        return .{ .reason = "stopped", .slow = false };
    }
};

/// `msg="starting web service" ... addr=127.0.0.1:4040` -> the address.
fn webAddr(a: std.mem.Allocator, line: []const u8) ?[]const u8 {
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

const Kind = enum { offline, limit, auth, domain, other };

/// Go's tunnelFailureKey for ngrok. Exact ERR_NGROK codes win over words;
/// words count only on error lines.
fn kindOf(a: std.mem.Allocator, lines: []const []const u8) Kind {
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

fn isAccountProblem(lines: []const []const u8) bool {
    var buf: [16 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buf);
    return switch (kindOf(fba.allocator(), lines)) {
        .limit, .auth, .domain => true,
        else => false,
    };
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
fn publicUrl(a: std.mem.Allocator, api: []const u8, origin: []const u8) ?[]const u8 {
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

extern "kernel32" fn SearchPathW(?[*:0]const u16, [*:0]const u16, ?[*:0]const u16, u32, [*]u16, ?*?[*]u16) callconv(.winapi) u32;

/// Go findToolExecutable: <dir>\tools and <dir> for the exe folder and its
/// parents, then PATH.
pub fn findTool(a: std.mem.Allocator, base_dir: []const u8, name: []const u8) ?[]const u8 {
    var dir: ?[]const u8 = base_dir;
    while (dir) |d| {
        for ([_][]const u8{ "tools", "" }) |sub| {
            const p = (if (sub.len > 0) std.fs.path.join(a, &.{ d, sub, name }) else std.fs.path.join(a, &.{ d, name })) catch return null;
            if (std.fs.cwd().access(p, .{})) |_| return p else |_| {}
        }
        dir = std.fs.path.dirname(d);
    }
    const wname = std.unicode.utf8ToUtf16LeAllocZ(a, name) catch return null;
    var out: [1024]u16 = undefined;
    const n = SearchPathW(null, wname.ptr, null, out.len, &out, null);
    if (n == 0 or n >= out.len) return null;
    return std.unicode.utf16LeToUtf8Alloc(a, out[0..n]) catch null;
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
