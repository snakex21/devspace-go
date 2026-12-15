//! devspace.exe - console front-end. Double-click it: it reads devspace.toml
//! next to the exe (created with comments on first run) and starts serving.
//! Flags are optional one-run overrides:
//!   devspace [serve] [--config FILE] [--host H] [--port N] [--verbose]
//!   devspace --version | --help

const std = @import("std");
const core = @import("devspace_core");
const config = core.config;
const log = core.log;
const windows = std.os.windows;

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
    std.debug.print("\nDevSpace crashed. Details were saved to {s}\n", .{path});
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
    std.debug.print("\nPress Enter to close this window.", .{});
    var b: [1]u8 = undefined;
    _ = std.fs.File.stdin().read(&b) catch {};
}

var verbose = false;
var print_mutex: std.Thread.Mutex = .{};

fn consoleSink(_: *anyopaque, level: log.Level, line: []const u8) void {
    switch (level) {
        .status, .err => {},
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
    const created = config.ensureExists(gpa, cfg_path, base_dir) catch |e| {
        std.debug.print("Cannot create {s}: {s}\n", .{ cfg_path, @errorName(e) });
        waitForEnter();
        return 1;
    };

    var prob: config.Problem = .{};
    var cfg = config.load(gpa, cfg_path, base_dir, &prob) catch |e| switch (e) {
        error.InvalidConfig => {
            std.debug.print("DevSpace did not start: there is a problem in the settings file.\n  {s}\n  File: {s}\nFix it and start DevSpace again.\n", .{ try prob.format(arena), cfg_path });
            waitForEnter();
            return 1;
        },
        else => return e,
    };
    if (host_override) |h| cfg.host = try cfg.arena.allocator().dupe(u8, h);
    if (port_override) |p| cfg.port = p;
    if (cfg.verbose) verbose = true;

    crash_dir = std.fmt.bufPrint(&crash_dir_buf, "{s}\\logs", .{cfg.state_dir}) catch "";
    log.open(cfg.state_dir) catch |e| std.debug.print("(log file not available: {s})\n", .{@errorName(e)});
    defer log.close();
    var sink_ctx: u8 = 0;
    log.addSink(.{ .ctx = &sink_ctx, .func = consoleSink });

    stop_event = CreateEventW(null, 1, 0, null);
    _ = SetConsoleCtrlHandler(ctrlHandler, 1);

    var sprob: core.service.StartProblem = .{};
    const svc = core.service.Service.start(gpa, cfg, &sprob) catch |e| switch (e) {
        error.StartFailed => {
            log.err("DevSpace did not start: {s}", .{sprob.message});
            waitForEnter();
            return 1;
        },
        else => {
            log.err("DevSpace did not start: {s}", .{@errorName(e)});
            waitForEnter();
            return 1;
        },
    };

    const local = try svc.localUrl(arena);
    const line = "  ────────────────────────────────────────────────────────────";
    std.debug.print("\n  DevSpace {s}\n{s}\n", .{ version, line });
    std.debug.print("  Local address   {s}\n", .{local});
    if (svc.cfg.secret_path.len > 0) {
        std.debug.print("  Public path     https://<tunnel address>{s}\n", .{try svc.publicPath(arena)});
    } else {
        std.debug.print("  Public path     /mcp  (secret path is off: anyone with the tunnel address can connect)\n", .{});
    }
    std.debug.print("  Access          {s}\n", .{svc.accessSummary()});
    std.debug.print("  Tunnel          {s}\n", .{"not started (tunnels arrive in the next milestone)"});
    std.debug.print("  Settings        {s}{s}\n", .{ cfg_path, if (created) "  (just created)" else "" });
    std.debug.print("{s}\n  Close this window or press Ctrl+C to stop.\n\n", .{line});
    log.status("ready", .{});

    // waits-forever: the server runs until the user closes the window or presses Ctrl+C.
    if (stop_event) |e| _ = WaitForSingleObject(e, 0xFFFFFFFF);
    log.status("stopping", .{});
    svc.stop();
    log.status("stopped", .{});
    log.removeSink(&sink_ctx);
    return 0;
}
