//! Public tunnel supervisor (Go internal/server/tunnel.go, M2).
//!
//! Chain, in order (Go tunnelProviders): the permanent address (a Cloudflare
//! named tunnel, only when set up), ngrok (when a domain is set), a
//! cloudflared quick tunnel (two attempts) and pinggy (ssh). `provider` in
//! devspace.toml can pick a single one. Each attempt prints a "starting"
//! line and, when it fails, one line with the reason in plain words (Go's
//! translations); the program's own output goes to devspace.log.
//!
//! A started tunnel is checked end to end (tunnel_probe: authoritative DNS,
//! then an MCP initialize through the public URL) before its address is
//! shown, so it is not pasted into ChatGPT before it works. If the program
//! exits later, the chain starts again with backoff (5 s doubling to 60 s,
//! with jitter; reset after 2 minutes up).

const std = @import("std");
const windows = std.os.windows;
const os = @import("os.zig");
const proc = if (@import("builtin").os.tag == .windows) @import("proc_windows.zig") else @import("proc_posix.zig");
const log = @import("log.zig");
const i18n = @import("i18n.zig");
const probe = @import("tunnel_probe.zig");
const ngrok = @import("tunnel_ngrok.zig");
const watchdog = @import("watchdog.zig");
const builtin = @import("builtin");

/// Debug builds only (tests): DEVSPACE_TEST_PROBE=ok|dns|fail|late replaces
/// the network check (late: "not in DNS" until DEVSPACE_TEST_LATE_MS after
/// the tunnel connected, then ok); DEVSPACE_TEST_READY_MS,
/// DEVSPACE_TEST_PENDING_MAX_MS and DEVSPACE_TEST_PENDING_POLL_MS shorten
/// the waits.
const TestProbe = enum { none, ok, dns, fail, late };
var test_probe: TestProbe = .none;
var test_late_ms: u64 = 0;
/// Debug builds only: while this file exists, every check fails (a tunnel
/// that runs but no longer passes traffic).
var test_fail_file_buf: [260]u8 = undefined;
var test_fail_file: []const u8 = "";

fn envU64(name: []const u8, into: *u64) void {
    var buf: [32]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buf);
    if (std.process.getEnvVarOwned(fba.allocator(), name)) |v| {
        into.* = std.fmt.parseInt(u64, v, 10) catch into.*;
    } else |_| {}
}

fn readTestHooks() void {
    if (builtin.mode != .Debug) return;
    var buf: [600]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buf);
    if (std.process.getEnvVarOwned(fba.allocator(), "DEVSPACE_TEST_PROBE")) |v| {
        test_probe = std.meta.stringToEnum(TestProbe, v) orelse .none;
    } else |_| {}
    envU64("DEVSPACE_TEST_READY_MS", &ready_timeout_ms);
    envU64("DEVSPACE_TEST_LATE_MS", &test_late_ms);
    envU64("DEVSPACE_TEST_PENDING_MAX_MS", &pending_max_ms);
    envU64("DEVSPACE_TEST_PENDING_POLL_MS", &pending_poll_ms);
    envU64("DEVSPACE_TEST_HEALTH_MS", &health_every_ms);
    envU64("DEVSPACE_TEST_HEALTH_RETRY_MS", &health_retry_ms);
    if (std.process.getEnvVarOwned(fba.allocator(), "DEVSPACE_TEST_PROBE_FAIL_FILE")) |v| {
        const n = @min(v.len, test_fail_file_buf.len);
        @memcpy(test_fail_file_buf[0..n], v[0..n]);
        test_fail_file = test_fail_file_buf[0..n];
    } else |_| {}
}

pub const Mode = enum { auto, ngrok, cloudflare, quick, pinggy };

pub const Kind = enum {
    named,
    ngrok,
    quick,
    pinggy,

    /// Go's provider names (the log and the reason texts use them).
    pub fn name(k: Kind) []const u8 {
        return switch (k) {
            .named => "named",
            .ngrok => "ngrok",
            .quick => "cloudflared",
            .pinggy => "pinggy",
        };
    }
};

pub const EventKind = enum {
    starting,
    attempt_failed,
    switching,
    connected,
    waiting,
    check_failed,
    active,
    reconnecting,
    reconnected,
    exited,
    all_failed,
    local_only,
    named_invalid,
    /// A quick tunnel is connected but Cloudflare has not published its
    /// name yet: it waits in the background, the chain goes on.
    dns_delayed,
    /// A tunnel that waited in the background started to work.
    delayed_ready,
    /// The user's order (`tunnel.order`) has no usable provider: no tunnel.
    order_empty,
    /// A provider in the user's order is not set up; the next one is tried.
    skipped,
    /// N5: the tunnel runs but stopped answering; it is restarted.
    unhealthy,
    /// N4: after a network change or wake-up the tunnel does not answer.
    network_lost,
    stopped,
};

pub const Event = struct {
    kind: EventKind,
    provider: Kind = .quick,
    label: []const u8 = "",
    attempt: u8 = 0,
    attempts: u8 = 0,
    reason: []const u8 = "",
    /// Public base URL (https://host, no path).
    url: []const u8 = "",
    delay_ms: u64 = 0,
    total_s: u32 = 0,
    changed: bool = false,
    /// `active` after a restart: the address is the one shown before.
    same: bool = false,
    /// `active`: a permanent (named) tunnel. `exited`: the tunnel that
    /// stopped keeps its address when it starts again (a named tunnel, or
    /// ngrok with a fixed domain).
    permanent: bool = false,
};

pub const Options = struct {
    mode: Mode = .auto,
    ngrok_exe: []const u8 = "",
    ngrok_domain: []const u8 = "",
    /// Folder of devspace.toml: tools\ and parents are searched from here
    /// and from the exe folder; the named tunnel file lives here.
    base_dir: []const u8,
    exe_dir: []const u8,
    /// Local server, e.g. 127.0.0.1:7676.
    origin: []const u8,
    /// Path ChatGPT uses, e.g. /mcp/<secret> or /mcp (for the check).
    public_path: []const u8 = "/mcp",
    /// The user's order (`tunnel.order`): exactly these, in this order.
    /// Null: the automatic chain for `mode`.
    order: ?[]const Kind = null,
    on_event: ?*const fn (ctx: ?*anyopaque, ev: Event) void = null,
    ctx: ?*anyopaque = null,
};

const cloudflared_connect_ms = 60_000;
const pinggy_connect_ms = 30_000;
const ngrok_connect_ms = 30_000;
pub var ready_timeout_ms: u64 = 90_000;
/// Cloudflare incident (cloudflared#1835): a quick tunnel registers but its
/// name reaches DNS 4.5-22 minutes later. Such a tunnel is kept in the
/// background this long while the chain tries the others; whichever answers
/// first wins.
pub var pending_max_ms: u64 = 25 * 60_000;
pub var pending_poll_ms: u64 = 10_000;
/// N5: end-to-end check of a working tunnel; this many failures in a row
/// restart it. After a network change the first check runs at once.
pub var health_every_ms: u64 = 60_000;
/// After a failed check the next ones come after this, then twice this
/// (5 s, 10 s): a restart needs failures spread over at least 15 s, so a
/// short hiccup (a network change, ngrok rebuilding its session) passes.
pub var health_retry_ms: u64 = 5_000;
const health_failures = 3;
/// While the tunnel program says it is reconnecting by itself (N2), checks
/// wait at most this long; after that a dead tunnel is restarted anyway.
const reconnect_grace_ms = 60_000;
/// Network changes come in bursts (several interfaces): wait this long.
const network_settle_ms = 3_000;
const max_pending = 2;
const ring_bytes = 256 * 1024;
const tail_lines = 12;

