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

const timer_copied: usize = 1;
const timer_shot: usize = 2;
const timer_poll: usize = 3;

const State = enum { stopped, starting, running, stopping, failed };

const Id = enum(u16) { start = 100, stop, restart, copy, show, open_folder, seg_all, seg_tools, seg_conn, seg_err, details, search, tab_overview, tab_settings, job_stop0, job_stop1, job_stop2 };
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
} = .{};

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
    var st: log.SYSTEMTIME = undefined;
    log.GetLocalTime(&st);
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
    defer _ = wx.PostMessageW(app.hwnd, WM_STARTED, @intFromBool(ok), 0);
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    _ = config.ensureExists(gpa, app.cfg_path, app.base_dir) catch |e| {
        app.problem.set(std.fmt.allocPrint(arena, "{s}: {s}", .{ app.cfg_path, @errorName(e) }) catch "");
        log.err("{s}", .{app.problem.get()});
        return;
    };
    var prob: config.Problem = .{};
    const cfg = config.load(gpa, app.cfg_path, app.base_dir, &prob) catch |e| {
        const why = if (e == error.InvalidConfig) (prob.format(arena) catch "?") else @errorName(e);
        app.problem.set(std.fmt.allocPrint(arena, "{s} {s}", .{ tr("console.config_problem"), why }) catch "");
        log.err("{s}", .{app.problem.get()});
        return;
    };
    core.mcp.activity_width = 400; // the window shortens to its own width
    var sprob: core.service.StartProblem = .{};
    const svc = core.service.Service.start(gpa, cfg, &sprob) catch |e| {
        const why = if (e == error.StartFailed) sprob.message else @errorName(e);
        app.problem.set(i18n.t(arena, "console.not_started", &.{why}));
        log.err("{s}", .{app.problem.get()});
        return;
    };
    info_mutex.lock();
    info.local_url.set(svc.localUrl(arena) catch "");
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

// ------------------------------------------------------------------ demo

fn demo() void {
    log.activity("open_default_workspace  L:\\Projekty  ok  2 ms");
    log.activity("read  L:\\Projekty\\02_AI_i_LLM\\Agenci_i_Automatyzacja_Kodu\\devspace-go\\zig\\src\\gui\\main.zig  ok  3 ms");
    log.activity("grep  \"fn report\"  L:\\Projekty\\02_AI_i_LLM\\Agenci_i_Automatyzacja_Kodu\\devspace-go\\zig\\src\\core  ok  14 ms");
    log.status("{s}", .{tr("tunnel.dns_delayed")});
    log.activity("bash  cd zig && zig build test --summary all  kod 1  3.2 s");
    log.activity("edit  L:\\Projekty\\02_AI_i_LLM\\Agenci_i_Automatyzacja_Kodu\\devspace-go\\zig\\src\\core\\tunnel.zig  błąd: edit 1: oldText not found in file  1 ms");
    log.err("Nie udało się uruchomić tunelu ngrok: konto nie ma zapisanego tokenu uwierzytelniającego (wpisz go poleceniem ngrok config add-authtoken), więc próbuję następnego dostawcy z listy.", .{});
    log.activity("bash  python -m pytest tests\\resilience\\m1.py -k \"tunnel and not slow\" --maxfail=1 -q (w tle)  ok  41 ms");
    log.activity("bash  Start-Sleep 400  przekroczony czas  5 min 0 s");
    log.activity("move  L:\\Projekty\\stare\\notatki-z-wdrożenia-źródła.md -> L:\\Projekty\\archiwum\\notatki-z-wdrożenia-źródła.md  ok  4 ms");
    log.detail("server listening on 127.0.0.1:17793", .{});
    log.activity("write  L:\\Projekty\\02_AI_i_LLM\\Agenci_i_Automatyzacja_Kodu\\devspace-go\\docs\\Zażółć-gęślą-jaźń.md  ok  6 ms");
    onTunnel(null, .{ .kind = .active, .provider = .quick, .label = "Cloudflare", .url = "https://przykladowa-nazwa-tunelu.trycloudflare.com" });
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
    };
    for (pairs) |p| setText(p[0], tr(p[1]));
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
    for ([_]Id{ .start, .stop, .restart, .copy, .show, .open_folder, .seg_all, .seg_tools, .seg_conn, .seg_err, .details, .search }) |id| if (ctl(id)) |h| {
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
    for ([_]Id{ .copy, .show, .open_folder }) |id| skin.setOnCard(ctl(id));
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
    const idle = s == .stopped or s == .failed;
    enable(.start, idle);
    enable(.stop, s == .running);
    enable(.restart, s == .running);
    skin.setRole(ctl(.start), if (idle) .primary else .secondary);
    syncAddressButtons();
    layout();
    if (app.hwnd) |h| _ = wx.RedrawWindow(h, null, null, 0x0001 | 0x0080);
}

