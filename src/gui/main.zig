//! devspace-gui.exe - the DevSpace window. Double-click it: it reads
//! devspace.toml next to the exe (the same file as devspace.exe) and starts
//! serving. The window shows the state, the address for ChatGPT (Copy),
//! Start / Stop / Restart and the live log with colour and filters.
//!
//! Options (tests and screenshots; the user never needs them):
//!   --config FILE   another devspace.toml
//!   --no-start      do not start serving on launch
//!   --theme=light|dark|system   --dpi=N   --lang=xx   --size=WxH (96-DPI px)
//!   --demo          sample log lines and a sample tunnel address
//!   --shot=FILE.bmp save a picture of the window, then close
//!   --shot-after=MS when (default 2500)

const std = @import("std");
const core = @import("devspace_core");
const wx = @import("wx.zig");
const tray = @import("tray.zig");
const w = wx.w;
const gdi = @import("ferrumscope/gdi.zig");
const theme = @import("ferrumscope/theme.zig");
const skin = @import("ferrumscope/skin.zig");
const dpi_api = @import("ferrumscope/dpi.zig");
const model = @import("model.zig");
const logview = @import("logview.zig");
const settings = @import("settings.zig");

const config = core.config;
const log = core.log;
const i18n = core.i18n;
const L = wx.L;
const pal = theme.pal;
const gpa = std.heap.page_allocator;

const WM_LOG = wx.WM_APP + 1;
const WM_TUNNEL = wx.WM_APP + 2;
const WM_STARTED = wx.WM_APP + 3;
const WM_STOPPED = wx.WM_APP + 4;
const WM_POWERBROADCAST: u32 = 0x0218;
const WM_JOBS = wx.WM_APP + 5;
/// Another DevSpace asked this one to stop (it takes over).
const WM_TAKEN = wx.WM_APP + 6;
/// The other DevSpace is gone (wParam: watcher generation).
const WM_OTHER_GONE = wx.WM_APP + 7;
const timer_view: usize = 4;
const timer_spin: usize = 5;

const timer_copied: usize = 1;
const timer_shot: usize = 2;
const timer_poll: usize = 3;

/// other: another DevSpace serves this port; viewing: its state is shown here.
const State = enum { stopped, starting, running, stopping, failed, other, viewing };

const Id = enum(u16) { start = 100, stop, restart, copy, show, open_folder, seg_all, seg_tools, seg_conn, seg_err, details, search, tab_overview, tab_settings, job_stop0, job_stop1, job_stop2, help };
const max_jobs_shown = 3;
const n_ids = @typeInfo(Id).@"enum".fields.len;

pub const View = enum { overview, settings };

/// A text shared between threads (guarded by `info_mutex`).
const Buf = struct {
    b: [600]u8 = undefined,
    n: usize = 0,
    fn set(x: *Buf, s: []const u8) void {
        const n = @min(s.len, x.b.len);
        @memcpy(x.b[0..n], s[0..n]);
        x.n = n;
    }
    fn get(x: *const Buf) []const u8 {
        return x.b[0..x.n];
    }
};

/// Written by the service and tunnel threads, read by the window.
var info_mutex: std.Thread.Mutex = .{};
var info: struct {
    local_url: Buf = .{},
    /// Where tunnels forward to (shown next to the local address; 0: none).
    tunnel_port: u16 = 0,
    public_url: Buf = .{},
    public_path: Buf = .{},
    tunnel_text: Buf = .{},
    tunnel_tone: theme.Tone = .muted,
    tunnel_off: bool = false,
} = .{};

const Geo = struct {
    title: w.RECT = undefined,
    pill: w.RECT = undefined,
    card: w.RECT = undefined,
    labels: [4]w.RECT = undefined,
    values: [4]w.RECT = undefined,
    notice: w.RECT = undefined,
    log_label: w.RECT = undefined,
    jobs_label: w.RECT = undefined,
    job_rows: [max_jobs_shown]w.RECT = undefined,
    jobs_more: w.RECT = undefined,
    spinner: w.RECT = .{ .left = 0, .top = 0, .right = 0, .bottom = 0 },
    tabs_left: i32 = 0,
    tabs_right: i32 = 0,
    min_w: i32 = 0,
    min_h: i32 = 0,
};

pub var app: struct {
    inst: ?w.HINSTANCE = null,
    hwnd: ?w.HWND = null,
    dpi: u32 = 96,
    dpi_override: ?u32 = null,
    size_override: ?[2]i32 = null,
    font: ?w.HFONT = null,
    bold: ?w.HFONT = null,
    title: ?w.HFONT = null,
    ctl: [n_ids]?w.HWND = @splat(null),
    settings_page: ?w.HWND = null,
    view: View = .overview,
    theme_forced: bool = false,
    lang_forced: bool = false,
    show_activity: bool = true,
    restart_needed: bool = false,
    running_sig: ?u64 = null,
    settings_scroll: i32 = 0,
    log_view: ?w.HWND = null,
    state: State = .stopped,
    svc: ?*core.service.Service = null,
    started_svc: ?*core.service.Service = null,
    closing: bool = false,
    restart_pending: bool = false,
    problem: Buf = .{},
    theme_mode: theme.Mode = .system,
    show_secret: bool = false,
    cfg_path: []const u8 = "",
    base_dir: []const u8 = "",
    filter: model.Filter = .all,
    details: bool = false,
    demo: bool = false,
    shot: ?[]const u8 = null,
    shot_after_ms: u32 = 2500,
    autostart: bool = true,
    geo: Geo = .{},
    /// X2: started again by the supervisor after a crash.
    after_crash: bool = false,
    /// A crash report not shown yet (path), shown under the card.
    crash_note: Buf = .{},
    /// The other DevSpace on our port (states other/viewing).
    other: core.instance.Info = .{},
    other_token: [64]u8 = undefined,
    other_misses: u8 = 0,
    other_after: u64 = 0,
    /// It went away: the start button says "Uruchom tutaj".
    other_gone: bool = false,
    /// Starting by taking over (shutdown request first).
    taking_over: bool = false,
    taken_over: bool = false,
    /// The port belongs to another program (failed state).
    owner_pid: u32 = 0,
    owner_name: Buf = .{},
    spin: u8 = 0,
    /// Started with Windows (--startup).
    startup: bool = false,
    /// [gui] tray: icon in the notification area; X hides the window there.
    tray_on: bool = false,
    /// "Exit" from the tray menu: really close.
    exiting: bool = false,
    state_dir_main: []const u8 = "",
    /// From the settings the last start used (for the other instance).
    port: u16 = 0,
    host: Buf = .{},
    state_dir: Buf = .{},
    /// Bumped to end the watcher thread of the other instance.
    watch_gen: std.atomic.Value(u32) = .init(0),
} = .{};

/// What the fields show while DevSpace is not running here: from the
/// settings, so the user sees where it will be (greyed).
var preview: struct {
    local: Buf = .{},
    tunnel: Buf = .{},
    /// https://host when the public address is known in advance.
    public_base: Buf = .{},
    path: Buf = .{},
    /// No secret path while a tunnel is set up: anyone with the address gets in.
    no_secret: bool = false,
} = .{};

fn computePreview() void {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    preview = .{};
    var prob: config.Problem = .{};
    var cfg = config.load(gpa, app.cfg_path, app.base_dir, &prob) catch return;
    defer cfg.deinit();
    const host = if (std.mem.eql(u8, cfg.host, "0.0.0.0") or std.mem.eql(u8, cfg.host, "::")) "127.0.0.1" else cfg.host;
    preview.local.set(std.fmt.allocPrint(a, "http://{s}:{d}/mcp  {s}", .{ host, cfg.port, tr("window.after_start") }) catch "");
    preview.path.set(if (cfg.secret_path.len > 0) std.fmt.allocPrint(a, "/mcp/{s}", .{cfg.secret_path}) catch "/mcp" else "/mcp");
    const named = core.tunnel.loadNamed(a, cfg.base_dir) catch null;
    // The first provider that will be tried.
    const Pick = enum { none, named, ngrok, quick, pinggy };
    var pick: Pick = .none;
    if (cfg.tunnel_order) |order| {
        for (order) |o| {
            pick = switch (o) {
                .cloudflare => if (named != null) .named else continue,
                .ngrok => .ngrok,
                .@"cloudflare-quick" => .quick,
                .pinggy => .pinggy,
            };
            break;
        }
    } else pick = switch (cfg.tunnel) {
        .off => .none,
        .ngrok => .ngrok,
        .cloudflare => .named,
        .quick => .quick,
        .pinggy => .pinggy,
        .auto => if (named != null) .named else if (cfg.ngrok_domain.len > 0 or cfg.ngrok_path.len > 0) .ngrok else .quick,
    };
    const name = switch (pick) {
        .none => "",
        .named => tr("settings.prov_named"),
        .ngrok => "ngrok",
        .quick => tr("settings.prov_quick"),
        .pinggy => "pinggy",
    };
    preview.tunnel.set(if (pick == .none) tr("window.tunnel_disabled") else i18n.t(a, "window.tunnel_not_started", &.{name}));
    preview.no_secret = cfg.secret_path.len == 0 and pick != .none;
    switch (pick) {
        .named => if (named) |n| preview.public_base.set(std.fmt.allocPrint(a, "https://{s}", .{n.hostname}) catch ""),
        .ngrok => if (cfg.ngrok_domain.len > 0) preview.public_base.set(std.fmt.allocPrint(a, "https://{s}", .{cfg.ngrok_domain}) catch ""),
        else => {},
    }
}

fn notRunningHere() bool {
    return app.state == .stopped or app.state == .failed;
}

fn otherKindText() []const u8 {
    return tr(if (app.other.kind == .window) "window.kind_window" else "window.kind_console");
}

/// Running background jobs, as last read from the shell (window thread).
const JobRow = struct { id: [6]u8 = undefined, cmd: Buf = .{}, survive: bool = false };
var jobs: [max_jobs_shown]JobRow = @splat(.{});
var jobs_n: usize = 0;
var jobs_more: usize = 0;

/// Reads the running background jobs; relayouts when the count changes.
fn refreshJobs() void {
    var n: usize = 0;
    var more: usize = 0;
    if (app.state == .running) if (app.svc) |svc| {
        var arena = std.heap.ArenaAllocator.init(gpa);
        defer arena.deinit();
        const list = svc.shell.list(arena.allocator()) catch &.{};
        for (list) |j| {
            if (!j.running) continue;
            if (n == max_jobs_shown) {
                more += 1;
                continue;
            }
            @memcpy(jobs[n].id[0..@min(6, j.id.len)], j.id[0..@min(6, j.id.len)]);
            jobs[n].cmd.set(j.command);
            jobs[n].survive = j.survive;
            n += 1;
        }
    };
    const relayout = n != jobs_n or more != jobs_more;
    jobs_n = n;
    jobs_more = more;
    if (relayout) {
        layout();
        if (app.hwnd) |h| _ = wx.RedrawWindow(h, null, null, 0x0001 | 0x0080);
    } else if (n > 0) {
        if (app.hwnd) |h| _ = w.InvalidateRect(h, null, 0);
    }
}

/// Called by the shell from any thread when a job starts or ends.
fn onJobsChanged() void {
    _ = wx.PostMessageW(app.hwnd, WM_JOBS, 0, 0);
}