const Provider = struct { kind: Kind, label: []const u8, attempts: u8 };

pub const Named = struct { hostname: []const u8, token: []const u8 };

pub const Supervisor = struct {
    gpa: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,
    opts: Options,
    stopping: std.atomic.Value(bool) = .init(false),
    thread: ?std.Thread = null,
    done_event: os.Event,
    mutex: std.Thread.Mutex = .{},
    job: ?*proc.Job = null,
    named: ?Named = null,
    bundle: ?std.crypto.Certificate.Bundle = null,
    last_url_buf: [256]u8 = undefined,
    last_url_len: usize = 0,
    /// The tunnel shown last keeps its address across a restart.
    last_fixed: bool = false,
    /// Quick tunnels waiting for Cloudflare's DNS (see pending_max_ms).
    /// Changed only by the supervisor thread, under `mutex` (stop reads it).
    pendings: [max_pending]?*Pending = .{null} ** max_pending,
    winner: ?*Pending = null,
    /// Set by `networkChanged` (any thread), read by the supervisor.
    network_changed: std.atomic.Value(bool) = .init(false),
    last_poll_ms: i64 = 0,
    delay_said: bool = false,

    const Pending = struct {
        arena: std.heap.ArenaAllocator,
        run: Running,
    };

    pub fn start(gpa: std.mem.Allocator, opts: Options) !*Supervisor {
        readTestHooks();
        const s = try gpa.create(Supervisor);
        errdefer gpa.destroy(s);
        const ev = try os.eventCreate();
        s.* = .{ .gpa = gpa, .arena = .init(gpa), .opts = opts, .done_event = ev };
        const a = s.arena.allocator();
        s.opts.ngrok_exe = try a.dupe(u8, opts.ngrok_exe);
        s.opts.ngrok_domain = try a.dupe(u8, opts.ngrok_domain);
        s.opts.base_dir = try a.dupe(u8, opts.base_dir);
        s.opts.exe_dir = try a.dupe(u8, opts.exe_dir);
        s.opts.origin = try a.dupe(u8, opts.origin);
        s.opts.public_path = try a.dupe(u8, opts.public_path);
        if (opts.order) |o| s.opts.order = try a.dupe(Kind, o);
        s.thread = try std.Thread.spawn(.{ .stack_size = 1024 * 1024 }, run, .{s});
        return s;
    }

    /// Stops the tunnel program and the supervisor. Bounded: a check that
    /// is in flight (a slow connect) is abandoned after 3 s and the
    /// supervisor's memory is left to the process exit.
    pub fn stop(s: *Supervisor) void {
        s.stopping.store(true, .release);
        s.mutex.lock();
        if (s.job) |j| j.cancel();
        for (s.pendings) |pp| if (pp) |p| p.run.job.cancel();
        if (s.winner) |w| w.run.job.cancel();
        s.mutex.unlock();
        if (!os.eventWait(s.done_event, 3000)) {
            log.detail("tunnel: supervisor still busy (a check in flight); leaving it to the process exit", .{});
            if (s.thread) |t| t.detach();
            return;
        }
        if (s.thread) |t| t.join(); // bounded: done_event is set as the thread's last step
        os.eventDestroy(s.done_event);
        s.arena.deinit();
        s.gpa.destroy(s);
    }

    /// N4: Windows woke up or the network changed (GUI WM_POWERBROADCAST,
    /// NotifyIpInterfaceChange). The tunnel is checked at once.
    pub fn networkChanged(s: *Supervisor) void {
        s.network_changed.store(true, .release);
    }

    fn emit(s: *Supervisor, ev: Event) void {
        if (s.opts.on_event) |f| f(s.opts.ctx, ev);
    }

    fn stopped(s: *Supervisor) bool {
        return s.stopping.load(.acquire);
    }

    fn sleepUnlessStopping(s: *Supervisor, ms: u64) void {
        var left = ms;
        while (left > 0 and !s.stopped()) {
            const step: u64 = @min(left, 200);
            std.Thread.sleep(step * std.time.ns_per_ms);
            left -= step;
        }
    }

    fn run(s: *Supervisor) void {
        defer os.eventSet(s.done_event);
        var attempt: u32 = 0;
        var prng = std.Random.DefaultPrng.init(@bitCast(std.time.milliTimestamp()));
        while (!s.stopped()) {
            var round_arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
            defer round_arena.deinit();
            const a = round_arena.allocator();
            const result = s.round(a);
            if (s.stopped()) break;
            switch (result) {
                .no_program => {
                    s.emit(.{ .kind = .local_only });
                    log.detail("no tunnel program found; server is available locally only", .{});
                    while (!s.stopped()) s.sleepUnlessStopping(1000);
                    break;
                },
                .nothing_enabled => {
                    s.emit(.{ .kind = .order_empty });
                    log.detail("tunnel.order has no usable provider; server is available locally only", .{});
                    while (!s.stopped()) s.sleepUnlessStopping(1000);
                    break;
                },
                .exited => |up_ms| if (up_ms >= 120_000) {
                    attempt = 0;
                },
                .all_failed => {},
            }
            const delay = backoff(attempt, prng.random());
            attempt += 1;
            s.emit(.{ .kind = if (result == .exited) .exited else .all_failed, .delay_ms = delay, .permanent = result == .exited and s.last_fixed });
            log.detail("restarting tunnel in {d} ms (attempt {d})", .{ delay, attempt });
            s.waitPolling(delay);
        }
        s.dropAllPending();
        if (s.winner) |w| s.freePending(w);
        s.winner = null;
        s.emit(.{ .kind = .stopped });
    }

    const RoundResult = union(enum) { no_program, nothing_enabled, all_failed, exited: u64 };

    fn providers(s: *Supervisor, a: std.mem.Allocator) []const Provider {
        const quick: Provider = .{ .kind = .quick, .label = "cloudflared", .attempts = 2 };
        const pinggy: Provider = .{ .kind = .pinggy, .label = "pinggy", .attempts = 1 };
        const ngrok_p: Provider = .{ .kind = .ngrok, .label = if (s.opts.ngrok_domain.len > 0) std.fmt.allocPrint(a, "ngrok ({s})", .{s.opts.ngrok_domain}) catch "ngrok" else "ngrok", .attempts = 1 };
        s.named = null;
        var named_p: ?Provider = null;
        if (loadNamed(a, s.opts.base_dir)) |n| {
            if (n) |nn| {
                s.named = nn;
                named_p = .{ .kind = .named, .label = std.fmt.allocPrint(a, "cloudflared ({s})", .{nn.hostname}) catch "cloudflared", .attempts = 1 };
            }
        } else |e| {
            log.detail("permanent address not used: {s}", .{@errorName(e)});
            s.emit(.{ .kind = .named_invalid, .reason = named_file });
        }
        var list: std.ArrayList(Provider) = .empty;
        if (s.opts.order) |order| {
            for (order) |k| switch (k) {
                .named => if (named_p) |n| list.append(a, n) catch {} else s.emit(.{ .kind = .skipped, .provider = .named, .label = "Cloudflare", .reason = named_file }),
                .ngrok => list.append(a, ngrok_p) catch {},
                .quick => list.append(a, quick) catch {},
                .pinggy => list.append(a, pinggy) catch {},
            };
            return list.items;
        }
        switch (s.opts.mode) {
            .ngrok => list.append(a, ngrok_p) catch {},
            .quick => list.append(a, quick) catch {},
            .pinggy => list.append(a, pinggy) catch {},
            .cloudflare => if (named_p) |n| list.append(a, n) catch {},
            .auto => {},
        }
        if (list.items.len > 0) return list.items;
        if (named_p) |n| list.append(a, n) catch {};
        if (s.opts.ngrok_domain.len > 0 or s.opts.ngrok_exe.len > 0) list.append(a, ngrok_p) catch {};
        list.append(a, quick) catch {};
        list.append(a, pinggy) catch {};
        return list.items;
    }

    fn round(s: *Supervisor, a: std.mem.Allocator) RoundResult {
        if (s.winner != null) return s.serveWinner();
        const chain = s.providers(a);
        if (chain.len == 0 and s.pendingCount() == 0) return .nothing_enabled;
        var installed = s.pendingCount() > 0;
        outer: for (chain, 0..) |p, i| {
            if (p.kind == .quick and s.pendingCount() >= max_pending) {
                log.detail("cloudflared: {d} quick tunnels already wait for DNS; not starting another", .{max_pending});
                installed = true;
                continue;
            }
            var n: u8 = 1;
            while (n <= p.attempts) : (n += 1) {
                if (s.stopped()) return .all_failed;
                if (s.winner != null) break :outer;
                s.emit(.{ .kind = .starting, .provider = p.kind, .label = p.label, .attempt = n, .attempts = p.attempts });
                var why: Why = .{};
                if (s.startProvider(a, p.kind, &why)) |r| {
                    installed = true;
                    var run_state = r;
                    var keep = false;
                    defer if (!keep) s.finishJob(run_state.job);
                    if (s.announce(a, &run_state, p, &why)) {
                        // Another tunnel works: the waiting ones are not needed.
                        s.dropAllPending();
                        const started = std.time.milliTimestamp();
                        s.watch(a, &run_state);
                        if (s.stopped()) return .all_failed;
                        log.detail("tunnel exited; public URL is no longer active; server remains available locally", .{});
                        return .{ .exited = @intCast(@max(0, std.time.milliTimestamp() - started)) };
                    }
                    if (why.kind == .not_in_dns and p.kind == .quick and s.pendingCount() < max_pending) {
                        if (s.park(&run_state)) {
                            keep = true;
                            if (!s.delay_said) {
                                s.delay_said = true;
                                s.emit(.{ .kind = .dns_delayed, .provider = p.kind, .label = p.label });
                            }
                            log.detail("{s} waits in the background for Cloudflare's DNS (up to {d} min)", .{ run_state.url, pending_max_ms / 60_000 });
                            continue;
                        }
                    }
                } else |_| {
                    if (why.kind != .missing) installed = true;
                }
                if (s.stopped()) return .all_failed;
                if (why.kind == .preempted) break :outer;
                const reason = s.reasonText(a, p.kind, &why);
                log.detail("{s} attempt {d} failed: {s}", .{ p.kind.name(), n, why.detail() });
                s.emit(.{ .kind = .attempt_failed, .provider = p.kind, .label = p.label, .attempt = n, .attempts = p.attempts, .reason = reason });
                if (why.kind == .missing) break;
            }
            if (i + 1 < chain.len and s.winner == null) s.emit(.{ .kind = .switching, .provider = chain[i + 1].kind, .label = chain[i + 1].label });
        }
        if (s.winner != null) return s.serveWinner();
        if (!installed) return .no_program;
        return .all_failed;
    }

    // ------------------------------------------------------------ waiting for DNS

    fn pendingCount(s: *Supervisor) usize {
        var n: usize = 0;
        for (s.pendings) |p| if (p != null) {
            n += 1;
        };
        return n;
    }

    /// Moves a connected quick tunnel to the background list; its memory
    /// moves to its own arena (the round's arena ends with the round).
    fn park(s: *Supervisor, r: *Running) bool {
        const p = s.gpa.create(Pending) catch return false;
        p.* = .{ .arena = .init(std.heap.page_allocator), .run = r.* };
        const pa = p.arena.allocator();
        p.run.url = pa.dupe(u8, r.url) catch {
            p.arena.deinit();
            s.gpa.destroy(p);
            return false;
        };
        p.run.pending = .empty;
        p.run.tail = .empty;
        p.run.api_addr = null;
        p.run.mask = "";
        s.mutex.lock();
        defer s.mutex.unlock();
        for (&s.pendings) |*slot| if (slot.* == null) {
            slot.* = p;
            if (s.job == r.job) s.job = null;
            return true;
        };
        p.arena.deinit();
        s.gpa.destroy(p);
        return false;
    }

    fn freePending(s: *Supervisor, p: *Pending) void {
        const r = p.run.job.finish(.cancelled) catch null;
        if (r) |res| s.gpa.free(res.output);
        p.arena.deinit();
        s.gpa.destroy(p);
    }

    fn dropAllPending(s: *Supervisor) void {
        for (&s.pendings) |*slot| if (slot.*) |p| {
            s.mutex.lock();
            slot.* = null;
            s.mutex.unlock();
            log.detail("{s}: stopped (no longer needed)", .{p.run.url});
            s.freePending(p);
        };
    }

    /// Checks the waiting tunnels (every pending_poll_ms). True when one
    /// works: it becomes `winner` and whatever runs now gives way.
    fn pollPending(s: *Supervisor) bool {
        if (s.winner != null) return true;
        if (s.pendingCount() == 0) return false;
        const now = std.time.milliTimestamp();
        if (now - s.last_poll_ms < @as(i64, @intCast(pending_poll_ms))) return false;
        s.last_poll_ms = now;
        for (&s.pendings) |*slot| if (slot.*) |p| {
            const pa = p.arena.allocator();
            const exited = p.run.job.waitExit(0, null) != .timed_out;
            s.pump(pa, &p.run) catch {};
            const age: u64 = @intCast(@max(0, now - p.run.born_ms));
            if (exited or age > pending_max_ms) {
                log.detail("{s}: {s}; no longer waiting for it", .{ p.run.url, if (exited) "cloudflared exited" else "still not in DNS after the wait" });
                s.mutex.lock();
                slot.* = null;
                s.mutex.unlock();
                s.freePending(p);
                continue;
            }
            var pr = std.heap.ArenaAllocator.init(std.heap.page_allocator);
            defer pr.deinit();
            var d: probe.Diag = .{};
            if (s.checkOnce(pr.allocator(), &p.run, &d)) {
                log.detail("{s} works now, {d} s after it connected", .{ p.run.url, age / 1000 });
                s.mutex.lock();
                slot.* = null;
                s.winner = p;
                s.mutex.unlock();
                return true;
            }
        };
        return false;
    }

    /// Sleeps `ms` (or until stop), checking the waiting tunnels.
    fn waitPolling(s: *Supervisor, ms: u64) void {
        var left = ms;
        while (left > 0 and !s.stopped()) {
            if (s.pollPending()) return;
            // N3: the network is back (or changed): try again now.
            if (s.network_changed.swap(false, .acq_rel)) {
                log.detail("network changed: retrying the tunnel now", .{});
                return;
            }
            const step: u64 = @min(left, 200);
            std.Thread.sleep(step * std.time.ns_per_ms);
            left -= step;
        }
    }

    /// A tunnel that waited in the background works: stop the others, show
    /// its address, keep it until it exits.
    fn serveWinner(s: *Supervisor) RoundResult {
        const w = s.winner.?;
        s.dropAllPending();
        s.emit(.{ .kind = .delayed_ready, .provider = w.run.kind, .url = w.run.url });
        s.activate(&w.run);
        const started = std.time.milliTimestamp();
        s.watch(w.arena.allocator(), &w.run);
        s.mutex.lock();
        s.winner = null;
        s.mutex.unlock();
        s.freePending(w);
        if (s.stopped()) return .all_failed;
        return .{ .exited = @intCast(@max(0, std.time.milliTimestamp() - started)) };
    }

    /// One end-to-end check (or the test stand-in).
    fn checkOnce(s: *Supervisor, a: std.mem.Allocator, r: *const Running, d: *probe.Diag) bool {
        const wd = watchdog.begin("tunnel check", 45_000);
        defer watchdog.end(wd);
        if (test_fail_file.len > 0) if (std.fs.cwd().access(test_fail_file, .{})) |_| {
            d.set(.other, "POST /mcp: no answer (test)", .{}) catch {};
            return false;
        } else |_| {};
        switch (test_probe) {
            .ok => return true,
            .dns => d.set(.not_in_dns, "lookup: no such host (test)", .{}) catch {},
            .fail => d.set(.other, "POST /mcp: HTTP 502 (test)", .{}) catch {},
            .late => {
                if (std.mem.indexOf(u8, r.url, ".trycloudflare.com") == null) return true;
                const age: u64 = @intCast(@max(0, std.time.milliTimestamp() - r.born_ms));
                if (age >= test_late_ms) return true;
                d.set(.not_in_dns, "lookup: no such host (test, late)", .{}) catch {};
            },
            .none => return if (probe.probeOnce(a, s.certs(), r.url, s.opts.public_path, d)) |_| true else |_| false,
        }
        return false;
    }

    // ------------------------------------------------------------ one program

    const Running = struct {
        job: *proc.Job,
        url: []const u8 = "",
        permanent: bool = false,
        offset: u64 = 0,
        pending: std.ArrayList(u8) = .empty,
        tail: std.ArrayList([]const u8) = .empty,
        connected: bool = false,
        api_addr: ?[]const u8 = null,
        mask: []const u8 = "",
        kind: Kind,
        // Reconnect watch (cloudflared: live connection indexes; ngrok:
        // its session lines).
        conns: u32 = 0,
        watching: bool = false,
        down: bool = false,
        down_since_ms: i64 = 0,
        /// When the program reported the tunnel connected.
        born_ms: i64 = 0,
    };

    fn finishJob(s: *Supervisor, job: *proc.Job) void {
        s.mutex.lock();
        s.job = null;
        s.mutex.unlock();
        const r = job.finish(.cancelled) catch null;
        if (r) |res| s.gpa.free(res.output);
    }

    fn findProgram(s: *Supervisor, a: std.mem.Allocator, file: []const u8) ?[]const u8 {
        // Same lookup as the Settings status line (ngrok.locateProgram).
        return if (ngrok.locateProgram(a, s.opts.exe_dir, s.opts.base_dir, file)) |f| f.path else null;
    }

    /// Every argument quoted for the platform's command line (`/bin/sh -c`
    /// on Linux and macOS): no setting can add a word or a shell command.
    fn appendArgs(a: std.mem.Allocator, cmd: *std.ArrayList(u8), args: []const []const u8) !void {
        for (args) |x| try proc.appendQuotedArg(a, cmd, x);
    }

    fn startProvider(s: *Supervisor, a: std.mem.Allocator, kind: Kind, why: *Why) !Running {
        var cmd: std.ArrayList(u8) = .empty;
        var env: []const [2][]const u8 = &.{};
        var fixed_url: []const u8 = "";
        var mask: []const u8 = "";
        var timeout_ms: u64 = cloudflared_connect_ms;
        const origin_url = try std.fmt.allocPrint(a, "http://{s}", .{s.opts.origin});
        switch (kind) {
            .quick, .named => {
                const exe = s.findProgram(a, ngrok.exeName("cloudflared")) orelse return why.fail(.missing, "", .{});
                log.detail("cloudflared: {s}", .{exe});
                if (kind == .quick) {
                    try appendArgs(a, &cmd, &.{ exe, "tunnel", "--no-autoupdate", "--url", origin_url });
                } else {
                    const n = s.named orelse return why.fail(.missing, "", .{});
                    try appendArgs(a, &cmd, &.{ exe, "tunnel", "--no-autoupdate", "run" });
                    const kv = try a.alloc([2][]const u8, 1);
                    kv[0] = .{ "TUNNEL_TOKEN", n.token };
                    env = kv;
                    fixed_url = try std.fmt.allocPrint(a, "https://{s}", .{n.hostname});
                    mask = n.token;
                }
            },
            .ngrok => {
                const exe = (if (s.opts.ngrok_exe.len > 0) (if (std.fs.cwd().access(s.opts.ngrok_exe, .{})) |_| s.opts.ngrok_exe else |_| null) else null) orelse
                    s.findProgram(a, ngrok.exeName("ngrok")) orelse return why.fail(.missing, "", .{});
                log.detail("ngrok: {s}", .{exe});
                try appendArgs(a, &cmd, &.{ exe, "http", origin_url, "--log", "stdout", "--log-format", "logfmt" });
                if (s.opts.ngrok_domain.len > 0) try appendArgs(a, &cmd, &.{ "--url", try std.fmt.allocPrint(a, "https://{s}", .{s.opts.ngrok_domain}) });
                timeout_ms = ngrok_connect_ms;
            },
            .pinggy => {
                const exe = s.findProgram(a, ngrok.exeName("ssh")) orelse return why.fail(.missing, "", .{});
                log.detail("ssh: {s}", .{exe});
                // -T: plain URL lines instead of a full-screen UI. BatchMode:
                // never wait for a password or host-key answer.
                try appendArgs(a, &cmd, &.{
                    exe,                         "-T",                   "-p",                        "443",
                    "-o",                        "StrictHostKeyChecking=accept-new", "-o",       "BatchMode=yes",
                    "-o",                        "ExitOnForwardFailure=yes",         "-o",       "ConnectTimeout=10",
                    "-o",                        "ServerAliveInterval=30",           "-o",       "ServerAliveCountMax=3",
                    "-R",                        try std.fmt.allocPrint(a, "0:{s}", .{s.opts.origin}), "a.pinggy.io", "x:xff",
                });
                timeout_ms = pinggy_connect_ms;
            },
        }
        const job = proc.Job.start(s.gpa, .{ .command_line = cmd.items, .output = .{ .ring = ring_bytes }, .extra_env = env }) catch |e|
            return why.fail(.exited, "start: {s}", .{@errorName(e)});
        s.mutex.lock();
        s.job = job;
        s.mutex.unlock();
        var r: Running = .{ .job = job, .kind = kind, .mask = mask, .permanent = kind == .named };
        if (fixed_url.len > 0) r.url = fixed_url;
        errdefer s.finishJob(job);

        var timer = try std.time.Timer.start();
        var last_api: u64 = 0;
        while (!s.stopped()) {
            const exited = job.waitExit(200, null) != .timed_out;
            try s.pump(a, &r);
            if (kind == .ngrok and r.url.len == 0 and r.api_addr != null) {
                const now = timer.read() / std.time.ns_per_ms;
                if (now - last_api >= 250) {
                    last_api = now;
                    if (ngrok.publicUrl(a, r.api_addr.?, s.opts.origin)) |u| r.url = u;
                }
            }
            const needs_conn = kind == .quick or kind == .named;
            const ready = r.url.len > 0 and (!needs_conn or r.connected);
            if (exited) {
                why.tail = r.tail.items;
                why.exit_code = job.exitCode();
                return why.fail(.exited, "exited (code {d})", .{job.exitCode() orelse 0});
            }
            if (ready) {
                r.born_ms = std.time.milliTimestamp();
                return r;
            }
            if (s.pollPending()) return why.fail(.preempted, "a waiting tunnel works now", .{});
            if (timer.read() / std.time.ns_per_ms > timeout_ms) {
                why.tail = r.tail.items;
                why.seconds = @intCast(timeout_ms / 1000);
                return if (r.url.len == 0) why.fail(.no_url, "no public URL after {d} s", .{timeout_ms / 1000}) else why.fail(.no_connection, "no tunnel connection after {d} s", .{timeout_ms / 1000});
            }
        }
        return why.fail(.exited, "stopped", .{});
    }

    /// Reads new output: log lines (secrets masked), keep a tail, find the
    /// URL, the connection and ngrok's API address, follow reconnects.
    fn pump(s: *Supervisor, a: std.mem.Allocator, r: *Running) !void {
        const chunk = try r.job.readOutput(a, r.offset, 64 * 1024);
        r.offset = chunk.next;
        try r.pending.appendSlice(a, chunk.data);
        var pos: usize = 0;
        while (std.mem.indexOfScalarPos(u8, r.pending.items, pos, '\n')) |nl| {
            const raw = std.mem.trimRight(u8, r.pending.items[pos..nl], "\r");
            pos = nl + 1;
            const line = if (r.mask.len > 0) try std.mem.replaceOwned(u8, a, raw, r.mask, "[token hidden]") else try a.dupe(u8, raw);
            log.raw(r.kind.name(), line);
            try r.tail.append(a, line);
            if (r.tail.items.len > tail_lines) _ = r.tail.orderedRemove(0);
            switch (r.kind) {
                .quick => if (r.url.len == 0) {
                    if (findUrl(line, ".trycloudflare.com")) |u| r.url = try a.dupe(u8, u);
                },
                .pinggy => if (r.url.len == 0) {
                    if (findPinggyUrl(line)) |u| r.url = try a.dupe(u8, u);
                },
                .ngrok => {
                    if (r.api_addr == null) r.api_addr = ngrok.webAddr(a, line);
                    if (ngrok.sessionEvent(line)) |ev| s.setDown(r, ev == .down);
                },
                .named => {},
            }
            if (r.kind == .quick or r.kind == .named) s.followConnection(r, line);
        }
        if (pos > 0) {
            const rest = try a.dupe(u8, r.pending.items[pos..]);
            r.pending.clearRetainingCapacity();
            try r.pending.appendSlice(a, rest);
        }
    }

    /// Go connectionWatch, simplified to a count: when the last edge
    /// connection drops, say "reconnecting"; when one is back, "reconnected".
    fn followConnection(s: *Supervisor, r: *Running, line: []const u8) void {
        if (std.mem.indexOf(u8, line, "Registered tunnel connection") != null) {
            r.connected = true;
            r.conns += 1;
            s.setDown(r, false);
            return;
        }
        const dropped = [_][]const u8{ "Unregistered tunnel connection", "Connection terminated", "Serve tunnel error", "failed to serve tunnel connection", "Retrying connection in" };
        for (dropped) |d| if (std.ascii.indexOfIgnoreCase(line, d) != null) {
            r.conns = if (std.mem.indexOf(u8, line, "connIndex=") != null) r.conns -| 1 else 0;
            if (r.conns == 0) s.setDown(r, true);
            return;
        };
    }

    /// The program says its connection to the edge is gone (it reconnects
    /// by itself) or back: "reconnecting" / "reconnected", once each.
    fn setDown(s: *Supervisor, r: *Running, down: bool) void {
        if (!r.watching or r.down == down) return;
        r.down = down;
        if (down) {
            r.down_since_ms = std.time.milliTimestamp();
            log.detail("{s} reconnects by itself; checks wait (up to {d} s)", .{ r.kind.name(), reconnect_grace_ms / 1000 });
        }
        s.emit(.{ .kind = if (down) .reconnecting else .reconnected });
    }

    /// Go announceTunnel: "connected", "waiting", the end-to-end check,
    /// then the address. False when nobody could use this tunnel (the name
    /// never appeared in DNS, or a permanent address does not answer).
    fn announce(s: *Supervisor, a: std.mem.Allocator, r: *Running, p: Provider, why: *Why) bool {
        s.emit(.{ .kind = .connected, .provider = p.kind, .url = r.url, .permanent = r.permanent });
        s.emit(.{ .kind = .waiting, .provider = p.kind, .url = r.url, .total_s = @intCast(ready_timeout_ms / 1000) });
        var d: probe.Diag = .{};
        var ok = false;
        var exited = false;
        var timer = std.time.Timer.start() catch unreachable;
        var delay: u64 = 500;
        while (!s.stopped()) {
            var pa = std.heap.ArenaAllocator.init(std.heap.page_allocator);
            defer pa.deinit();
            d = .{};
            if (s.checkOnce(pa.allocator(), r, &d)) {
                ok = true;
                break;
            }
            if (s.pollPending()) {
                why.note(.preempted, "a waiting tunnel works now", .{});
                return false;
            }
            if (r.job.waitExit(0, null) != .timed_out) {
                exited = true;
                break;
            }
            s.pump(a, r) catch {};
            if (timer.read() / std.time.ns_per_ms + delay > ready_timeout_ms) break;
            s.sleepUnlessStopping(delay);
            delay = @min(delay * 2, 5000);
        }
        if (s.stopped()) return true;
        if (exited) {
            log.detail("tunnel exited before the check through {s}/mcp passed", .{r.url});
            return true;
        }
        if (ok) {
            log.detail("check passed: the MCP server answers through {s}{s}", .{ r.url, s.opts.public_path });
        } else if (d.failure == .not_in_dns) {
            log.detail("{s} is still unknown to DNS after {d} s: {s}", .{ r.url, ready_timeout_ms / 1000, d.message() });
            why.seconds = @intCast(ready_timeout_ms / 1000);
            why.note(.not_in_dns, "{s}", .{d.message()});
            return false;
        } else if (r.permanent) {
            log.detail("check through {s}/mcp did not pass: {s}", .{ r.url, d.message() });
            why.note(.named_check, "{s}", .{d.message()});
            return false;
        } else {
            log.detail("check through {s}/mcp did not pass (the tunnel stays up): {s}", .{ r.url, d.message() });
            s.emit(.{ .kind = .check_failed, .provider = p.kind, .url = r.url });
        }
        s.activate(r);
        return true;
    }

    /// Shows the address (Go StatusActive).
    fn activate(s: *Supervisor, r: *Running) void {
        const changed = s.last_url_len > 0 and !std.mem.eql(u8, s.last_url_buf[0..s.last_url_len], r.url);
        const same = s.last_url_len > 0 and !changed;
        s.last_fixed = r.permanent or (r.kind == .ngrok and s.opts.ngrok_domain.len > 0);
        const n = @min(r.url.len, s.last_url_buf.len);
        @memcpy(s.last_url_buf[0..n], r.url[0..n]);
        s.last_url_len = n;
        r.watching = true;
        s.delay_said = false;
        s.mutex.lock();
        s.job = r.job;
        s.mutex.unlock();
        s.emit(.{ .kind = .active, .provider = r.kind, .url = r.url, .changed = changed, .same = same, .permanent = r.permanent });
    }

    /// Keeps the running tunnel until its program exits or DevSpace stops.
    /// N5: checks it end to end every `health_every_ms`; `health_failures`
    /// failures in a row, spread over at least 15 s (`retryDelay`), stop
    /// it (the caller restarts the chain). Not while the provider says it
    /// is reconnecting by itself (N2), for up to `reconnect_grace_ms`. N4:
    /// after a network change the check runs at once (after a short settle).
    /// DevSpace's own "server busy" answer counts as working: the request
    /// went through the tunnel.
    fn watch(s: *Supervisor, a: std.mem.Allocator, r: *Running) void {
        var next_check = std.time.milliTimestamp() + @as(i64, @intCast(health_every_ms));
        var failures: u32 = 0;
        var after_change = false;
        var busy_said = false;
        while (!s.stopped()) {
            const exited = r.job.waitExit(500, null) != .timed_out;
            s.pump(a, r) catch {};
            if (exited) return;
            if (s.network_changed.swap(false, .acq_rel)) {
                log.detail("network changed or the computer woke up: checking the tunnel", .{});
                after_change = true;
                failures = 0;
                next_check = std.time.milliTimestamp() + network_settle_ms;
            }
            const now = std.time.milliTimestamp();
            if (now < next_check) continue;
            if (r.down and now - r.down_since_ms < reconnect_grace_ms) continue;
            var pa = std.heap.ArenaAllocator.init(std.heap.page_allocator);
            defer pa.deinit();
            var d: probe.Diag = .{};
            if (s.checkOnce(pa.allocator(), r, &d)) {
                if (failures > 0) log.detail("tunnel check passes again", .{});
                if (d.busy and !busy_said) log.detail("tunnel check: the tunnel works; DevSpace answered \"server busy\" (all connections in use)", .{});
                busy_said = d.busy;
                failures = 0;
                after_change = false;
                next_check = std.time.milliTimestamp() + @as(i64, @intCast(health_every_ms));
                continue;
            }
            failures += 1;
            log.detail("tunnel check {d}/{d} failed: {s}", .{ failures, health_failures, d.message() });
            if (failures >= health_failures) {
                var nb: [12]u8 = undefined;
                s.emit(.{ .kind = if (after_change) .network_lost else .unhealthy, .provider = r.kind, .reason = std.fmt.bufPrint(&nb, "{d}", .{failures}) catch "" });
                r.job.kill();
                return;
            }
            next_check = std.time.milliTimestamp() + @as(i64, @intCast(retryDelay(failures)));
        }
    }

    fn certs(s: *Supervisor) std.crypto.Certificate.Bundle {
        if (s.bundle) |b| return b;
        var b: std.crypto.Certificate.Bundle = .{};
        b.rescan(s.arena.allocator()) catch |e| log.detail("certificate store: {s}", .{@errorName(e)});
        s.bundle = b;
        return b;
    }

    fn reasonText(s: *Supervisor, a: std.mem.Allocator, kind: Kind, why: *const Why) []const u8 {
        var sec_buf: [12]u8 = undefined;
        const secs = std.fmt.bufPrint(&sec_buf, "{d}", .{why.seconds}) catch "";
        switch (why.kind) {
            .missing => return switch (kind) {
                // The longer hints name Windows places (optional features,
                // ngrok.exe); elsewhere the plain "not found" says it.
                .pinggy => if (os.is_windows) i18n.get("tunnel.reason.ssh_missing") else i18n.t(a, "tunnel.reason.not_found", &.{"ssh"}),
                .ngrok => if (os.is_windows) i18n.get("tunnel.reason.ngrok_missing") else i18n.t(a, "tunnel.reason.not_found", &.{"ngrok"}),
                else => i18n.t(a, "tunnel.reason.not_found", &.{"cloudflared"}),
            },
            .not_in_dns => return i18n.t(a, "tunnel.reason.not_in_dns", &.{secs}),
            .named_check => return i18n.t(a, "tunnel.reason.named_check", &.{s.opts.origin}),
            .no_url => return i18n.t(a, "tunnel.reason.no_url", &.{secs}),
            .no_connection => return i18n.t(a, "tunnel.reason.no_connection", &.{secs}),
            .preempted => return "",
            .exited => {},
        }
        if (classifyOutput(a, kind, why.tail)) |key| return i18n.get(key);
        const program = switch (kind) {
            .pinggy => "ssh",
            .named, .quick => "cloudflared",
            .ngrok => "ngrok",
        };
        return i18n.t(a, "tunnel.reason.crashed", &.{ program, "devspace.log" });
    }
};

