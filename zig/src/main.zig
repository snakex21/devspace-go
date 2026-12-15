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
    const h = std.fs.File.stderr().handle;
    var info: CONSOLE_SCREEN_BUFFER_INFO = undefined;
    if (GetConsoleScreenBufferInfo(h, &info) == 0) return 100;
    const w: i32 = @as(i32, info.right) - @as(i32, info.left) + 1;
    return if (w >= 40) @intCast(w) else 100;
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
        return;
    }
    const line = core.tunnel.describe(a, ev);
    if (line.len > 0) log.status("{s}", .{line});
}

pub const version = core.mcp.server_version;

// ------------------------------------------------------------ crash log (X1/X3)

var crash_dir_buf: [std.fs.max_path_bytes]u8 = undefined;
var crash_dir: []const u8 = "";

pub const panic = std.debug.FullPanic(crashPanic);

fn crashPanic(msg: []const u8, first_trace_addr: ?usize) noreturn {
    writeCrashLog(msg, first_trace_addr orelse @returnAddress());
    std.debug.defaultPanic(msg, first_trace_addr);
}

fn writeCrashLog(msg: []const u8, addr: usize) void {
    if (crash_dir.len == 0) return;
    var st: log.SYSTEMTIME = undefined;
    GetLocalTime(&st);
    var name_buf: [std.fs.max_path_bytes]u8 = undefined;
    const path = std.fmt.bufPrint(&name_buf, "{s}\\crash-{d:0>4}{d:0>2}{d:0>2}-{d:0>2}{d:0>2}{d:0>2}.txt", .{ crash_dir, st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond }) catch return;
    const f = std.fs.cwd().createFile(path, .{}) catch return;
    defer f.close();
    var buf: [4096]u8 = undefined;
    var w = f.writer(&buf);
    const out = &w.interface;
    out.print("DevSpace {s} crashed.\nMessage: {s}\nAddress: 0x{x}\n\nStack:\n", .{ version, msg, addr }) catch {};
    if (std.debug.getSelfDebugInfo()) |di| {
        std.debug.writeCurrentStackTrace(out, di, .no_color, addr) catch {};
    } else |_| out.print("  (no debug information)\n", .{}) catch {};
    appendLogTail(out);
    out.flush() catch {};
    // Tell the user where it is (stderr is the console in console mode).
    var fba_buf: [1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&fba_buf);
    std.debug.print("\n{s}\n", .{i18n.t(fba.allocator(), "console.crashed", &.{path})});
}

/// The last 200 lines of devspace.log (read without allocating).
fn appendLogTail(out: *std.Io.Writer) void {
    var pbuf: [std.fs.max_path_bytes]u8 = undefined;
    const p = std.fmt.bufPrint(&pbuf, "{s}\\devspace.log", .{crash_dir}) catch return;
    const f = std.fs.cwd().openFile(p, .{}) catch return;
    defer f.close();
    var tail: [32 * 1024]u8 = undefined;
    const size = (f.stat() catch return).size;
    const start = if (size > tail.len) size - tail.len else 0;
    const n = f.preadAll(&tail, start) catch return;
    var text: []const u8 = tail[0..n];
    var lines: usize = 0;
    var i: usize = text.len;
    while (i > 0) : (i -= 1) {
        if (text[i - 1] == '\n') {
            lines += 1;
            if (lines > 200) break;
        }
    }
    text = text[i..];
    out.print("\nLast log lines:\n{s}\n", .{text}) catch {};
}

extern "kernel32" fn GetLocalTime(*log.SYSTEMTIME) callconv(.winapi) void;
extern "kernel32" fn SetConsoleOutputCP(u32) callconv(.winapi) windows.BOOL;
extern "kernel32" fn GetConsoleProcessList([*]u32, u32) callconv(.winapi) u32;
extern "kernel32" fn SetConsoleCtrlHandler(?*const fn (u32) callconv(.winapi) windows.BOOL, windows.BOOL) callconv(.winapi) windows.BOOL;
extern "kernel32" fn CreateEventW(?*anyopaque, windows.BOOL, windows.BOOL, ?[*:0]const u16) callconv(.winapi) ?windows.HANDLE;
extern "kernel32" fn SetEvent(windows.HANDLE) callconv(.winapi) windows.BOOL;
extern "kernel32" fn WaitForSingleObject(windows.HANDLE, u32) callconv(.winapi) u32;