fn stopJob(i: usize) void {
    if (i >= jobs_n) return;
    const svc = app.svc orelse return;
    _ = svc.shell.stop(&jobs[i].id); // bounded: kills the job's process tree, does not wait for output
    refreshJobs();
}

var ring: model.Ring = undefined;
var log_posted = std.atomic.Value(bool).init(false);

fn ctl(id: Id) ?w.HWND {
    return app.ctl[@intFromEnum(id) - 100];
}

fn px(v: i32) i32 {
    return @divTrunc(v * @as(i32, @intCast(app.dpi)) + 48, 96);
}

fn tr(key: []const u8) []const u8 {
    return i18n.get(key);
}

// ------------------------------------------------------------------ log sink

fn levelOf(l: log.Level) model.Level {
    return switch (l) {
        .status => .status,
        .err => .err,
        .detail => .detail,
        .raw => .raw,
        .activity => .activity,
    };
}

var labels: model.Labels = undefined;

fn makeLabels() model.Labels {
    const exit = tr("activity.exit");
    const cut = std.mem.indexOf(u8, exit, "%s") orelse exit.len;
    return .{ .ok = tr("activity.ok"), .err = tr("activity.error"), .exit_prefix = exit[0..cut], .timeout = tr("activity.timeout") };
}

/// Called on any thread; the window repaints once per burst.
fn sink(_: *anyopaque, level: log.Level, line: []const u8) void {
    const st = log.localTime();
    var t: [8]u8 = undefined;
    _ = std.fmt.bufPrint(&t, "{d:0>2}:{d:0>2}:{d:0>2}", .{ st.wHour, st.wMinute, st.wSecond }) catch {};
    if (level == .activity and !app.show_activity) return;
    ring.push(t, model.classify(levelOf(level), line, labels), line);
    if (!log_posted.swap(true, .acq_rel)) _ = wx.PostMessageW(app.hwnd, WM_LOG, 0, 0);
}

// ------------------------------------------------------------------ service

fn onTunnel(_: ?*anyopaque, ev: core.tunnel.Event) void {
    var mem: [16 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&mem);
    const a = fba.allocator();
    if (ev.kind == .active) {
        info_mutex.lock();
        info.public_url.set(ev.url);
        info.tunnel_text.set(i18n.t(a, "window.tunnel_active", &.{if (ev.label.len > 0) ev.label else @tagName(ev.provider)}));
        info.tunnel_tone = .good;
        const path = a.dupe(u8, info.public_path.get()) catch "";
        info_mutex.unlock();
        log.detail("public address: {s}{s}", .{ ev.url, path });
        log.status("{s}", .{i18n.t(a, "window.tunnel_ready", &.{ev.url})});
        // After a restart: does the AI app need the new address?
        if (ev.same) log.status("{s}", .{i18n.get("tunnel.address_same")});
        if (ev.changed) log.status("! {s}", .{i18n.get("tunnel.address_changed")});
    } else {
        const line = core.tunnel.describe(a, ev);
        info_mutex.lock();
        switch (ev.kind) {
            .reconnecting, .exited, .all_failed, .local_only, .stopped, .unhealthy, .network_lost, .order_empty => info.public_url.n = 0,
            else => {},
        }
        if (line.len > 0) {
            info.tunnel_text.set(line);
            info.tunnel_tone = switch (ev.kind) {
                .attempt_failed, .check_failed, .reconnecting, .exited, .named_invalid, .dns_delayed, .skipped, .unhealthy, .network_lost => .warn,
                .all_failed, .local_only, .order_empty => .bad,
                .reconnected, .delayed_ready, .connected => .good,
                else => .text,
            };
        }
        info_mutex.unlock();
        if (line.len > 0) log.status("{s}", .{line});
    }
    _ = wx.PostMessageW(app.hwnd, WM_TUNNEL, 0, 0);
}

fn startWorker() void {
    var ok = false;
    var why_code: usize = 0;
    defer _ = wx.PostMessageW(app.hwnd, WM_STARTED, if (ok) 1 else why_code, 0);
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    _ = config.ensureExists(gpa, app.cfg_path, app.base_dir) catch |e| {
        app.problem.set(std.fmt.allocPrint(arena, "{s}: {s}", .{ app.cfg_path, @errorName(e) }) catch "");
        log.err("{s}", .{app.problem.get()});
        return;
    };
    core.mcp.activity_width = 400; // the window shortens to its own width
    var attempt: u32 = 0;
    const svc = while (true) : (attempt += 1) {
    var prob: config.Problem = .{};
    const cfg = config.load(gpa, app.cfg_path, app.base_dir, &prob) catch |e| {
        const why = if (e == error.InvalidConfig) (prob.format(arena) catch "?") else @errorName(e);
        app.problem.set(std.fmt.allocPrint(arena, "{s} {s}", .{ tr("console.config_problem"), why }) catch "");
        log.err("{s}", .{app.problem.get()});
        return;
    };
    app.port = cfg.port;
    app.host.set(cfg.host);
    app.state_dir.set(cfg.state_dir);
    if (app.taking_over and attempt == 0) {
        // "Przejmij": ask the other DevSpace to stop cleanly, wait for the port.
        log.status("{s}", .{tr("window.taking_over")});
        if (!core.instance.shutdown(arena, cfg.host, cfg.port, app.other.token)) log.detail("take over: the other DevSpace did not accept the request", .{});
        var waited: u32 = 0;
        while (waited < 15_000 and core.instance.probe(arena, cfg.host, cfg.port) != null) : (waited += 250) std.Thread.sleep(250 * std.time.ns_per_ms);
    }
    var sprob: core.service.StartProblem = .{};
    break core.service.Service.start(gpa, cfg, &sprob) catch |e| {
        // Taking over: the other one may still hold the port for a moment.
        if (app.taking_over and sprob.other != null and attempt < 20) {
            std.Thread.sleep(250 * std.time.ns_per_ms);
            continue;
        }
        if (sprob.other) |o| {
            // Not an error: another DevSpace serves this port (C4).
            app.other = o;
            const n = @min(o.token.len, app.other_token.len);
            @memcpy(app.other_token[0..n], o.token[0..n]);
            app.other.token = app.other_token[0..n];
            why_code = 2;
            log.status("{s}", .{sprob.message});
            return;
        }
        app.owner_pid = sprob.owner_pid;
        app.owner_name.set(sprob.owner_name);
        const why = if (e == error.StartFailed) sprob.message else @errorName(e);
        app.problem.set(i18n.t(arena, "console.not_started", &.{why}));
        log.err("{s}", .{app.problem.get()});
        return;
    };
    };
    info_mutex.lock();
    info.local_url.set(svc.localUrl(arena) catch "");
    info.tunnel_port = if (svc.cfg.tunnel == .off) 0 else svc.server.tunnelPort();
    info.public_path.set(svc.publicPath(arena) catch "/mcp");
    info.public_url.n = 0;
    info.tunnel_text.n = 0;
    info.tunnel_off = svc.cfg.tunnel == .off;
    if (info.tunnel_off) {
        info.tunnel_text.set(tr("tunnel.off"));
        info.tunnel_tone = .muted;
    }
    info_mutex.unlock();
    log.status("{s}", .{tr("console.ready")});
    app.running_sig = settings.signature(&svc.cfg);
    svc.shell.on_change = onJobsChanged;
    app.started_svc = svc;
    ok = true;
    if (!app.demo) svc.startTunnel(.{ .func = onTunnel }) catch |e| log.err("tunnel: {s}", .{@errorName(e)});
}

fn stopWorker(svc: *core.service.Service) void {
    log.status("{s}", .{tr("console.stopping")});
    svc.stop();
    log.status("{s}", .{tr("console.stopped")});
    _ = wx.PostMessageW(app.hwnd, WM_STOPPED, 0, 0);
}

fn startService() void {
    if (app.state == .starting or app.state == .running or app.state == .stopping) return;
    app.problem.n = 0;
    app.owner_pid = 0;
    _ = app.watch_gen.fetchAdd(1, .acq_rel); // the watcher of another instance ends
    clearInfo();
    setState(.starting);
    const t = std.Thread.spawn(.{}, startWorker, .{}) catch {
        setState(.failed);
        return;
    };
    t.detach();
}

fn stopService() void {
    const svc = app.svc orelse return;
    app.svc = null;
    setState(.stopping);
    info_mutex.lock();
    info.public_url.n = 0;
    info_mutex.unlock();
    const t = std.Thread.spawn(.{}, stopWorker, .{svc}) catch {
        svc.stop();
        _ = wx.PostMessageW(app.hwnd, WM_STOPPED, 0, 0);
        return;
    };
    t.detach();
}

fn clearInfo() void {
    info_mutex.lock();
    defer info_mutex.unlock();
    info.public_url.n = 0;
    info.tunnel_text.n = 0;
    info.local_url.n = 0;
    info.tunnel_port = 0;
}

// ------------------------------------------------- another DevSpace (C4)

/// Another DevSpace serves our port: show it calmly and keep its state
/// current (and its log lines while viewing).
fn showOther(s: State) void {
    if (s == .other) app.other_gone = false;
    setState(s);
    const gen = app.watch_gen.fetchAdd(1, .acq_rel) + 1;
    const t = std.Thread.spawn(.{}, otherWatcher, .{gen}) catch return;
    t.detach();
}

/// Read by the window thread under info_mutex.
var other_lock: std.Thread.Mutex = .{};

fn otherWatcher(gen: u32) void {
    var misses: u8 = 0;
    var after: u64 = 0;
    var was_viewing = false;
    while (app.watch_gen.load(.acquire) == gen) {
        var arena_state = std.heap.ArenaAllocator.init(gpa);
        defer arena_state.deinit();
        const a = arena_state.allocator();
        const host = dupeA(a, app.host.get());
        const port = app.port;
        if (core.instance.probe(a, host, port)) |o| {
            misses = 0;
            var tok: []const u8 = "";
            if (core.instance.read(a, app.state_dir.get())) |f| if (f.pid == o.pid) {
                tok = f.token;
            };
            other_lock.lock();
            app.other.pid = o.pid;
            app.other.kind = o.kind;
            const n = @min(tok.len, app.other_token.len);
            @memcpy(app.other_token[0..n], tok[0..n]);
            app.other.token = app.other_token[0..n];
            other_lock.unlock();
            const viewing = app.state == .viewing;
            if (viewing and !was_viewing) after = 0; // show its recent lines once
            was_viewing = viewing;
            if (tok.len > 0) if (core.instance.status(a, host, port, tok, if (viewing) after else std.math.maxInt(u62))) |st| {
                info_mutex.lock();
                const at = std.mem.indexOf(u8, st.public_url, "/mcp") orelse st.public_url.len;
                info.public_url.set(st.public_url[0..at]);
                info.public_path.set(if (at < st.public_url.len) st.public_url[at..] else "/mcp");
                info.tunnel_text.set(st.tunnel);
                info.tunnel_tone = std.meta.stringToEnum(theme.Tone, st.tunnel_tone) orelse .text;
                info.local_url.set(st.local_url);
                info.tunnel_port = 0;
                info.tunnel_off = st.tunnel_off;
                info_mutex.unlock();
                if (viewing) {
                    for (st.lines) |l| {
                        var tb: [8]u8 = undefined;
                        const lt = log.localTime();
                        _ = std.fmt.bufPrint(&tb, "{d:0>2}:{d:0>2}:{d:0>2}", .{ lt.wHour, lt.wMinute, lt.wSecond }) catch {};
                        const lvl = std.meta.stringToEnum(log.Level, l.level) orelse .status;
                        if (lvl == .activity and !app.show_activity) continue;
                        ring.push(tb, model.classify(levelOf(lvl), l.text, labels), l.text);
                    }
                    if (st.lines.len > 0 and !log_posted.swap(true, .acq_rel)) _ = wx.PostMessageW(app.hwnd, WM_LOG, 0, 0);
                    after = st.next -| 1;
                }
            };
            _ = wx.PostMessageW(app.hwnd, WM_TUNNEL, 0, 0);
        } else {
            misses += 1;
            if (misses >= 3) {
                if (app.watch_gen.load(.acquire) == gen) _ = wx.PostMessageW(app.hwnd, WM_OTHER_GONE, gen, 0);
                return;
            }
        }
        std.Thread.sleep(1000 * std.time.ns_per_ms);
    }
}