/// Why an attempt failed (Go tunnelStartError plus the sentinel errors).
const Why = struct {
    kind: enum { missing, exited, no_url, no_connection, not_in_dns, named_check, preempted } = .exited,
    tail: []const []const u8 = &.{},
    exit_code: ?u32 = null,
    seconds: u32 = 0,
    buf: [200]u8 = undefined,
    len: usize = 0,

    fn fail(w: *Why, k: @FieldType(Why, "kind"), comptime fmt: []const u8, args: anytype) error{AttemptFailed} {
        w.note(k, fmt, args);
        return error.AttemptFailed;
    }

    fn note(w: *Why, k: @FieldType(Why, "kind"), comptime fmt: []const u8, args: anytype) void {
        w.kind = k;
        w.len = (std.fmt.bufPrint(&w.buf, fmt, args) catch w.buf[0..0]).len;
    }

    fn detail(w: *const Why) []const u8 {
        return if (w.len > 0) w.buf[0..w.len] else @tagName(w.kind);
    }
};

fn anyLine(lines: []const []const u8, needles: []const []const u8) bool {
    for (lines) |l| for (needles) |n| if (std.ascii.indexOfIgnoreCase(l, n) != null) return true;
    return false;
}

const offline_words = [_][]const u8{ "no such host", "could not resolve hostname", "network is unreachable", "no route to host", "i/o timeout", "connection timed out", "operation timed out", "connection refused", "connectex", "actively refused" };

