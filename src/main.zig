//! devspace.exe - console front-end. Double-click it: it reads devspace.toml
//! next to the exe (created with comments on first run) and starts serving.
//! Flags are optional one-run overrides:
//!   devspace [serve] [--config FILE] [--host H] [--port N] [--verbose]
//!   devspace --version | --help

const std = @import("std");
const core = @import("devspace_core");
const config = core.config;
const log = core.log;
const i18n = core.i18n;
const windows = std.os.windows;
const is_windows = @import("builtin").os.tag == .windows;

var public_path: []const u8 = "/mcp";

const CONSOLE_SCREEN_BUFFER_INFO = extern struct {
    size_x: i16,
    size_y: i16,
    cursor_x: i16,
    cursor_y: i16,
    attributes: u16,
    left: i16,
    top: i16,
    right: i16,
    bottom: i16,
    max_x: i16,
    max_y: i16,
};
extern "kernel32" fn GetConsoleScreenBufferInfo(windows.HANDLE, *CONSOLE_SCREEN_BUFFER_INFO) callconv(.winapi) i32;

/// Visible console columns (100 when not a console).
fn consoleWidth() usize {
    if (!is_windows) {
        var ws: std.posix.winsize = undefined;
        const rc = std.posix.system.ioctl(std.fs.File.stderr().handle, std.posix.T.IOCGWINSZ, @intFromPtr(&ws));
        if (std.posix.errno(rc) != .SUCCESS or ws.col < 40) return 100;
        return ws.col;
    }
    const h = std.fs.File.stderr().handle;
    var info: CONSOLE_SCREEN_BUFFER_INFO = undefined;
    if (GetConsoleScreenBufferInfo(h, &info) == 0) return 100;
    const w: i32 = @as(i32, info.right) - @as(i32, info.left) + 1;
    return if (w >= 40) @intCast(w) else 100;
}

/// What the tunnel row says: the order list wins over `provider` (as in
/// Service.startTunnel), so an empty order is "no tunnel", not "only ngrok".
fn tunnelSummary(a: std.mem.Allocator, cfg: *const config.Config) ![]const u8 {
    if (cfg.tunnel_order) |o| {
        if (o.len == 0) return i18n.get("tunnel.order_empty");
        var out: std.ArrayList(u8) = .empty;
        for (o, 0..) |n, i| {
            if (i > 0) try out.appendSlice(a, " \u{2192} ");
            try out.appendSlice(a, @tagName(n));
        }
        return out.items;
    }
    return switch (cfg.tunnel) {
        .off => i18n.get("tunnel.off"),
        .auto => i18n.get("console.tunnel_auto"),
        else => |m| i18n.t(a, "console.tunnel_one", &.{@tagName(m)}),
    };
}

fn printRow(width: usize, key: []const u8, value: []const u8) void {
    const label = i18n.get(key);
    const n = std.unicode.utf8CountCodepoints(label) catch label.len;
    std.debug.print("  {s}", .{label});
    var k = n;
    while (k < width + 3) : (k += 1) std.debug.print(" ", .{});
    std.debug.print("{s}\n", .{value});
}

/// Tunnel events arrive on the tunnel thread; the log is thread-safe.
/// Lines as the Go console prints them; the address in Go's box.
fn onTunnel(_: ?*anyopaque, ev: core.tunnel.Event) void {
    var mem: [16 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&mem);
    const a = fba.allocator();
    if (ev.kind == .active) {
        const full = std.fmt.allocPrint(a, "{s}{s}", .{ ev.url, public_path }) catch ev.url;
        log.detail("public address: {s}", .{full});
        std.debug.print("{s}\n", .{core.tunnel.box(a, full, ev.changed, ev.permanent)});
        if (ev.same) log.status("{s}", .{i18n.get("tunnel.address_same")});
        return;
    }
    const line = core.tunnel.describe(a, ev);
    if (line.len > 0) log.status("{s}", .{line});
}

pub const version = core.mcp.server_version;

// ------------------------------------------------------------ crash log (X1/X3)

pub const panic = std.debug.FullPanic(crashPanic);