/// The window opened without starting: is another DevSpace on our port?
fn detectOther() void {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const o = core.instance.probe(a, app.host.get(), app.port) orelse return;
    app.other = .{ .pid = o.pid, .kind = o.kind, .port = app.port };
    _ = wx.PostMessageW(app.hwnd, WM_STARTED, 2, 0);
}

fn dupeA(a: std.mem.Allocator, s: []const u8) []const u8 {
    return a.dupe(u8, s) catch "";
}

fn onShutdownRequest() void {
    _ = wx.PostMessageW(app.hwnd, WM_TAKEN, 0, 0);
}

// ------------------------------------------------------------------ demo

fn demoLine(comptime fmt: []const u8, args: anytype) void {
    var b: [512]u8 = undefined;
    log.activity(std.fmt.bufPrint(&b, fmt, args) catch return);
}

fn demo() void {
    // Sample data for screenshots (--demo): neutral paths, the window's language.
    var buf: [512]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buf);
    const a = fba.allocator();
    const ok = tr("activity.ok");
    demoLine("open_default_workspace  C:\\Projects\\my-app  {s}  2 ms", .{ok});
    demoLine("read  C:\\Projects\\my-app\\src\\main.ts  {s}  3 ms", .{ok});
    demoLine("grep  \"function render\"  C:\\Projects\\my-app\\src  {s}  14 ms", .{ok});
    demoLine("bash  npm test  {s}  3.2 s", .{i18n.t(a, "activity.exit", &.{"1"})});
    demoLine("edit  C:\\Projects\\my-app\\src\\main.ts  {s}: edit 1: oldText not found in file  1 ms", .{tr("activity.error")});
    demoLine("edit  C:\\Projects\\my-app\\src\\main.ts  {s}  2 ms", .{ok});
    demoLine("bash  npm test  {s}  2.9 s", .{i18n.t(a, "activity.exit", &.{"0"})});
    demoLine("write  C:\\Projects\\my-app\\docs\\notes.md  {s}  6 ms", .{ok});
    log.detail("server listening on 127.0.0.1:{d}", .{app.port});
    onTunnel(null, .{ .kind = .active, .provider = .ngrok, .label = "ngrok", .url = "https://example-name.ngrok-free.app" });
}

// ------------------------------------------------------------------ fonts

fn baseFont() w.LOGFONTW {
    var ncm: w.NONCLIENTMETRICSW = .{};
    if (dpi_api.nonClientMetrics(&ncm, app.dpi)) return ncm.lfMessageFont;
    var lf: w.LOGFONTW = .{ .lfHeight = -@as(i32, @intCast((9 * app.dpi + 36) / 72)), .lfWeight = w.FW_NORMAL };
    const face = L("Segoe UI");
    @memcpy(lf.lfFaceName[0..face.len], face);
    return lf;
}

fn makeFonts() void {
    const old = [_]?w.HFONT{ app.font, app.bold, app.title };
    var lf = baseFont();
    lf.lfQuality = w.CLEARTYPE_QUALITY;
    app.font = w.CreateFontIndirectW(&lf);
    var lb = lf;
    lb.lfWeight = w.FW_SEMIBOLD;
    app.bold = w.CreateFontIndirectW(&lb);
    var lt = lb;
    lt.lfHeight = @divTrunc(lf.lfHeight * 3, 2);
    app.title = w.CreateFontIndirectW(&lt);
    for (app.ctl) |h| if (h) |hh| {
        _ = w.SendMessageW(hh, w.WM_SETFONT, @intFromPtr(app.font), 0);
        skin.setBoldFont(hh, app.bold);
    };
    logview.setFonts(app.font, app.bold, app.dpi);
    if (app.settings_page != null) settings.setFonts();
    for (old) |f| if (f) |ff| {
        _ = w.DeleteObject(ff);
    };
}

// ------------------------------------------------------------------ theme

fn applyTheme() void {
    theme.apply(app.theme_mode);
    const hwnd = app.hwnd orelse return;
    const on: u32 = @intFromBool(theme.is_dark);
    if (wx.DwmSetWindowAttribute(hwnd, 20, &on, 4) != 0) _ = wx.DwmSetWindowAttribute(hwnd, 19, &on, 4);
    skin.applyTree(hwnd);
    logview.themeChanged();
    settings.themeChanged();
    _ = wx.RedrawWindow(hwnd, null, null, 0x0001 | 0x0004 | 0x0080 | 0x0400);
}

// ------------------------------------------------------------------ live settings

pub fn setThemeMode(mode: theme.Mode) void {
    if (mode == app.theme_mode and app.hwnd != null and theme.is_dark == (mode == .dark or (mode == .system and theme.systemDark()))) return;
    app.theme_mode = mode;
    applyTheme();
}

pub fn setActivity(on: bool) void {
    app.show_activity = on;
}

/// Switches the window's language at once (no restart).
pub fn setLanguage(code: []const u8) void {
    var cur: [8]u8 = undefined;
    const before = std.fmt.bufPrint(&cur, "{s}", .{i18n.activeLang()}) catch "";
    i18n.init(code);
    if (std.mem.eql(u8, before, i18n.activeLang())) return;
    retext();
}

fn retext() void {
    const pairs = [_]struct { Id, []const u8 }{
        .{ .start, "window.start" },                 .{ .stop, "window.stop" },               .{ .restart, "window.restart" },
        .{ .copy, "window.copy" },                   .{ .open_folder, "window.open_folder" }, .{ .seg_all, "window.filter_all" },
        .{ .seg_tools, "window.filter_tools" },      .{ .seg_conn, "window.filter_connection" }, .{ .seg_err, "window.filter_errors" },
        .{ .details, "window.details" },             .{ .tab_overview, "settings.tab_overview" }, .{ .tab_settings, "settings.tab_settings" },
        .{ .job_stop0, "window.job_stop" },          .{ .job_stop1, "window.job_stop" },      .{ .job_stop2, "window.job_stop" },
        .{ .help, "window.how_connect" },
    };
    for (pairs) |p| setText(p[0], tr(p[1]));
    computePreview();
    syncButtons();
    syncAddressButtons();
    var cue: [64]u16 = undefined;
    if (ctl(.search)) |h| _ = w.SendMessageW(h, wx.EM_SETCUEBANNER, 1, @bitCast(@intFromPtr(wx.utf16z(&cue, tr("window.search")).ptr)));
    labels = makeLabels();
    logview.setTexts(labels, logTexts());
    if (app.settings_page != null) settings.retext();
    layout();
    if (app.hwnd) |h| _ = wx.RedrawWindow(h, null, null, 0x0001 | 0x0080);
}

fn logTexts() logview.Texts {
    return .{
        .empty = tr("window.log_empty"),
        .empty_filtered = tr("window.log_empty_filtered"),
        .copy = tr("window.copy_rows"),
        .copy_all = tr("window.copy_all"),
        .copy_hint = tr("window.log_copy_hint"),
    };
}

/// Saved settings differ from what the running server uses?
pub fn updateRestartNeeded() void {
    computePreview(); // the greyed fields follow the saved settings
    if (notRunningHere()) syncAddressButtons();
    const was = app.restart_needed;
    app.restart_needed = if (app.svc != null and app.running_sig != null) (if (settings.fileSignature()) |sig| sig != app.running_sig.? else false) else false;
    if (was != app.restart_needed) {
        if (app.settings_page != null) settings.layout();
        if (app.settings_page) |sp| _ = w.InvalidateRect(sp, null, 0);
        layout();
        if (app.hwnd) |h| _ = wx.RedrawWindow(h, null, null, 0x0001 | 0x0080);
    }
}

pub fn restartService() void {
    if (app.state != .running) return startService();
    app.restart_pending = true;
    stopService();
}

fn showView(v: View) void {
    app.view = v;
    _ = w.SendMessageW(ctl(.tab_overview).?, wx.BM_SETCHECK, @intFromBool(v == .overview), 0);
    _ = w.SendMessageW(ctl(.tab_settings).?, wx.BM_SETCHECK, @intFromBool(v == .settings), 0);
    const show: i32 = if (v == .overview) w.SW_SHOW else w.SW_HIDE;
    for ([_]Id{ .start, .stop, .restart, .copy, .show, .open_folder, .help, .seg_all, .seg_tools, .seg_conn, .seg_err, .details, .search }) |id| if (ctl(id)) |h| {
        _ = w.ShowWindow(h, show);
    };
    if (v == .settings) for (0..max_jobs_shown) |i| if (ctl(@enumFromInt(@intFromEnum(Id.job_stop0) + i))) |h| {
        _ = w.ShowWindow(h, w.SW_HIDE);
    };
    if (app.log_view) |h| _ = w.ShowWindow(h, show);
    if (app.settings_page) |h| _ = w.ShowWindow(h, if (v == .settings) w.SW_SHOW else w.SW_HIDE);
    layout();
    if (app.hwnd) |h| _ = wx.RedrawWindow(h, null, null, 0x0001 | 0x0004 | 0x0080);
}

// ------------------------------------------------------------------ controls

fn makeButton(id: Id, text_key: []const u8, style: u32) void {
    var b: [128]u16 = undefined;
    const h = w.CreateWindowExW(0, L("BUTTON"), wx.utf16z(&b, tr(text_key)).ptr, w.WS_CHILD | w.WS_VISIBLE | w.WS_TABSTOP | style, 0, 0, 10, 10, app.hwnd, @ptrFromInt(@intFromEnum(id)), app.inst, null);
    app.ctl[@intFromEnum(id) - 100] = h;
}

fn setText(id: Id, text: []const u8) void {
    var b: [128]u16 = undefined;
    if (ctl(id)) |h| _ = w.SetWindowTextW(h, wx.utf16z(&b, text).ptr);
}