/// Go tunnelFailureKey for an exited program: the locale key, or null.
pub fn classifyOutput(a: std.mem.Allocator, kind: Kind, tail: []const []const u8) ?[]const u8 {
    if (kind == .ngrok) {
        const k = ngrok.kindOf(a, tail);
        return switch (k) {
            .offline => "tunnel.reason.offline",
            .limit => "tunnel.reason.ngrok_limit",
            .auth => "tunnel.reason.ngrok_auth",
            .domain => "tunnel.reason.ngrok_domain",
            .other => null,
        };
    }
    if (anyLine(tail, &offline_words)) return "tunnel.reason.offline";
    switch (kind) {
        .named => if (anyLine(tail, &.{ "token", "unauthorized", "unauthorised" })) return "tunnel.reason.token_invalid",
        // trycloudflare.com did not hand out a tunnel, e.g. "failed to
        // parse quick Tunnel ID" or "Error unmarshaling QuickTunnel response".
        .quick => if (anyLine(tail, &.{"quick tunnel"}) or anyLine(tail, &.{"quicktunnel"})) return "tunnel.reason.no_address",
        .pinggy => {
            if (anyLine(tail, &.{ "kex_exchange_identification", "connection closed by", "connection reset" })) return "tunnel.reason.pinggy_closed";
            if (anyLine(tail, &.{ "permission denied", "remote port forwarding failed" })) return "tunnel.reason.pinggy_denied";
        },
        .ngrok => {},
    }
    return null;
}