// ------------------------------------------------------------------ console

var stop_event: ?windows.HANDLE = null;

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
    var st: log.SYSTEMTIME = undefined;
    GetLocalTime(&st);
    const prefix = if (level == .err) "error: " else "";
    std.debug.print("{d:0>2}:{d:0>2}:{d:0>2}  {s}{s}\n", .{ st.wHour, st.wMinute, st.wSecond, prefix, line });
}

const usage =
    \\DevSpace - local MCP server for ChatGPT.
    \\
    \\Double-click devspace.exe to start it with the settings in devspace.toml
    \\(next to the exe; created with explanations on first run).
    \\
    \\Optional, for one run only:
    \\  devspace [serve] [--config FILE] [--host H] [--port N] [--verbose]
    \\  devspace --version
    \\
;

pub fn main() !u8 {
    const gpa = std.heap.smp_allocator;
    _ = SetConsoleOutputCP(65001);
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const exe_dir = try std.fs.selfExeDirPathAlloc(arena);
    var cfg_path = try std.fs.path.join(arena, &.{ exe_dir, config.file_name });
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
        } else if (std.mem.eql(u8, a, "--verbose") or std.mem.eql(u8, a, "-v")) {
            verbose = true;
        } else if (std.mem.eql(u8, a, "--config") and next != null) {
            cfg_path = try std.fs.path.resolve(arena, &.{next.?});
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
    crash_dir = std.fmt.bufPrint(&crash_dir_buf, "{s}\\logs", .{cfg.state_dir}) catch "";
    log.open(cfg.state_dir) catch |e| std.debug.print("(log file not available: {s})\n", .{@errorName(e)});
    defer log.close();
    var sink_ctx: u8 = 0;
    log.addSink(.{ .ctx = &sink_ctx, .func = consoleSink });

    stop_event = CreateEventW(null, 1, 0, null);
    _ = SetConsoleCtrlHandler(ctrlHandler, 1);

    var sprob: core.service.StartProblem = .{};
    const svc = core.service.Service.start(gpa, cfg, &sprob) catch |e| {
        const why = if (e == error.StartFailed) sprob.message else @errorName(e);
        log.err("{s}", .{i18n.t(arena, "console.not_started", &.{why})});
        waitForEnter();
        return 1;
    };
    public_path = try svc.publicPath(arena);

    const labels = [_][]const u8{ "console.local_address", "console.public_path", "console.access", "console.tunnel", "console.settings" };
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
    printRow(width, "console.tunnel", switch (svc.cfg.tunnel) {
        .off => i18n.get("tunnel.off"),
        .auto => i18n.get("console.tunnel_auto"),
        else => |m| i18n.t(arena, "console.tunnel_one", &.{@tagName(m)}),
    });
    printRow(width, "console.settings", try std.fmt.allocPrint(arena, "{s}{s}{s}", .{ cfg_path, if (created) "  " else "", if (created) i18n.get("console.just_created") else "" }));
    std.debug.print("{s}\n  {s}\n\n", .{ line, i18n.get("console.stop_hint") });
    log.status("{s}", .{i18n.get("console.ready")});
    try svc.startTunnel(.{ .func = onTunnel });

    // waits-forever: the server runs until the user closes the window or presses Ctrl+C.
    if (stop_event) |e| _ = WaitForSingleObject(e, 0xFFFFFFFF);
    log.status("{s}", .{i18n.get("console.stopping")});
    svc.stop();
    log.status("{s}", .{i18n.get("console.stopped")});
    log.removeSink(&sink_ctx);
    return 0;
}