fn createControls() void {
    makeButton(.start, "window.start", w.BS_PUSHBUTTON);
    makeButton(.stop, "window.stop", w.BS_PUSHBUTTON);
    makeButton(.restart, "window.restart", w.BS_PUSHBUTTON);
    makeButton(.copy, "window.copy", w.BS_PUSHBUTTON);
    makeButton(.show, "window.show", w.BS_PUSHBUTTON);
    makeButton(.open_folder, "window.open_folder", w.BS_PUSHBUTTON);
    makeButton(.help, "window.how_connect", w.BS_PUSHBUTTON);
    makeButton(.seg_all, "window.filter_all", wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE | wx.WS_GROUP);
    makeButton(.seg_tools, "window.filter_tools", wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE);
    makeButton(.seg_conn, "window.filter_connection", wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE);
    makeButton(.seg_err, "window.filter_errors", wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE);
    makeButton(.details, "window.details", w.BS_AUTOCHECKBOX | wx.WS_GROUP);
    makeButton(.tab_overview, "settings.tab_overview", wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE | wx.WS_GROUP);
    makeButton(.tab_settings, "settings.tab_settings", wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE);
    for (0..max_jobs_shown) |i| {
        const id: Id = @enumFromInt(@intFromEnum(Id.job_stop0) + i);
        makeButton(id, "window.job_stop", w.BS_PUSHBUTTON);
        if (ctl(id)) |h| _ = w.ShowWindow(h, w.SW_HIDE);
    }
    skin.setEdge(ctl(.tab_overview), .first);
    skin.setEdge(ctl(.tab_settings), .last);
    _ = w.SendMessageW(ctl(.tab_overview).?, wx.BM_SETCHECK, 1, 0);
    skin.setEdge(ctl(.seg_all), .first);
    skin.setEdge(ctl(.seg_tools), .middle);
    skin.setEdge(ctl(.seg_conn), .middle);
    skin.setEdge(ctl(.seg_err), .last);
    skin.setRole(ctl(.copy), .primary);
    skin.setRole(ctl(.show), .secondary);
    skin.setRole(ctl(.open_folder), .link);
    skin.setRole(ctl(.help), .link);
    for ([_]Id{ .copy, .show, .open_folder, .help }) |id| skin.setOnCard(ctl(id));
    _ = w.SendMessageW(ctl(.seg_all).?, wx.BM_SETCHECK, 1, 0);
    const search = w.CreateWindowExW(w.WS_EX_CLIENTEDGE, L("EDIT"), null, w.WS_CHILD | w.WS_VISIBLE | w.WS_TABSTOP | w.ES_AUTOHSCROLL, 0, 0, 10, 10, app.hwnd, @ptrFromInt(@intFromEnum(Id.search)), app.inst, null);
    app.ctl[@intFromEnum(Id.search) - 100] = search;
    var cue: [64]u16 = undefined;
    if (search) |s| _ = w.SendMessageW(s, wx.EM_SETCUEBANNER, 1, @bitCast(@intFromPtr(wx.utf16z(&cue, tr("window.search")).ptr)));
    app.log_view = logview.create(app.hwnd.?, app.inst, &ring, labels, logTexts());
    app.settings_page = settings.create(app.hwnd.?);
}

fn enable(id: Id, on: bool) void {
    if (ctl(id)) |h| _ = w.EnableWindow(h, @intFromBool(on));
}

fn setState(s: State) void {
    app.state = s;
    syncButtons();
    if (app.hwnd) |h| {
        if (s == .starting or s == .stopping) {
            _ = w.SetTimer(h, timer_spin, 110, null);
        } else _ = w.KillTimer(h, timer_spin);
    }
    syncAddressButtons();
    updateTray();
    layout();
    if (app.hwnd) |h| _ = wx.RedrawWindow(h, null, null, 0x0001 | 0x0080);
}

/// The two button places under the card, by state: what each shows.
fn slots() [2]?Id {
    return switch (app.state) {
        .stopped, .starting => .{ .start, null },
        .failed => .{ .start, if (app.owner_pid != 0) .stop else null },
        .running => .{ .stop, .restart },
        .stopping => .{ .stop, null },
        .other => .{ .start, .stop },
        .viewing => .{ .start, null },
    };
}

/// Texts, styles and enabled state of Start / Stop / Restart.
fn syncButtons() void {
    const has_token = app.other.token.len > 0;
    switch (app.state) {
        .stopped, .failed => {
            setText(.start, tr(if (app.other_gone) "window.run_here" else "window.start"));
            enable(.start, true);
            setText(.stop, tr("window.change_port"));
            enable(.stop, true);
        },
        .starting => {
            setText(.start, tr("window.starting_btn"));
            enable(.start, false);
        },
        .running => {
            setText(.stop, tr("window.stop"));
            enable(.stop, true);
            enable(.restart, true);
        },
        .stopping => {
            setText(.stop, tr("window.stopping_btn"));
            enable(.stop, false);
        },
        .other, .viewing => {
            setText(.start, tr("window.take_over"));
            enable(.start, has_token);
            setText(.stop, tr("window.view_only"));
            enable(.stop, has_token);
        },
    }
    skin.setRole(ctl(.start), .primary);
    skin.setRole(ctl(.stop), .secondary);
    skin.setRole(ctl(.restart), .secondary);
}

fn syncAddressButtons() void {
    info_mutex.lock();
    var has_url = info.public_url.n > 0;
    var has_secret = !std.mem.eql(u8, info.public_path.get(), "/mcp") and info.public_path.n > 0;
    info_mutex.unlock();
    if (!has_url and notRunningHere() and preview.public_base.n > 0) {
        // Known in advance (named Cloudflare, ngrok domain): copy it already.
        has_url = true;
        has_secret = !std.mem.eql(u8, preview.path.get(), "/mcp");
    }
    enable(.copy, has_url);
    enable(.show, has_url and has_secret);
    setText(.show, tr(if (app.show_secret) "window.hide" else "window.show"));
}

fn readFilter() void {
    var b: [256]u16 = undefined;
    var q: [512]u8 = undefined;
    var qn: usize = 0;
    if (ctl(.search)) |h| {
        const n: usize = @intCast(@max(0, w.GetWindowTextW(h, &b, b.len)));
        qn = std.unicode.utf16LeToUtf8(&q, b[0..n]) catch 0;
    }
    app.details = w.SendMessageW(ctl(.details).?, w.BM_GETCHECK, 0, 0) == w.BST_CHECKED;
    logview.setFilter(app.filter, app.details, std.mem.trim(u8, q[0..qn], " "));
}

// ------------------------------------------------------------------ texts shown

// ------------------------------------------------------------------ icons and tray

extern "user32" fn IsIconic(w.HWND) callconv(.winapi) w.BOOL;
extern "user32" fn GetSystemMetricsForDpi(i32, u32) callconv(.winapi) i32;
extern "user32" fn DestroyIcon(?w.HICON) callconv(.winapi) w.BOOL;
var win_icons: [2]?w.HICON = .{ null, null };

/// Title-bar and Alt+Tab icons at the window's DPI (crisp at 150 %).
fn setWindowIcons() void {
    const hwnd = app.hwnd orelse return;
    const small = GetSystemMetricsForDpi(49, app.dpi); // SM_CXSMICON
    const big = GetSystemMetricsForDpi(11, app.dpi); // SM_CXICON
    const ns = w.LoadImageW(app.inst, w.app_icon_id, w.IMAGE_ICON, if (small > 0) small else px(16), if (small > 0) small else px(16), 0);
    const nb = w.LoadImageW(app.inst, w.app_icon_id, w.IMAGE_ICON, if (big > 0) big else px(32), if (big > 0) big else px(32), 0);
    _ = w.SendMessageW(hwnd, 0x0080, 0, @bitCast(@intFromPtr(ns))); // WM_SETICON, ICON_SMALL
    _ = w.SendMessageW(hwnd, 0x0080, 1, @bitCast(@intFromPtr(nb))); // ICON_BIG
    for (win_icons) |old| if (old) |o| {
        _ = DestroyIcon(o);
    };
    win_icons = .{ ns, nb };
}

/// Colour and tooltip of the tray icon follow the state and the tunnel.
fn updateTray() void {
    if (app.hwnd == null) return;
    info_mutex.lock();
    const tone = info.tunnel_tone;
    const has_tunnel_text = info.tunnel_text.n > 0;
    var ub: [700]u8 = undefined;
    const addr = if (info.public_url.n > 0)
        std.fmt.bufPrint(&ub, "{s}{s}", .{ info.public_url.get(), if (std.mem.startsWith(u8, info.public_path.get(), "/mcp/")) "/mcp/••••" else info.public_path.get() }) catch ""
    else
        dupe(&ub, info.local_url.get());
    info_mutex.unlock();
    const look: tray.Look = switch (app.state) {
        .running, .viewing, .other => if (!has_tunnel_text or tone == .good or tone == .muted or tone == .text) .running else if (tone == .bad) .err else .connecting,
        .starting, .stopping => .connecting,
        .failed => .err,
        .stopped => .plain,
    };
    var tb: [800]u8 = undefined;
    const st = stateText();
    const text = if (addr.len > 0) std.fmt.bufPrint(&tb, "DevSpace: {s}\n{s}", .{ st.text, addr }) catch "DevSpace" else std.fmt.bufPrint(&tb, "DevSpace: {s}", .{st.text}) catch "DevSpace";
    tray.update(app.inst, look, text, px(16));
}

fn showFromTray() void {
    const h = app.hwnd orelse return;
    _ = w.ShowWindow(h, if (IsIconic(h) != 0) 9 else w.SW_SHOW); // SW_RESTORE
    _ = wx.SetForegroundWindow(h);
}

/// Once: a balloon saying the window went to the notification area.
fn trayNoteOnce() void {
    var pb: [std.fs.max_path_bytes]u8 = undefined;
    const p = std.fmt.bufPrint(&pb, "{s}\\tray-note-shown", .{app.state_dir_main}) catch return;
    if (std.fs.cwd().access(p, .{})) |_| return else |_| {}
    tray.balloon(tr("tray.balloon_title"), tr("tray.balloon"));
    std.fs.cwd().writeFile(.{ .sub_path = p, .data = "1\n" }) catch {};
}

pub fn setTray(on: bool) void {
    app.tray_on = on;
    if (app.hwnd) |h| tray.set(h, app.inst, on, px(16));
    updateTray();
}

fn stateText() struct { text: []const u8, tone: theme.Tone } {
    return switch (app.state) {
        .stopped => .{ .text = tr("window.state_stopped"), .tone = .muted },
        .starting => .{ .text = tr("window.state_starting"), .tone = .warn },
        .running => .{ .text = tr("window.state_running"), .tone = .good },
        .stopping => .{ .text = tr("window.state_stopping"), .tone = .warn },
        .failed => .{ .text = tr("window.state_failed"), .tone = .bad },
        .other => .{ .text = tr("window.state_other"), .tone = .good },
        .viewing => .{ .text = tr("window.state_viewing"), .tone = .good },
    };
}