fn crashPanic(msg: []const u8, first_trace_addr: ?usize) noreturn {
    if (core.crash.write(msg, first_trace_addr orelse @returnAddress())) |path| {
        // Tell the user where it is (stderr is the console in console mode).
        var fba_buf: [1024]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&fba_buf);
        std.debug.print("\n{s}\n", .{i18n.t(fba.allocator(), "console.crashed", &.{path})});
    }
    std.debug.defaultPanic(msg, first_trace_addr);
}

extern "kernel32" fn SetConsoleOutputCP(u32) callconv(.winapi) windows.BOOL;
extern "kernel32" fn GetConsoleProcessList([*]u32, u32) callconv(.winapi) u32;
extern "kernel32" fn SetConsoleCtrlHandler(?*const fn (u32) callconv(.winapi) windows.BOOL, windows.BOOL) callconv(.winapi) windows.BOOL;
extern "kernel32" fn CreateEventW(?*anyopaque, windows.BOOL, windows.BOOL, ?[*:0]const u16) callconv(.winapi) ?windows.HANDLE;
extern "kernel32" fn SetEvent(windows.HANDLE) callconv(.winapi) windows.BOOL;
extern "kernel32" fn WaitForSingleObject(windows.HANDLE, u32) callconv(.winapi) u32;

// ------------------------------------------------------------------ console

var stop_event: ?windows.HANDLE = null;
/// POSIX: set by SIGINT/SIGTERM/SIGHUP and by a shutdown request.
var stop_flag: std.atomic.Value(bool) = .init(false);

fn requestStop() void {
    if (is_windows) {
        if (stop_event) |e| _ = SetEvent(e);
    } else stop_flag.store(true, .release);
}

fn onSignal(_: c_int) callconv(.c) void {
    stop_flag.store(true, .release);
}

fn ctrlHandler(_: u32) callconv(.winapi) windows.BOOL {
    if (stop_event) |e| _ = SetEvent(e);
    // Give main a moment to stop jobs and close the log (Windows kills the
    // process after the handler returns for close/logoff events).
    std.Thread.sleep(3 * std.time.ns_per_s);
    return 1;
}

/// True when this console exists only for us (started by double-click):
/// then wait for Enter before closing, so the user can read the message.
fn ownConsole() bool {
    if (!is_windows) return false; // a terminal stays open after we exit
    var pids: [4]u32 = undefined;
    return GetConsoleProcessList(&pids, pids.len) <= 1;
}

fn waitForEnter() void {
    if (!ownConsole()) return;
    std.debug.print("\n{s}", .{i18n.get("console.press_enter")});
    var b: [1]u8 = undefined;
    _ = std.fs.File.stdin().read(&b) catch {};
}

var verbose = false;
var take_over = false;

fn onShutdownRequest() void {
    requestStop();
}
var print_mutex: std.Thread.Mutex = .{};

var show_activity = true;

fn consoleSink(_: *anyopaque, level: log.Level, line: []const u8) void {
    switch (level) {
        .status, .err => {},
        .activity => if (!show_activity) return,
        .detail, .raw => if (!verbose) return,
    }
    print_mutex.lock();
    defer print_mutex.unlock();
    const st = log.localTime();
    const prefix = if (level == .err) "error: " else "";
    std.debug.print("{d:0>2}:{d:0>2}:{d:0>2}  {s}{s}\n", .{ st.wHour, st.wMinute, st.wSecond, prefix, line });
}

const usage =
    \\DevSpace - local MCP server for ChatGPT.
    \\
    \\Double-click devspace.exe (Linux/macOS: run ./devspace) to start it with
    \\the settings in devspace.toml, created with explanations on first run:
    \\next to the program on Windows (and on Linux/macOS when one is already
    \\there), else ~/.config/devspace (Linux) or
    \\~/Library/Application Support/DevSpace (macOS).
    \\
    \\Optional, for one run only:
    \\  devspace [serve] [--config FILE] [--host H] [--port N] [--verbose] [--take-over]
    \\  devspace --version
    \\
;