/// First https://<name><suffix> in a line (Go cloudflaredURLPattern).
pub fn findUrl(line: []const u8, suffix: []const u8) ?[]const u8 {
    var from: usize = 0;
    while (std.mem.indexOfPos(u8, line, from, "https://")) |i| {
        var j = i + "https://".len;
        while (j < line.len and (std.ascii.isAlphanumeric(line[j]) or line[j] == '-' or line[j] == '.')) j += 1;
        const cand = line[i..j];
        if (std.mem.endsWith(u8, cand, suffix) and cand.len > "https://".len + suffix.len) {
            const name = cand["https://".len .. cand.len - suffix.len];
            // Not the service's own pages (www., api.): a tunnel name has dashes.
            if (std.mem.indexOfScalar(u8, name, '.') == null and std.mem.indexOfScalar(u8, name, '-') != null) return cand;
        }
        from = j;
    }
    return null;
}

/// Go pinggyURLPattern: at least two labels before pinggy.(link|online|io|xyz),
/// so banner links like https://dashboard.pinggy.io are not taken.
pub fn findPinggyUrl(line: []const u8) ?[]const u8 {
    var from: usize = 0;
    while (std.mem.indexOfPos(u8, line, from, "https://")) |i| {
        var j = i + "https://".len;
        while (j < line.len and (std.ascii.isAlphanumeric(line[j]) or line[j] == '-' or line[j] == '.')) j += 1;
        const host = line[i + "https://".len .. j];
        for ([_][]const u8{ ".pinggy.link", ".pinggy.online", ".pinggy.io", ".pinggy.xyz" }) |tld| {
            if (std.mem.endsWith(u8, host, tld)) {
                const before = host[0 .. host.len - tld.len];
                if (std.mem.indexOfScalar(u8, before, '.') != null) return line[i..j];
            }
        }
        from = j;
    }
    return null;
}