/// The address row: the public address with the secret part hidden unless
/// "Show" is on, or why there is none.
fn publicText(buf: []u8) struct { text: []const u8, tone: theme.Tone } {
    info_mutex.lock();
    defer info_mutex.unlock();
    if (info.public_url.n > 0) {
        const path = info.public_path.get();
        const secret = std.mem.startsWith(u8, path, "/mcp/");
        if (app.show_secret or !secret) return .{ .text = std.fmt.bufPrint(buf, "{s}{s}", .{ info.public_url.get(), path }) catch "", .tone = .text };
        return .{ .text = std.fmt.bufPrint(buf, "{s}/mcp/••••••••", .{info.public_url.get()}) catch "", .tone = .text };
    }
    if (notRunningHere()) {
        if (preview.public_base.n > 0) {
            const path = preview.path.get();
            const shown = if (app.show_secret or !std.mem.startsWith(u8, path, "/mcp/")) path else "/mcp/••••••••";
            return .{ .text = std.fmt.bufPrint(buf, "{s}{s}  {s}", .{ preview.public_base.get(), shown, tr("window.public_after_start") }) catch "", .tone = .muted };
        }
        return .{ .text = tr(if (preview.tunnel.n > 0 and std.mem.eql(u8, preview.tunnel.get(), tr("window.tunnel_disabled"))) "window.no_tunnel" else "window.public_appears"), .tone = .muted };
    }
    if (app.state == .other or app.state == .viewing) return .{ .text = tr(if (info.tunnel_off) "window.no_tunnel" else if (info.tunnel_text.n > 0) "window.waiting_tunnel" else "window.public_unknown"), .tone = .muted };
    if (info.tunnel_off) return .{ .text = tr("window.no_tunnel"), .tone = .muted };
    return .{ .text = tr("window.waiting_tunnel"), .tone = .muted };
}

fn copyAddress() void {
    var buf: [1300]u8 = undefined;
    info_mutex.lock();
    const known = info.public_url.n > 0;
    const pre = !known and notRunningHere() and preview.public_base.n > 0;
    const s = if (pre)
        std.fmt.bufPrint(&buf, "{s}{s}", .{ preview.public_base.get(), preview.path.get() }) catch ""
    else
        std.fmt.bufPrint(&buf, "{s}{s}", .{ info.public_url.get(), info.public_path.get() }) catch "";
    const ok = known or pre;
    info_mutex.unlock();
    if (!ok) return;
    if (wx.copyText(app.hwnd, s)) {
        setText(.copy, tr("window.copied"));
        _ = w.SetTimer(app.hwnd, timer_copied, 1500, null);
    }
}

// ------------------------------------------------------------------ layout

const row_keys = [_][]const u8{ "window.public", "window.tunnel", "window.local", "window.settings" };

fn ctlHeight(dc: wx.HDC) i32 {
    return wx.textHeight(dc) + px(12);
}

fn buttonWidth(dc: wx.HDC, key: []const u8) i32 {
    return wx.textWidth8(dc, tr(key)) + px(28);
}

fn place(id: Id, x: i32, y: i32, cw: i32, ch: i32) void {
    if (ctl(id)) |h| _ = w.MoveWindow(h, x, y, cw, ch, 1);
}

fn layout() void {
    const hwnd = app.hwnd orelse return;
    var rc: w.RECT = undefined;
    _ = w.GetClientRect(hwnd, &rc);
    const dc = wx.GetDC(hwnd);
    defer _ = wx.ReleaseDC(hwnd, dc);
    const old = wx.SelectObject(dc, app.font);
    defer _ = wx.SelectObject(dc, old);
    const g = &app.geo;
    const m = px(16);
    const th = wx.textHeight(dc);
    const ch = ctlHeight(dc);
    const W = rc.right;

    // Title row.
    _ = wx.SelectObject(dc, app.title);
    const title_h = wx.textHeight(dc);
    _ = wx.SelectObject(dc, app.font);
    var y = m;
    g.title = .{ .left = m, .top = y, .right = W - m, .bottom = y + title_h };
    const st = stateText();
    const pill_w = wx.textWidth8(dc, st.text) + px(10) + px(8) + px(24);
    g.pill = .{ .left = W - m - pill_w, .top = y + @divTrunc(title_h - ch, 2), .right = W - m, .bottom = y + @divTrunc(title_h - ch, 2) + ch };
    // Tabs: after the name and version.
    {
        _ = wx.SelectObject(dc, app.title);
        var tx = m + wx.textWidth8(dc, "DevSpace") + px(10);
        _ = wx.SelectObject(dc, app.font);
        tx += wx.textWidth8(dc, core.mcp.server_version) + px(28);
        g.tabs_left = tx;
        for ([_]Id{ .tab_overview, .tab_settings }, [_][]const u8{ "settings.tab_overview", "settings.tab_settings" }) |id, k| {
            const tw = wx.textWidth8(dc, tr(k)) + px(28);
            place(id, tx, g.pill.top, tw, ch);
            tx += tw;
        }
        g.tabs_right = tx;
    }
    y += title_h + px(12);
    if (app.view == .settings) {
        if (app.settings_page) |sp| _ = w.MoveWindow(sp, m, y, @max(10, W - 2 * m), @max(10, rc.bottom - y - px(4)), 1);
        g.min_w = g.tabs_right + pill_w + px(24) + m;
        g.min_h = y + px(320);
        return;
    }

    // Card with the four rows.
    var label_w: i32 = 0;
    for (row_keys) |k| label_w = @max(label_w, wx.textWidth8(dc, tr(k)));
    const pad = px(12);
    const row_h = ch + px(6);
    g.card = .{ .left = m, .top = y, .right = W - m, .bottom = y + 2 * pad + 4 * row_h };
    const val_l = m + pad + label_w + px(16);
    const copy_w = @max(buttonWidth(dc, "window.copy"), buttonWidth(dc, "window.copied"));
    const show_w = @max(buttonWidth(dc, "window.show"), buttonWidth(dc, "window.hide"));
    const open_w = buttonWidth(dc, "window.open_folder");
    const help_w = buttonWidth(dc, "window.how_connect");
    for (0..4) |i| {
        const ry = y + pad + @as(i32, @intCast(i)) * row_h;
        g.labels[i] = .{ .left = m + pad, .top = ry, .right = val_l, .bottom = ry + row_h };
        var right = W - m - pad;
        const by = ry + @divTrunc(row_h - ch, 2);
        switch (i) {
            0 => {
                place(.copy, right - copy_w, by, copy_w, ch);
                right -= copy_w + px(8);
                place(.show, right - show_w, by, show_w, ch);
                right -= show_w + px(12);
            },
            2 => {
                place(.help, right - help_w, by, help_w, ch);
                right -= help_w + px(12);
            },
            3 => {
                place(.open_folder, right - open_w, by, open_w, ch);
                right -= open_w + px(12);
            },
            else => {},
        }
        g.values[i] = .{ .left = val_l, .top = ry, .right = right, .bottom = ry + row_h };
    }
    y = g.card.bottom + px(12);

    // Why it is not running.
    g.notice = .{ .left = m, .top = y, .right = W - m, .bottom = y };
    if (noticeText()) |nt| {
        const nh = wx.wrappedHeight(dc, nt.text, W - 2 * m);
        g.notice.bottom = y + nh;
        y += nh + px(12);
    }

    // Start / Stop / Restart: two places of fixed width (the widest text any
    // state shows), so nothing jumps when the state changes.
    var x = m;
    var w1: i32 = 0;
    for ([_][]const u8{ "window.start", "window.run_here", "window.starting_btn", "window.stop", "window.stopping_btn", "window.take_over" }) |k| w1 = @max(w1, buttonWidth(dc, k));
    var w2: i32 = 0;
    for ([_][]const u8{ "window.restart", "window.view_only", "window.change_port" }) |k| w2 = @max(w2, buttonWidth(dc, k));
    const sp = px(16);
    g.spinner = .{ .left = m + w1 + px(8), .top = y + @divTrunc(ch - sp, 2), .right = m + w1 + px(8) + sp, .bottom = y + @divTrunc(ch - sp, 2) + sp };
    const sl = slots();
    const xs = [2]i32{ m, m + w1 + px(8) };
    const ws = [2]i32{ w1, w2 };
    for ([_]Id{ .start, .stop, .restart }) |id| {
        var at: ?usize = null;
        for (sl, 0..) |o, i| if (o == id) {
            at = i;
        };
        if (at) |i| place(id, xs[i], y, ws[i], ch);
        if (ctl(id)) |h| _ = w.ShowWindow(h, if (at != null) w.SW_SHOW else w.SW_HIDE);
    }
    x = m + w1 + px(8) + w2 + px(8);
    const buttons_w = x - m;
    y += ch + px(20);

    // Background jobs that are running, each with Stop.
    for (0..max_jobs_shown) |i| {
        const h = ctl(@enumFromInt(@intFromEnum(Id.job_stop0) + i)) orelse continue;
        if (i >= jobs_n) {
            _ = w.ShowWindow(h, w.SW_HIDE);
            continue;
        }
    }
    if (jobs_n > 0) {
        _ = wx.SelectObject(dc, app.bold);
        g.jobs_label = .{ .left = m, .top = y, .right = W - m, .bottom = y + th };
        _ = wx.SelectObject(dc, app.font);
        y += th + px(6);
        const stop_w = buttonWidth(dc, "window.job_stop");
        for (0..jobs_n) |i| {
            const id: Id = @enumFromInt(@intFromEnum(Id.job_stop0) + i);
            place(id, W - m - stop_w, y, stop_w, ch);
            if (ctl(id)) |h| _ = w.ShowWindow(h, w.SW_SHOW);
            g.job_rows[i] = .{ .left = m, .top = y, .right = W - m - stop_w - px(12), .bottom = y + ch };
            y += ch + px(4);
        }
        g.jobs_more = .{ .left = m, .top = y, .right = W - m, .bottom = y };
        if (jobs_more > 0) {
            g.jobs_more.bottom = y + th;
            y += th + px(4);
        }
        y += px(12);
    }

    // Log toolbar.
    _ = wx.SelectObject(dc, app.bold);
    const log_w = wx.textWidth8(dc, tr("window.log"));
    _ = wx.SelectObject(dc, app.font);
    g.log_label = .{ .left = m, .top = y, .right = m + log_w, .bottom = y + ch };
    x = m + log_w + px(16);
    for ([_]Id{ .seg_all, .seg_tools, .seg_conn, .seg_err }, [_][]const u8{ "window.filter_all", "window.filter_tools", "window.filter_connection", "window.filter_errors" }) |id, k| {
        const bw = wx.textWidth8(dc, tr(k)) + px(24);
        place(id, x, y, bw, ch);
        x += bw;
    }
    x += px(16);
    const det_w = skin.checkWidth(th, wx.textWidth8(dc, tr("window.details")));
    place(.details, x, y, det_w, ch);
    x += det_w + px(16);
    const search_min = px(140);
    const search_w = @max(search_min, @min(px(260), W - m - x));
    // A one-line edit cannot centre its text: the box is as tall as the text
    // plus its frame, centred on the toolbar row.
    const edit_h = th + px(8);
    place(.search, W - m - search_w, y + @divTrunc(ch - edit_h, 2), search_w, edit_h);
    const toolbar_w = x + search_min + m;
    y += ch + px(8);

    if (app.log_view) |lv| _ = w.MoveWindow(lv, m, y, @max(10, W - 2 * m), @max(10, rc.bottom - m - y), 1);

    g.min_w = @max(g.tabs_right + pill_w + px(24) + m, @max(toolbar_w, @max(buttons_w + 2 * m, val_l + px(160) + show_w + copy_w + pad + m)));
    g.min_h = y + px(140);
}

// ------------------------------------------------------------------ paint