pub fn main() !u8 {
    const gpa = std.heap.smp_allocator;
    if (is_windows) _ = SetConsoleOutputCP(65001);
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const exe_dir = try std.fs.selfExeDirPathAlloc(arena);
    var cfg_path_arg: ?[]const u8 = null;
    var host_override: ?[]const u8 = null;
    var port_override: ?u16 = null;

    const args = try std.process.argsAlloc(arena);
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        const next = if (i + 1 < args.len) args[i + 1] else null;
        if (std.mem.eql(u8, a, "serve")) continue;
        if (std.mem.eql(u8, a, "--version") or std.mem.eql(u8, a, "version")) {
            std.debug.print("devspace {s}\n", .{version});
            return 0;
        } else if (std.mem.eql(u8, a, "--help") or std.mem.eql(u8, a, "-h") or std.mem.eql(u8, a, "help")) {
            std.debug.print("{s}", .{usage});
            return 0;
        } else if (std.mem.eql(u8, a, "--take-over")) {
            take_over = true;
        } else if (std.mem.eql(u8, a, "--verbose") or std.mem.eql(u8, a, "-v")) {
            verbose = true;
        } else if (std.mem.eql(u8, a, "--config") and next != null) {
            cfg_path_arg = try std.fs.path.resolve(arena, &.{next.?});
            i += 1;
        } else if (std.mem.eql(u8, a, "--host") and next != null) {
            host_override = next.?;
            i += 1;
        } else if (std.mem.eql(u8, a, "--port") and next != null) {
            port_override = std.fmt.parseInt(u16, next.?, 10) catch {
                std.debug.print("--port needs a number from 1 to 65535\n", .{});
                return 2;
            };
            i += 1;
        } else {
            std.debug.print("unknown option: {s}\n\n{s}", .{ a, usage });
            return 2;
        }
    }

    const cfg_path = cfg_path_arg orelse try config.defaultPath(arena, exe_dir);
    const base_dir = std.fs.path.dirname(cfg_path) orelse exe_dir;
    i18n.init("auto");
    const created = config.ensureExists(gpa, cfg_path, base_dir) catch |e| {
        std.debug.print("Cannot create {s}: {s}\n", .{ cfg_path, @errorName(e) });
        waitForEnter();
        return 1;
    };

    var prob: config.Problem = .{};
    var cfg = config.load(gpa, cfg_path, base_dir, &prob) catch |e| switch (e) {
        error.InvalidConfig => {
            std.debug.print("{s}\n  {s}\n  {s}\n{s}\n", .{ i18n.get("console.config_problem"), try prob.format(arena), cfg_path, i18n.get("console.fix_and_restart") });
            waitForEnter();
            return 1;
        },
        else => return e,
    };
    i18n.init(cfg.lang);
    if (host_override) |h| cfg.host = try cfg.arena.allocator().dupe(u8, h);
    if (port_override) |p| cfg.port = p;
    if (cfg.verbose) verbose = true;

    show_activity = cfg.activity == .short;
    core.mcp.activity_width = consoleWidth() -| 11;
    core.crash.setDir(cfg.state_dir);
    log.open(cfg.state_dir) catch |e| std.debug.print("(log file not available: {s})\n", .{@errorName(e)});
    defer log.close();
    var sink_ctx: u8 = 0;
    log.addSink(.{ .ctx = &sink_ctx, .func = consoleSink });

    if (is_windows) {
        stop_event = CreateEventW(null, 1, 0, null);
        _ = SetConsoleCtrlHandler(ctrlHandler, 1);
    } else {
        const act: std.posix.Sigaction = .{ .handler = .{ .handler = onSignal }, .mask = std.posix.sigemptyset(), .flags = 0 };
        for ([_]u8{ std.posix.SIG.INT, std.posix.SIG.TERM, std.posix.SIG.HUP }) |sig| std.posix.sigaction(sig, &act, null);
        // A closed client socket must not kill the process.
        const ign: std.posix.Sigaction = .{ .handler = .{ .handler = std.posix.SIG.IGN }, .mask = std.posix.sigemptyset(), .flags = 0 };
        std.posix.sigaction(std.posix.SIG.PIPE, &ign, null);
    }

    core.service.on_shutdown = onShutdownRequest;
    const host = try arena.dupe(u8, cfg.host);
    const port = cfg.port;
    var attempt: u32 = 0;
    var cur = cfg;
    const svc = while (true) : (attempt += 1) {
        if (attempt > 0) {
            // Service.start owns the settings also on failure: read them again.
            var p2: config.Problem = .{};
            cur = config.load(gpa, cfg_path, base_dir, &p2) catch return 1;
            if (host_override) |h| cur.host = try cur.arena.allocator().dupe(u8, h);
            if (port_override) |p| cur.port = p;
        }
        var sprob: core.service.StartProblem = .{};
        break core.service.Service.start(gpa, cur, &sprob) catch |e| {
            if (sprob.other) |o| {
                // C4: another DevSpace serves this port; not an error.
                if (take_over and o.token.len > 0 and attempt < 40) {
                    if (attempt == 0) {
                        log.status("{s}", .{i18n.get("window.taking_over")});
                        _ = core.instance.shutdown(arena, host, port, o.token);
                    }
                    std.Thread.sleep(500 * std.time.ns_per_ms);
                    continue;
                }
                log.status("{s}", .{sprob.message});
                log.status("{s}", .{i18n.get(if (o.token.len > 0) "console.other_hint" else "console.other_hint_no_token")});
                waitForEnter();
                return 1;
            }
            const why = if (e == error.StartFailed) sprob.message else @errorName(e);
            log.err("{s}", .{i18n.t(arena, "console.not_started", &.{why})});
            waitForEnter();
            return 1;
        };
    };
    public_path = try svc.publicPath(arena);

    const labels = [_][]const u8{ "console.local_address", "console.public_path", "console.access", "console.tunnel", "console.tunnel_port", "console.settings" };
    var width: usize = 0;
    for (labels) |l| width = @max(width, std.unicode.utf8CountCodepoints(i18n.get(l)) catch 0);
    const line = "  ────────────────────────────────────────────────────────────";
    std.debug.print("\n  DevSpace {s}\n{s}\n", .{ version, line });
    printRow(width, "console.local_address", try svc.localUrl(arena));
    if (svc.cfg.secret_path.len > 0) {
        printRow(width, "console.public_path", try std.fmt.allocPrint(arena, "https://<tunnel>{s}", .{public_path}));
    } else {
        printRow(width, "console.public_path", try std.fmt.allocPrint(arena, "/mcp  ({s})", .{i18n.get("console.secret_off")}));
    }
    printRow(width, "console.access", svc.accessSummary());
    printRow(width, "console.tunnel", try tunnelSummary(arena, &svc.cfg));
    if (svc.cfg.tunnelCanStart()) {
        const tp = try std.fmt.allocPrint(arena, "{d}", .{svc.server.tunnelPort()});
        printRow(width, "console.tunnel_port", i18n.t(arena, "console.tunnel_port_value", &.{tp}));
    }
    printRow(width, "console.settings", try std.fmt.allocPrint(arena, "{s}{s}{s}", .{ cfg_path, if (created) "  " else "", if (created) i18n.get("console.just_created") else "" }));
    std.debug.print("{s}\n  {s}\n\n", .{ line, i18n.get("console.stop_hint") });
    log.status("{s}", .{i18n.get("console.ready")});
    try svc.startTunnel(.{ .func = onTunnel });
    if (svc.cfg.secret_path.len == 0 and svc.tunnel != null) log.err("{s}", .{i18n.get("window.no_secret_warning")});

    // waits-forever: the server runs until the user closes the window or presses Ctrl+C.
    if (is_windows) {
        if (stop_event) |e| _ = WaitForSingleObject(e, 0xFFFFFFFF); // waits-forever: until Ctrl+C or the window closes
    } else {
        // waits-forever: until SIGINT/SIGTERM/SIGHUP or a shutdown request (checked every 200 ms).
        while (!stop_flag.load(.acquire)) std.Thread.sleep(200 * std.time.ns_per_ms);
    }
    log.status("{s}", .{i18n.get("console.stopping")});
    svc.stop();
    log.status("{s}", .{i18n.get("console.stopped")});
    log.removeSink(&sink_ctx);
    return 0;
}