/// The wait after the `failures`-th failed check in a row: health_retry_ms,
/// then twice that.
pub fn retryDelay(failures: u32) u64 {
    return health_retry_ms << @intCast(@min(failures -| 1, 1));
}

/// Go backoffPolicy (5 s base, 60 s max, equal jitter).
pub fn backoff(attempt: u32, rnd: std.Random) u64 {
    var d: u64 = 5000;
    var i: u32 = 0;
    while (i < attempt and d < 60_000) : (i += 1) d *= 2;
    d = @min(d, 60_000);
    const half = d / 2;
    return half + rnd.uintAtMost(u64, half);
}

pub const named_file = "cloudflare-tunnel.json";

/// The permanent address: cloudflare-tunnel.json next to devspace.toml, or
/// in .devspace\ there (the Go version's place). Null when not set up.
pub fn loadNamed(a: std.mem.Allocator, base_dir: []const u8) !?Named {
    for ([_][]const u8{ "", ".devspace" }) |sub| {
        const p = try std.fs.path.join(a, &.{ base_dir, sub, named_file });
        const data = std.fs.cwd().readFileAlloc(a, p, 64 * 1024) catch |e| switch (e) {
            error.FileNotFound => continue,
            else => return e,
        };
        const text = if (std.mem.startsWith(u8, data, "\xEF\xBB\xBF")) data[3..] else data;
        const v = try std.json.parseFromSliceLeaky(struct { hostname: []const u8 = "", token: []const u8 = "" }, a, text, .{ .ignore_unknown_fields = true });
        if (v.hostname.len == 0 or v.token.len == 0) return null;
        var host = std.mem.trim(u8, v.hostname, " \t");
        for ([_][]const u8{ "https://", "http://" }) |pre| if (std.ascii.startsWithIgnoreCase(host, pre)) {
            host = host[pre.len..];
        };
        if (std.mem.indexOfAny(u8, host, "/?#")) |i| host = host[0..i];
        host = std.mem.trimRight(u8, host, ".");
        if (host.len == 0 or std.ascii.endsWithIgnoreCase(host, ".trycloudflare.com")) return error.InvalidHostname;
        return .{ .hostname = try std.ascii.allocLowerString(a, host), .token = v.token };
    }
    return null;
}