fn paint(hwnd: w.HWND) void {
    var b = wx.Buffer.begin(hwnd);
    defer b.finish();
    const dc = b.dc;
    const g = &app.geo;
    gdi.fillRect(dc, b.rc, pal.bg);
    const old = wx.SelectObject(dc, app.title);
    defer _ = wx.SelectObject(dc, old);
    const one = wx.DT_SINGLELINE | wx.DT_VCENTER;

    // Title and version.
    wx.drawText(dc, "DevSpace", g.title, pal.text, one);
    const tw = wx.textWidth8(dc, "DevSpace");
    _ = wx.SelectObject(dc, app.font);
    wx.drawText(dc, core.mcp.server_version, .{ .left = g.title.left + tw + px(10), .top = g.title.top + px(3), .right = g.tabs_left, .bottom = g.title.bottom }, pal.muted, one);

    // State pill: dot and word.
    const st = stateText();
    const tone = theme.toneColor(st.tone);
    skin.roundBox(dc, g.pill, skin.radiusFor(g.pill.bottom - g.pill.top) * 2, pal.card_bg, pal.edge);
    const dot = px(10);
    const cy = @divTrunc(g.pill.top + g.pill.bottom, 2);
    const dx = g.pill.left + px(12);
    const op = gdi.selectDcPen(dc, tone);
    const ob = gdi.selectDcBrush(dc, tone);
    _ = wx.Ellipse(dc, dx, cy - @divTrunc(dot, 2), dx + dot, cy - @divTrunc(dot, 2) + dot);
    _ = wx.SelectObject(dc, ob);
    _ = wx.SelectObject(dc, op);
    wx.drawText(dc, st.text, .{ .left = dx + dot + px(8), .top = g.pill.top, .right = g.pill.right - px(8), .bottom = g.pill.bottom }, pal.text, one);

    if (app.view == .settings) return;

    // Card.
    skin.roundBox(dc, g.card, px(8), pal.card_bg, pal.rule);
    for (row_keys, 0..) |k, i| wx.drawText(dc, tr(k), g.labels[i], pal.muted, one | wx.DT_END_ELLIPSIS);
    var buf: [1300]u8 = undefined;
    const pub_t = publicText(&buf);
    _ = wx.SelectObject(dc, if (pub_t.tone == .text) app.bold else app.font);
    wx.drawText(dc, pub_t.text, g.values[0], theme.toneColor(pub_t.tone), one | wx.DT_END_ELLIPSIS);
    _ = wx.SelectObject(dc, app.font);
    {
        var tb: [600]u8 = undefined;
        var lb: [600]u8 = undefined;
        info_mutex.lock();
        const live = !notRunningHere() and app.state != .stopping;
        const t_known = live and info.tunnel_text.n > 0;
        const t_text = if (t_known) dupe(&tb, info.tunnel_text.get()) else if (app.state == .starting) tr("window.starting_step") else if (live) tr("window.waiting_tunnel") else dupe(&tb, preview.tunnel.get());
        const t_tone: theme.Tone = if (t_known) info.tunnel_tone else .muted;
        const l_known = live and info.local_url.n > 0;
        var local = if (l_known) dupe(&lb, info.local_url.get()) else dupe(&lb, preview.local.get());
        if (l_known and info.tunnel_port != 0) {
            var pb: [8]u8 = undefined;
            var fb: [600]u8 = undefined;
            var fba = std.heap.FixedBufferAllocator.init(&fb);
            const tp = i18n.t(fba.allocator(), "window.tunnel_port", &.{std.fmt.bufPrint(&pb, "{d}", .{info.tunnel_port}) catch "?"});
            const n = local.len;
            local = std.fmt.bufPrint(lb[n..], "   ·   {s}", .{tp}) catch "";
            local = lb[0 .. n + local.len];
        }
        info_mutex.unlock();
        wx.drawText(dc, t_text, g.values[1], theme.toneColor(t_tone), one | wx.DT_END_ELLIPSIS);
        wx.drawText(dc, local, g.values[2], theme.toneColor(if (l_known) .text else .muted), one | wx.DT_END_ELLIPSIS);
    }
    wx.drawMiddle(dc, if (app.demo) "C:\\DevSpace\\devspace.toml" else app.cfg_path, g.values[3], pal.text, one);

    if (g.notice.bottom > g.notice.top) if (noticeText()) |nt| wx.drawText(dc, nt.text, g.notice, theme.toneColor(nt.tone), wx.DT_WORDBREAK);
    if (app.state == .starting or app.state == .stopping) drawSpinner(dc, g.spinner);

    if (jobs_n > 0) {
        _ = wx.SelectObject(dc, app.bold);
        wx.drawText(dc, tr("window.jobs"), g.jobs_label, pal.text, one);
        _ = wx.SelectObject(dc, app.font);
        for (jobs[0..jobs_n], 0..) |*j, i| {
            var r = g.job_rows[i];
            const idw = wx.textWidth8(dc, "000000");
            wx.drawText(dc, &j.id, .{ .left = r.left, .top = r.top, .right = r.left + idw, .bottom = r.bottom }, pal.muted, one);
            r.left += idw + px(12);
            if (j.survive) {
                const sw = wx.textWidth8(dc, tr("window.job_survives"));
                wx.drawText(dc, tr("window.job_survives"), .{ .left = r.right - sw, .top = r.top, .right = r.right, .bottom = r.bottom }, pal.warn, one);
                r.right -= sw + px(12);
            }
            wx.drawMiddle(dc, j.cmd.get(), r, pal.text, one);
        }
        if (jobs_more > 0) {
            var nb: [12]u8 = undefined;
            var fb: [64]u8 = undefined;
            var fba = std.heap.FixedBufferAllocator.init(&fb);
            const more = i18n.t(fba.allocator(), "window.jobs_more", &.{std.fmt.bufPrint(&nb, "{d}", .{jobs_more}) catch "?"});
            wx.drawText(dc, more, g.jobs_more, pal.muted, one);
        }
    }

    _ = wx.SelectObject(dc, app.bold);
    wx.drawText(dc, tr("window.log"), g.log_label, pal.text, one);
}

/// Eight dots on a circle; one bright one goes round (timer_spin).
fn drawSpinner(dc: wx.HDC, r: w.RECT) void {
    const pos = [8][2]i32{ .{ 100, 0 }, .{ 71, 71 }, .{ 0, 100 }, .{ -71, 71 }, .{ -100, 0 }, .{ -71, -71 }, .{ 0, -100 }, .{ 71, -71 } };
    const cx = @divTrunc(r.left + r.right, 2);
    const cy = @divTrunc(r.top + r.bottom, 2);
    const rad = @divTrunc(r.right - r.left, 2) - px(2);
    const d = @max(2, px(3));
    for (pos, 0..) |p, i| {
        const lit = (i + 8 - app.spin % 8) % 8;
        const col = if (lit == 0) pal.accent else if (lit < 3) pal.muted else pal.edge;
        const op = gdi.selectDcPen(dc, col);
        const ob = gdi.selectDcBrush(dc, col);
        const x = cx + @divTrunc(p[0] * rad, 100);
        const y = cy + @divTrunc(p[1] * rad, 100);
        _ = wx.Ellipse(dc, x - @divTrunc(d, 2), y - @divTrunc(d, 2), x - @divTrunc(d, 2) + d, y - @divTrunc(d, 2) + d);
        _ = wx.SelectObject(dc, ob);
        _ = wx.SelectObject(dc, op);
    }
}

/// Under the card: why it is not running, or that saved settings wait for
/// a restart.
var notice_mem: [2048]u8 = undefined;

fn noticeText() ?struct { text: []const u8, tone: theme.Tone } {
    if (app.state == .failed and app.problem.n > 0) return .{ .text = app.problem.get(), .tone = .bad };
    if (app.state == .other or app.state == .viewing) {
        var nb: [16]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&notice_mem);
        const a = fba.allocator();
        other_lock.lock();
        const pid = std.fmt.bufPrint(&nb, "{d}", .{app.other.pid}) catch "?";
        const tok = app.other.token.len > 0;
        other_lock.unlock();
        const head = if (app.other.pid != 0) i18n.t(a, "window.other_here", &.{ otherKindText(), pid }) else tr("window.other_here_unknown");
        const tail = if (!tok) tr("window.other_no_token") else if (app.state == .viewing) tr("window.other_viewing") else tr("window.other_choose");
        return .{ .text = std.fmt.allocPrint(a, "{s} {s}", .{ head, tail }) catch head, .tone = .text };
    }
    if (app.state == .stopped and app.other_gone) return .{ .text = tr("window.other_gone"), .tone = .muted };
    if (preview.no_secret) return .{ .text = tr("window.no_secret_warning"), .tone = .bad };
    if (app.crash_note.n > 0) return .{ .text = app.crash_note.get(), .tone = .warn };
    if (app.restart_needed and app.state == .running) return .{ .text = tr("window.restart_needed"), .tone = .warn };
    return null;
}

fn dupe(buf: []u8, s: []const u8) []const u8 {
    const n = @min(buf.len, s.len);
    @memcpy(buf[0..n], s[0..n]);
    return buf[0..n];
}

// ------------------------------------------------------------------ window

fn command(id: u16, code: u32) void {
    switch (id) {
        tray.cmd_show => return showFromTray(),
        tray.cmd_copy => return copyAddress(),
        tray.cmd_restart => return if (app.state == .running) restartService() else if (notRunningHere()) startService(),
        tray.cmd_exit => {
            app.exiting = true;
            _ = wx.PostMessageW(app.hwnd, wx.WM_CLOSE, 0, 0);
            return;
        },
        else => {},
    }
    const e = std.meta.intToEnum(Id, id) catch return;
    switch (e) {
        .start => {
            app.crash_note.n = 0;
            if (app.state == .other or app.state == .viewing) app.taking_over = true;
            app.other_gone = false;
            // Start while the server is still stopping: start once it has stopped.
            if (app.state == .stopping) app.restart_pending = true else startService();
        },
        .stop => switch (app.state) {
            .running => stopService(),
            .other => setState(.viewing),
            .failed => showView(.settings), // the port belongs to another program
            else => {},
        },
        .restart => {
            app.restart_pending = true;
            stopService();
        },
        .copy => copyAddress(),
        .show => {
            app.show_secret = !app.show_secret;
            syncAddressButtons();
            if (app.hwnd) |h| _ = w.InvalidateRect(h, &app.geo.values[0], 0);
        },
        .open_folder => {
            var b: [std.fs.max_path_bytes]u16 = undefined;
            _ = w.ShellExecuteW(app.hwnd, L("open"), wx.utf16z(&b, app.base_dir).ptr, null, null, w.SW_SHOWNORMAL);
        },
        .seg_all, .seg_tools, .seg_conn, .seg_err => {
            app.filter = switch (e) {
                .seg_tools => .tools,
                .seg_conn => .connection,
                .seg_err => .errors,
                else => .all,
            };
            readFilter();
        },
        .details => readFilter(),
        .search => if (code == wx.EN_CHANGE) readFilter(),
        .tab_overview => showView(.overview),
        .tab_settings => showView(.settings),
        .job_stop0, .job_stop1, .job_stop2 => stopJob(@intFromEnum(e) - @intFromEnum(Id.job_stop0)),
        .help => {
            var tb: [4096]u16 = undefined;
            var hb: [128]u16 = undefined;
            _ = w.MessageBoxW(app.hwnd, wx.utf16z(&tb, tr("window.connect_help")).ptr, wx.utf16z(&hb, tr("window.how_connect")).ptr, 0x40); // MB_ICONINFORMATION
        },
    }
}