fn syncAddressButtons() void {
    info_mutex.lock();
    const has_url = info.public_url.n > 0;
    const has_secret = !std.mem.eql(u8, info.public_path.get(), "/mcp") and info.public_path.n > 0;
    info_mutex.unlock();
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

fn stateText() struct { text: []const u8, tone: theme.Tone } {
    return switch (app.state) {
        .stopped => .{ .text = tr("window.state_stopped"), .tone = .muted },
        .starting => .{ .text = tr("window.state_starting"), .tone = .warn },
        .running => .{ .text = tr("window.state_running"), .tone = .good },
        .stopping => .{ .text = tr("window.state_stopping"), .tone = .warn },
        .failed => .{ .text = tr("window.state_failed"), .tone = .bad },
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
    if (app.state != .running and app.state != .starting) return .{ .text = "—", .tone = .muted };
    if (info.tunnel_off) return .{ .text = tr("window.no_tunnel"), .tone = .muted };
    return .{ .text = tr("window.waiting_tunnel"), .tone = .muted };
}

fn copyAddress() void {
    var buf: [1300]u8 = undefined;
    info_mutex.lock();
    const s = std.fmt.bufPrint(&buf, "{s}{s}", .{ info.public_url.get(), info.public_path.get() }) catch "";
    const ok = info.public_url.n > 0;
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

    // Start / Stop / Restart.
    var x = m;
    for ([_]Id{ .start, .stop, .restart }, [_][]const u8{ "window.start", "window.stop", "window.restart" }) |id, k| {
        const bw = buttonWidth(dc, k);
        place(id, x, y, bw, ch);
        x += bw + px(8);
    }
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
        const running = app.state == .running or app.state == .starting;
        const t_text = if (running and info.tunnel_text.n > 0) dupe(&tb, info.tunnel_text.get()) else "—";
        const t_tone: theme.Tone = if (running and info.tunnel_text.n > 0) info.tunnel_tone else .muted;
        const local = if (running and info.local_url.n > 0) dupe(&lb, info.local_url.get()) else "—";
        info_mutex.unlock();
        wx.drawText(dc, t_text, g.values[1], theme.toneColor(t_tone), one | wx.DT_END_ELLIPSIS);
        wx.drawText(dc, local, g.values[2], theme.toneColor(if (local.len > 3) .text else .muted), one | wx.DT_END_ELLIPSIS);
    }
    wx.drawMiddle(dc, app.cfg_path, g.values[3], pal.text, one);

    if (g.notice.bottom > g.notice.top) if (noticeText()) |nt| wx.drawText(dc, nt.text, g.notice, theme.toneColor(nt.tone), wx.DT_WORDBREAK);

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

/// Under the card: why it is not running, or that saved settings wait for
/// a restart.
fn noticeText() ?struct { text: []const u8, tone: theme.Tone } {
    if (app.state == .failed and app.problem.n > 0) return .{ .text = app.problem.get(), .tone = .bad };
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
    const e = std.meta.intToEnum(Id, id) catch return;
    switch (e) {
        .start => {
            app.crash_note.n = 0;
            startService();
        },
        .stop => stopService(),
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
    }
}

fn wndProc(hwnd: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM) callconv(.winapi) w.LRESULT {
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
            _ = w.InvalidateRect(hwnd, null, 0);
            return 0;
        },
        WM_STARTED => {
            if (wp != 0) {
                app.svc = app.started_svc;
                app.started_svc = null;
                setState(.running);
                updateRestartNeeded();
                if (app.demo) demo();
                if (app.closing) stopService();
            } else {
                setState(.failed);
                if (app.closing) _ = wx.DestroyWindow(hwnd);
            }
            return 0;
        },
        WM_STOPPED => {
            app.running_sig = null;
            setState(.stopped);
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
            const r: *const w.RECT = @ptrFromInt(@as(usize, @bitCast(lp)));
            _ = w.SetWindowPos(hwnd, null, r.left, r.top, r.right - r.left, r.bottom - r.top, w.SWP_NOZORDER | w.SWP_NOACTIVATE);
            layout();
            return 0;
        },
        w.WM_DESTROY => {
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
    var state_dir = try std.fs.path.join(arena, &.{ app.base_dir, ".devspace-state" });
    {
        var prob: config.Problem = .{};
        if (config.load(gpa, app.cfg_path, app.base_dir, &prob)) |cfg0| {
            var cfg = cfg0;
            defer cfg.deinit();
            lang = try arena.dupe(u8, cfg.lang);
            state_dir = try arena.dupe(u8, cfg.state_dir);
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
    _ = w.ShowWindow(hwnd, w.SW_SHOW);
    _ = w.UpdateWindow(hwnd);
    if (app.autostart) startService();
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