/// Go's roundDelay text: "5s", "1m0s".
pub fn delayText(buf: []u8, ms: u64) []const u8 {
    const total = (ms + 500) / 1000;
    if (total >= 60) return std.fmt.bufPrint(buf, "{d}m{d}s", .{ total / 60, total % 60 }) catch "";
    return std.fmt.bufPrint(buf, "{d}s", .{total}) catch "";
}

/// The console line for an event (Go plainStatus), "" for none.
pub fn describe(a: std.mem.Allocator, ev: Event) []const u8 {
    var nbuf: [3][12]u8 = undefined;
    const attempt = std.fmt.bufPrint(&nbuf[0], "{d}", .{ev.attempt}) catch "";
    const attempts = std.fmt.bufPrint(&nbuf[1], "{d}", .{ev.attempts}) catch "";
    const delay = delayText(&nbuf[2], ev.delay_ms);
    return switch (ev.kind) {
        .starting => if (ev.attempts > 1) i18n.t(a, "tunnel.starting_attempt", &.{ ev.label, attempt, attempts }) else i18n.t(a, "tunnel.starting", &.{ev.label}),
        .attempt_failed => if (ev.attempts > 1) i18n.t(a, "tunnel.attempt_failed", &.{ attempt, ev.reason }) else i18n.t(a, "tunnel.start_failed", &.{ ev.label, ev.reason }),
        .switching => i18n.t(a, "tunnel.switching", &.{ev.label}),
        .connected => i18n.get("tunnel.connected"),
        .waiting => i18n.get("tunnel.waiting"),
        .check_failed => std.fmt.allocPrint(a, "! {s}", .{i18n.t(a, "tunnel.check_failed", &.{"devspace.log"})}) catch "",
        .reconnecting => std.fmt.allocPrint(a, "! {s}", .{i18n.get("tunnel.reconnecting")}) catch "",
        .reconnected => i18n.get("tunnel.reconnected"),
        .exited => std.fmt.allocPrint(a, "! {s}", .{i18n.t(a, if (ev.permanent) "tunnel.exited_same" else "tunnel.exited", &.{delay})}) catch "",
        .all_failed => std.fmt.allocPrint(a, "! {s}", .{i18n.t(a, "tunnel.all_failed", &.{delay})}) catch "",
        .local_only => std.fmt.allocPrint(a, "! {s}", .{i18n.get("tunnel.local_only")}) catch "",
        .named_invalid => std.fmt.allocPrint(a, "! {s}", .{i18n.t(a, "tunnel.named_invalid", &.{ev.reason})}) catch "",
        .dns_delayed => std.fmt.allocPrint(a, "! {s}", .{i18n.get("tunnel.dns_delayed")}) catch "",
        .delayed_ready => i18n.get("tunnel.delayed_ready"),
        .order_empty => std.fmt.allocPrint(a, "! {s}", .{i18n.get("tunnel.order_empty")}) catch "",
        .skipped => std.fmt.allocPrint(a, "! {s}", .{i18n.t(a, "tunnel.skipped", &.{ev.label})}) catch "",
        .unhealthy => std.fmt.allocPrint(a, "! {s}", .{i18n.t(a, "tunnel.unhealthy", &.{ev.reason})}) catch "",
        .network_lost => std.fmt.allocPrint(a, "! {s}", .{i18n.get("tunnel.network_changed")}) catch "",
        .active, .stopped => "",
    };
}