fn wndProc(hwnd: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM) callconv(.winapi) w.LRESULT {
    if (tray.taskbar_created != 0 and msg == tray.taskbar_created) {
        tray.readd(app.inst, px(16)); // Explorer restarted
        return 0;
    }
    switch (msg) {
        wx.WM_PAINT => {
            paint(hwnd);
            return 0;
        },
        wx.WM_ERASEBKGND => return 1,
        w.WM_SIZE => {
            layout();
            _ = w.InvalidateRect(hwnd, null, 0);
            return 0;
        },
        w.WM_GETMINMAXINFO => {
            const mmi: *w.MINMAXINFO = @ptrFromInt(@as(usize, @bitCast(lp)));
            if (app.geo.min_w > 0) {
                var r: w.RECT = .{ .left = 0, .top = 0, .right = app.geo.min_w, .bottom = app.geo.min_h };
                _ = dpi_api.adjustWindowRect(&r, w.WS_OVERLAPPEDWINDOW, 0, 0, app.dpi);
                mmi.ptMinTrackSize = .{ .x = r.right - r.left, .y = r.bottom - r.top };
            }
            return 0;
        },
        w.WM_NOTIFY => if (skin.onNotify(lp)) |r| return r,
        w.WM_COMMAND => {
            command(@truncate(wp & 0xFFFF), @truncate((wp >> 16) & 0xFFFF));
            return 0;
        },
        w.WM_CTLCOLOREDIT => {
            const hdc: ?*anyopaque = @ptrFromInt(wp);
            _ = w.SetTextColor(hdc, pal.text);
            _ = w.SetBkColor(hdc, pal.value_bg);
            return @bitCast(@intFromPtr(gdi.brush(pal.value_bg)));
        },
        w.WM_CTLCOLORSTATIC, wx.WM_CTLCOLORBTN => {
            const hdc: ?*anyopaque = @ptrFromInt(wp);
            _ = w.SetTextColor(hdc, pal.text);
            _ = w.SetBkColor(hdc, pal.bg);
            return @bitCast(@intFromPtr(gdi.brush(pal.bg)));
        },
        w.WM_TIMER => {
            if (wp == timer_copied) {
                _ = w.KillTimer(hwnd, timer_copied);
                setText(.copy, tr("window.copy"));
            } else if (wp == timer_spin) {
                app.spin +%= 1;
                _ = w.InvalidateRect(hwnd, &app.geo.spinner, 0);
            } else if (wp == timer_poll) {
                settings.poll();
                refreshJobs(); // jobs that ended by themselves
            } else if (wp == timer_shot) {
                _ = w.KillTimer(hwnd, timer_shot);
                if (app.shot) |p| wx.saveWindowBmp(hwnd, p) catch |e| log.err("screenshot: {s}", .{@errorName(e)});
                _ = wx.PostMessageW(hwnd, wx.WM_CLOSE, 0, 0);
            }
            return 0;
        },
        WM_LOG => {
            log_posted.store(false, .release);
            logview.update();
            return 0;
        },
        WM_JOBS => {
            refreshJobs();
            return 0;
        },
        WM_TUNNEL => {
            syncAddressButtons();
            updateTray();
            _ = w.InvalidateRect(hwnd, null, 0);
            return 0;
        },
        WM_STARTED => {
            if (wp == 1) {
                app.svc = app.started_svc;
                app.started_svc = null;
                setState(.running);
                updateRestartNeeded();
                if (app.demo) demo();
                if (app.closing) stopService();
            } else if (wp == 2) {
                app.taking_over = false;
                showOther(.other);
                if (app.closing) _ = wx.DestroyWindow(hwnd);
            } else {
                app.taking_over = false;
                setState(.failed);
                if (app.closing) _ = wx.DestroyWindow(hwnd);
            }
            return 0;
        },
        WM_OTHER_GONE => {
            if (wp == app.watch_gen.load(.acquire) and (app.state == .other or app.state == .viewing)) {
                app.other_gone = true;
                clearInfo();
                setState(.stopped);
            }
            return 0;
        },
        WM_TAKEN => {
            app.taken_over = true;
            stopService();
            return 0;
        },
        WM_STOPPED => {
            app.running_sig = null;
            setState(.stopped);
            if (app.taken_over and !app.closing) {
                // Another DevSpace took over: show it (the watcher fills PID and token).
                app.taken_over = false;
                app.other = .{ .port = app.port };
                app.restart_pending = false;
                showOther(.other);
            }
            updateRestartNeeded();
            if (app.closing) {
                _ = wx.DestroyWindow(hwnd);
            } else if (app.restart_pending) {
                app.restart_pending = false;
                startService();
            }
            return 0;
        },
        wx.WM_CLOSE => {
            if (app.tray_on and tray.isShown() and !app.exiting and app.shot == null) {
                // The X hides the window; "Exit" in the tray menu really closes.
                _ = w.ShowWindow(hwnd, w.SW_HIDE);
                trayNoteOnce();
                return 0;
            }
            app.closing = true;
            switch (app.state) {
                .running => stopService(),
                .starting, .stopping => {},
                else => _ = wx.DestroyWindow(hwnd),
            }
            return 0;
        },
        WM_POWERBROADCAST => {
            // N4: after sleep the network may be different: check the tunnel now.
            if (wp == 0x7 or wp == 0x12) if (app.svc) |svc| svc.networkChanged(); // PBT_APMRESUMESUSPEND, PBT_APMRESUMEAUTOMATIC
            return 1;
        },
        wx.WM_ENDSESSION => {
            if (wp != 0) if (app.svc) |svc| {
                app.svc = null;
                svc.stop();
            };
            return 0;
        },
        wx.WM_SETTINGCHANGE => {
            if (app.theme_mode == .system and lp != 0) {
                const area: [*:0]const u16 = @ptrFromInt(@as(usize, @bitCast(lp)));
                if (std.mem.eql(u16, std.mem.span(area), L("ImmersiveColorSet"))) applyTheme();
            }
        },
        w.WM_DPICHANGED => {
            if (app.dpi_override != null) return 0;
            app.dpi = @intCast((wp >> 16) & 0xFFFF);
            makeFonts();
            setWindowIcons();
            const r: *const w.RECT = @ptrFromInt(@as(usize, @bitCast(lp)));
            _ = w.SetWindowPos(hwnd, null, r.left, r.top, r.right - r.left, r.bottom - r.top, w.SWP_NOZORDER | w.SWP_NOACTIVATE);
            layout();
            return 0;
        },
        tray.WM_TRAY => {
            const ev: u32 = @intCast(lp & 0xFFFF);
            switch (ev) {
                0x0202, 0x0203, 0x0400, 0x0401 => showFromTray(), // LBUTTONUP, LBUTTONDBLCLK, NIN_SELECT, NIN_KEYSELECT
                0x0205, 0x007B => { // RBUTTONUP, WM_CONTEXTMENU
                    var pt: w.POINT = undefined;
                    _ = wx.GetCursorPos(&pt);
                    info_mutex.lock();
                    const can_copy = info.public_url.n > 0;
                    info_mutex.unlock();
                    tray.menu(hwnd, pt.x, pt.y, .{ .show = tr("tray.show"), .copy = tr("tray.copy"), .restart = tr("tray.restart"), .exit = tr("tray.exit"), .can_copy = can_copy, .can_restart = app.state == .running or notRunningHere() });
                },
                else => {},
            }
            return 0;
        },
        w.WM_DESTROY => {
            tray.remove();
            log.removeSink(&ring);
            w.PostQuitMessage(0);
            return 0;
        },
        else => {},
    }
    return w.DefWindowProcW(hwnd, msg, wp, lp);
}

// ------------------------------------------------------------------ start

fn argValue(arg: []const u8, comptime name: []const u8) ?[]const u8 {
    if (std.mem.startsWith(u8, arg, name ++ "=")) return arg[name.len + 1 ..];
    return null;
}

pub fn wWinMain(inst: w.HINSTANCE, _: ?w.HINSTANCE, _: [*:0]u16, _: c_int) c_int {
    return run(inst) catch 1;
}