/// Go printTunnelURL, without the /sse lines (DevSpace Zig serves /mcp).
pub fn box(a: std.mem.Allocator, mcp_url: []const u8, changed: bool, permanent: bool) []const u8 {
    var lines: std.ArrayList([]const u8) = .empty;
    if (changed) {
        lines.append(a, i18n.get("tunnel.address_changed")) catch {};
        lines.append(a, "") catch {};
    }
    lines.append(a, i18n.get("tunnel.active")) catch {};
    lines.append(a, mcp_url) catch {};
    if (permanent) lines.append(a, i18n.get("tunnel.permanent")) catch {};
    lines.append(a, "") catch {};
    lines.append(a, i18n.get("tunnel.paste_chatgpt")) catch {};
    lines.append(a, mcp_url) catch {};
    var width: usize = 54;
    for (lines.items) |l| width = @max(width, std.unicode.utf8CountCodepoints(l) catch l.len);
    var out: std.ArrayList(u8) = .empty;
    out.appendSlice(a, "\n╔") catch {};
    for (0..width + 4) |_| out.appendSlice(a, "═") catch {};
    out.appendSlice(a, "╗\n") catch {};
    for (lines.items) |l| {
        out.appendSlice(a, "║  ") catch {};
        out.appendSlice(a, l) catch {};
        const n = std.unicode.utf8CountCodepoints(l) catch l.len;
        for (n..width) |_| out.append(a, ' ') catch {};
        out.appendSlice(a, "  ║\n") catch {};
    }
    out.appendSlice(a, "╚") catch {};
    for (0..width + 4) |_| out.appendSlice(a, "═") catch {};
    out.appendSlice(a, "╝\n") catch {};
    return out.items;
}


test "URL patterns, reasons, backoff, describe" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("https://abc-def-1.trycloudflare.com", findUrl("INF |  https://abc-def-1.trycloudflare.com                    |", ".trycloudflare.com").?);
    try std.testing.expect(findUrl("see https://www.trycloudflare.com/terms", ".trycloudflare.com") == null);
    try std.testing.expectEqualStrings("https://rnxyz-1-2-3-4.a.free.pinggy.link", findPinggyUrl("http://x https://rnxyz-1-2-3-4.a.free.pinggy.link").?);
    try std.testing.expect(findPinggyUrl("visit https://dashboard.pinggy.io") == null);
    i18n.init("en");
    try std.testing.expectEqualStrings("tunnel.reason.no_address", classifyOutput(a, .quick, &.{"ERR failed to unmarshal quick Tunnel: invalid character"}).?);
    try std.testing.expectEqualStrings("tunnel.reason.offline", classifyOutput(a, .quick, &.{"dial tcp: lookup api.trycloudflare.com: no such host"}).?);
    try std.testing.expectEqualStrings("tunnel.reason.pinggy_closed", classifyOutput(a, .pinggy, &.{"kex_exchange_identification: read: Connection reset"}).?);
    try std.testing.expect(classifyOutput(a, .quick, &.{"something odd"}) == null);
    var prng = std.Random.DefaultPrng.init(1);
    for (0..10) |n| {
        const d = backoff(@intCast(n), prng.random());
        try std.testing.expect(d >= 2500 and d <= 60_000);
    }
    var b: [16]u8 = undefined;
    try std.testing.expectEqualStrings("1m0s", delayText(&b, 60_000));
    try std.testing.expectEqualStrings("Starting cloudflared tunnel (attempt 1 of 2)...", describe(a, .{ .kind = .starting, .label = "cloudflared", .attempt = 1, .attempts = 2 }));
    try std.testing.expectEqualStrings("Switching to pinggy.", describe(a, .{ .kind = .switching, .label = "pinggy" }));
    try std.testing.expect(std.mem.indexOf(u8, box(a, "https://x.trycloudflare.com/mcp/s", false, false), "TUNNEL ACTIVE") != null);
}

test "a restart keeps a fixed address: the lines say so" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    i18n.init("en");
    const random = describe(a, .{ .kind = .exited, .delay_ms = 3000 });
    try std.testing.expect(std.mem.indexOf(u8, random, "The address will change") != null);
    const fixed = describe(a, .{ .kind = .exited, .delay_ms = 3000, .permanent = true });
    try std.testing.expect(std.mem.indexOf(u8, fixed, "Restarting in 3s") != null);
    try std.testing.expect(std.mem.indexOf(u8, fixed, "change") == null);
    try std.testing.expect(std.mem.indexOf(u8, fixed, "stays the same") != null);
    try std.testing.expect(std.mem.indexOf(u8, i18n.get("tunnel.address_same"), "nothing to do") != null);
    i18n.init("pl");
    const pl = describe(a, .{ .kind = .exited, .delay_ms = 3000, .permanent = true });
    try std.testing.expect(std.mem.indexOf(u8, pl, "wklej") == null);
    try std.testing.expect(std.mem.indexOf(u8, pl, "3s") != null);
    i18n.init("en");
}

test "failed checks are spread over at least 15 s before a restart" {
    const saved = health_retry_ms;
    defer health_retry_ms = saved;
    health_retry_ms = 5_000;
    // Check 1 fails -> wait 5 s -> check 2 fails -> wait 10 s -> check 3.
    try std.testing.expectEqual(@as(u64, 5_000), retryDelay(1));
    try std.testing.expectEqual(@as(u64, 10_000), retryDelay(2));
    var total: u64 = 0;
    for (1..health_failures) |f| total += retryDelay(@intCast(f));
    try std.testing.expect(total >= 15_000);
}