fn run(inst: w.HINSTANCE) !i32 {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    app.inst = inst;

    const exe_dir = try std.fs.selfExeDirPathAlloc(arena);
    app.cfg_path = try std.fs.path.join(arena, &.{ exe_dir, config.file_name });
    var lang_override: ?[]const u8 = null;
    var child = false;
    var no_supervise = false;
    const args = try std.process.argsAlloc(arena);
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (std.mem.eql(u8, a, "--config") and i + 1 < args.len) {
            i += 1;
            app.cfg_path = try std.fs.path.resolve(arena, &.{args[i]});
        } else if (argValue(a, "--config")) |v| {
            app.cfg_path = try std.fs.path.resolve(arena, &.{v});
        } else if (std.mem.eql(u8, a, "--startup")) {
            app.startup = true; // started by the Startup-folder shortcut
        } else if (std.mem.eql(u8, a, "--no-start")) {
            app.autostart = false;
        } else if (std.mem.eql(u8, a, "--demo")) {
            app.demo = true;
        } else if (argValue(a, "--theme")) |v| {
            app.theme_mode = theme.parseMode(v);
            app.theme_forced = true;
        } else if (argValue(a, "--dpi")) |v| {
            app.dpi_override = std.fmt.parseInt(u32, v, 10) catch null;
        } else if (argValue(a, "--lang")) |v| {
            lang_override = v;
            app.lang_forced = true;
        } else if (argValue(a, "--view")) |v| {
            if (std.mem.eql(u8, v, "settings")) app.view = .settings;
        } else if (argValue(a, "--settings-scroll")) |v| {
            app.settings_scroll = std.fmt.parseInt(i32, v, 10) catch 0;
        } else if (argValue(a, "--shot-after")) |v| {
            app.shot_after_ms = std.fmt.parseInt(u32, v, 10) catch 2500;
        } else if (argValue(a, "--shot")) |v| {
            app.shot = v;
        } else if (std.mem.eql(u8, a, "--child")) {
            child = true;
        } else if (std.mem.eql(u8, a, "--after-crash")) {
            app.after_crash = true;
        } else if (std.mem.eql(u8, a, "--no-supervise")) {
            no_supervise = true;
        } else if (argValue(a, "--apply-update")) |v| {
            return updateHelper(arena, args, v);
        } else if (std.mem.eql(u8, a, "--rollback-update")) {
            return updateHelper(arena, args, null);
        } else if (argValue(a, "--size")) |v| {
            var it = std.mem.splitScalar(u8, v, 'x');
            const sw = std.fmt.parseInt(i32, it.next() orelse "", 10) catch 0;
            const sh = std.fmt.parseInt(i32, it.next() orelse "", 10) catch 0;
            if (sw > 0 and sh > 0) app.size_override = .{ sw, sh };
        }
    }
    app.base_dir = std.fs.path.dirname(app.cfg_path) orelse exe_dir;
    // X2: a double-click starts a small supervisor that runs the window as a
    // child and starts it again after a crash (screenshots and tests run the
    // window directly).
    if (!child and !no_supervise and app.shot == null) return supervise(arena, args);

    // Language and log folder from the settings, if they can be read now.
    var lang: []const u8 = "auto";
    var open_start = true;
    var update_auto = false;
    var state_dir = try std.fs.path.join(arena, &.{ app.base_dir, ".devspace-state" });
    {
        var prob: config.Problem = .{};
        if (config.load(gpa, app.cfg_path, app.base_dir, &prob)) |cfg0| {
            var cfg = cfg0;
            defer cfg.deinit();
            lang = try arena.dupe(u8, cfg.lang);
            state_dir = try arena.dupe(u8, cfg.state_dir);
            open_start = if (app.startup) cfg.gui_startup_run else cfg.gui_start_server;
            app.tray_on = cfg.gui_tray;
            update_auto = cfg.gui_update_check;
            app.port = cfg.port;
            app.host.set(cfg.host);
            app.state_dir.set(cfg.state_dir);
        } else |_| {}
    }
    i18n.init(lang_override orelse lang);
    labels = makeLabels();
    ring = try model.Ring.init(gpa, model.capacity);
    log.open(state_dir) catch {};
    core.crash.setDir(state_dir);
    noteCrash(arena);
    defer log.close();
    log.addSink(.{ .ctx = &ring, .func = sink });

    theme.apply(app.theme_mode);
    const icc: w.INITCOMMONCONTROLSEX = .{ .dwICC = w.ICC_STANDARD_CLASSES | w.ICC_BAR_CLASSES };
    _ = w.InitCommonControlsEx(&icc);
    const icons = w.appClassIcons(inst);
    const wc: w.WNDCLASSEXW = .{
        .lpfnWndProc = wndProc,
        .hInstance = inst,
        .hIcon = icons.big,
        .hIconSm = icons.small,
        .hCursor = w.LoadCursorW(null, @ptrFromInt(w.IDC_ARROW)),
        .lpszClassName = L("DevSpaceWindow"),
    };
    if (w.RegisterClassExW(&wc) == 0) return 1;
    logview.register(inst);

    const hwnd = w.CreateWindowExW(0, L("DevSpaceWindow"), L("DevSpace"), w.WS_OVERLAPPEDWINDOW | w.WS_CLIPCHILDREN, w.CW_USEDEFAULT, w.CW_USEDEFAULT, 800, 640, null, null, inst, null) orelse return 1;
    app.hwnd = hwnd;
    app.dpi = app.dpi_override orelse dpi_api.forWindow(hwnd);
    if (app.dpi == 0) app.dpi = 96;
    _ = CoInitializeEx(null, 0x2); // COINIT_APARTMENTTHREADED (folder picker)
    createControls();
    makeFonts();
    settings.load();
    settings.applyLive();
    applyTheme();
    core.service.process_kind = .window;
    core.service.on_shutdown = onShutdownRequest;
    computePreview();
    setState(.stopped);
    if (app.view == .settings) {
        showView(.settings);
        settings.scrollBy(px(app.settings_scroll));
    }
    layout();
    {
        const size = app.size_override orelse .{ 860, 680 };
        var r: w.RECT = .{ .left = 0, .top = 0, .right = @max(px(size[0]), app.geo.min_w), .bottom = @max(px(size[1]), app.geo.min_h) };
        _ = dpi_api.adjustWindowRect(&r, w.WS_OVERLAPPEDWINDOW, 0, 0, app.dpi);
        _ = w.SetWindowPos(hwnd, null, 0, 0, r.right - r.left, r.bottom - r.top, w.SWP_NOMOVE | w.SWP_NOZORDER | w.SWP_NOACTIVATE);
    }
    setWindowIcons();
    app.state_dir_main = state_dir;
    if (app.tray_on) tray.set(hwnd, app.inst, true, px(16));
    updateTray();
    // Started with Windows and the tray on: stay in the notification area.
    if (!(app.startup and app.tray_on and tray.isShown())) _ = w.ShowWindow(hwnd, w.SW_SHOW);
    _ = w.UpdateWindow(hwnd);
    // Start right away (the default, [gui] start_server); otherwise only look
    // whether another DevSpace already serves the port.
    if (app.autostart and open_start) {
        startService();
    } else if (app.port != 0) {
        if (std.Thread.spawn(.{}, detectOther, .{})) |t| t.detach() else |_| {}
    }
    // Updates: at most once a day, only in a real start (the supervised
    // window) or when a test points the updater at its mock server.
    if (update_auto and app.shot == null and (child or std.process.hasEnvVarConstant("DEVSPACE_TEST_UPDATE_URL")) and core.updater.dueToday(state_dir))
        settings.startUpdateCheck(true);
    _ = w.SetTimer(hwnd, timer_poll, 1500, null);
    if (app.shot != null) _ = w.SetTimer(hwnd, timer_shot, app.shot_after_ms, null);

    var msg: w.MSG = undefined;
    while (w.GetMessageW(&msg, null, 0, 0) > 0) {
        if (isDialogKey(&msg)) continue;
        _ = w.TranslateMessage(&msg);
        _ = w.DispatchMessageW(&msg);
    }
    return 0;
}

extern "ole32" fn CoInitializeEx(?*anyopaque, u32) callconv(.winapi) i32;
extern "user32" fn IsDialogMessageW(w.HWND, *w.MSG) callconv(.winapi) w.BOOL;

/// Tab between controls.
fn isDialogKey(msg: *w.MSG) bool {
    const h = app.hwnd orelse return false;
    if (msg.message != wx.WM_KEYDOWN or msg.wParam != 0x09) return false;
    return IsDialogMessageW(h, msg) != 0;
}

// ------------------------------------------------------------------ crashes (X2)

pub const panic = std.debug.FullPanic(guiPanic);

fn guiPanic(msg: []const u8, first_trace_addr: ?usize) noreturn {
    _ = core.crash.write(msg, first_trace_addr orelse @returnAddress());
    std.debug.defaultPanic(msg, first_trace_addr); // exit code 3: the supervisor restarts the window
}

/// A crash report that has not been shown yet becomes the notice under the
/// card (once: its name is kept in logs\crash-seen.txt).
fn noteCrash(a: std.mem.Allocator) void {
    const latest = core.crash.newest(a) orelse return;
    const name = std.fs.path.basename(latest.path);
    const seen_path = std.fs.path.join(a, &.{ core.crash.dir, "crash-seen.txt" }) catch return;
    var buf: [128]u8 = undefined;
    const seen = std.fs.cwd().readFile(seen_path, &buf) catch "";
    if (std.mem.eql(u8, std.mem.trim(u8, seen, " \r\n"), name)) return;
    std.fs.cwd().writeFile(.{ .sub_path = seen_path, .data = name }) catch {};
    app.crash_note.set(i18n.t(a, if (app.after_crash) "window.crash_restarted" else "window.crash_previous", &.{latest.path}));
}

/// Debug builds only (tests): DEVSPACE_TEST_SUPERVISE_MIN_MS shortens the
/// minute a window must have run before a crash restarts it.
// ------------------------------------------------------------------ updates

/// Closes the window for an update (no tray hiding; the service stops first).
pub fn quitForUpdate() void {
    app.exiting = true;
    if (app.hwnd) |h| _ = wx.PostMessageW(h, wx.WM_CLOSE, 0, 0);
}

extern "kernel32" fn OpenProcess(u32, w.BOOL, u32) callconv(.winapi) ?std.os.windows.HANDLE;
extern "kernel32" fn WaitForSingleObject(std.os.windows.HANDLE, u32) callconv(.winapi) u32;

/// The update helper (`--apply-update=<stage>` or `--rollback-update`, with
/// `--wait-pid`, `--target`, `--config`): waits for the old window to exit,
/// swaps the exes (core.updater) and starts the window again from `--target`.
fn updateHelper(a: std.mem.Allocator, args: []const [:0]u8, stage: ?[]const u8) !i32 {
    var target: []const u8 = "";
    var cfg: []const u8 = "";
    var pid: u32 = 0;
    for (args[1..]) |x| {
        if (argValue(x, "--target")) |v| target = v;
        if (argValue(x, "--config")) |v| cfg = v;
        if (argValue(x, "--wait-pid")) |v| pid = std.fmt.parseInt(u32, v, 10) catch 0;
    }
    if (target.len == 0) return 2;
    if (pid != 0) if (OpenProcess(0x00100000, 0, pid)) |h| { // SYNCHRONIZE
        _ = WaitForSingleObject(h, 60_000); // bounded: the window closes in seconds
        std.os.windows.CloseHandle(h);
    };
    var failed: ?anyerror = null;
    var tries: u32 = 0;
    while (tries < 20) : (tries += 1) { // the supervisor may hold the file a moment longer
        failed = null;
        if (stage) |st| core.updater.install(st, target) catch |e| {
            failed = e;
        } else core.updater.rollback(target) catch |e| {
            failed = e;
        };
        if (failed == null) break;
        std.Thread.sleep(250 * std.time.ns_per_ms);
    }
    if (failed) |e| {
        var tb: [256]u16 = undefined;
        var mb: [200]u8 = undefined;
        const m = std.fmt.bufPrint(&mb, "DevSpace: {s}", .{@errorName(e)}) catch "DevSpace";
        if (std.process.hasEnvVarConstant("DEVSPACE_TEST_UPDATE_URL") == false)
            _ = w.MessageBoxW(null, wx.utf16z(&tb, m).ptr, L("DevSpace"), 0x10);
    }
    const exe = try std.fs.path.join(a, &.{ target, "devspace-gui.exe" });
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.append(a, exe);
    if (cfg.len > 0) try argv.append(a, try std.fmt.allocPrint(a, "--config={s}", .{cfg}));
    var child = std.process.Child.init(argv.items, a);
    child.spawn() catch return 1;
    return if (failed == null) 0 else 1;
}

fn superviseMinMs() u64 {
    if (@import("builtin").mode == .Debug) {
        var b: [32]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&b);
        if (std.process.getEnvVarOwned(fba.allocator(), "DEVSPACE_TEST_SUPERVISE_MIN_MS")) |v| return std.fmt.parseInt(u64, v, 10) catch 60_000 else |_| {}
    }
    return 60_000;
}

/// Runs the window as a child process. A crash (exit code 3 from a panic, or
/// an exception code) restarts it once it has run for a minute; a crash
/// sooner than that is a crash loop: the supervisor stops, and the next
/// start shows the report. Closing the window normally ends both.
fn supervise(a: std.mem.Allocator, args: []const [:0]u8) !i32 {
    const self_exe = try std.fs.selfExePathAlloc(a);
    var after_crash = false;
    while (true) {
        var argv: std.ArrayList([]const u8) = .empty;
        try argv.append(a, self_exe);
        for (args[1..]) |x| try argv.append(a, x);
        try argv.append(a, "--child");
        if (after_crash) try argv.append(a, "--after-crash");
        var proc = std.process.Child.init(argv.items, a);
        const started = std.time.milliTimestamp();
        try proc.spawn();
        const term = proc.wait() catch return 1; // waits-forever: ends when the window process exits
        const code: u32 = switch (term) {
            .Exited => |c| c,
            else => 1,
        };
        const crashed = code == 3 or code >= 0xC0000000;
        if (!crashed) return @intCast(code & 0x7FFFFFFF);
        const ran: u64 = @intCast(@max(0, std.time.milliTimestamp() - started));
        if (ran < superviseMinMs()) return 3;
        after_crash = true;
    }
}
