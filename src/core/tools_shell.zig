//! Shell tools: `bash` (foreground, or background with `background: true`)
//! and `bash_jobs` (list, output, wait, stop). See DESIGN.md section 12, D2.
//!
//! Foreground: Go-identical texts; the tree is killed on timeout, cancel or
//! client disconnect, and leftovers are stopped when the command returns.
//! Background: one job object per job, the last 1 MiB of output kept with
//! absolute offsets. All jobs stop when DevSpace exits (kill-on-close), except
//! jobs started with `survive: true`: they run in a named job without
//! kill-on-close, write to `<state>\jobs\<id>.log`, are listed in
//! `<state>\jobs.tsv`, and the next run finds them again.

const std = @import("std");
const proc = if (@import("builtin").os.tag == .windows) @import("proc_windows.zig") else @import("proc_posix.zig");
const paths = @import("paths.zig");
const common = @import("tool_common.zig");
const fs_tools = @import("tools_fs.zig");
const Ctx = common.Ctx;
const Result = common.Result;
const Args = std.json.ObjectMap;

pub const default_timeout_s = 30;
pub const max_timeout_s = 300;
pub const background_ring_bytes = 1024 * 1024;
pub const max_running_background = 10;
pub const max_listed_jobs = 30;
pub const default_output_read = 64 * 1024;
pub const first_output_wait_ms = 2000;
pub const leftover_grace_ms = 2000;

pub const Kind = enum { powershell, pwsh, cmd, bash, sh };

const is_windows = @import("builtin").os.tag == .windows;

pub fn parseKind(name: []const u8) Kind {
    const n = std.mem.trim(u8, name, " \t");
    if (!is_windows) {
        // Linux/macOS: no cmd and no Windows PowerShell; PowerShell 7 is pwsh.
        if (std.ascii.eqlIgnoreCase(n, "powershell") or std.ascii.eqlIgnoreCase(n, "pwsh")) return .pwsh;
        if (std.ascii.eqlIgnoreCase(n, "sh")) return .sh;
        return .bash; // auto, bash, cmd, unknown
    }
    if (std.ascii.eqlIgnoreCase(n, "cmd") or std.ascii.eqlIgnoreCase(n, "cmd.exe")) return .cmd;
    if (std.ascii.eqlIgnoreCase(n, "pwsh")) return .pwsh;
    if (std.ascii.eqlIgnoreCase(n, "bash")) return .bash;
    if (std.ascii.eqlIgnoreCase(n, "sh")) return .sh;
    return .powershell; // auto, powershell, powershell.exe, unknown
}

/// POSIX: a login bash (the user's PATH from ~/.profile), by its full
/// path, else plain sh.
fn posixBash() ?[]const u8 {
    for ([_][]const u8{ "/bin/bash", "/usr/bin/bash", "/usr/local/bin/bash", "/opt/homebrew/bin/bash" }) |p| {
        std.fs.accessAbsolute(p, .{}) catch continue;
        return p;
    }
    return null;
}

/// PowerShell prelude: UTF-8 output (Go garbles non-ASCII text), no progress
/// records on stderr.
const ps_prelude = "$ProgressPreference='SilentlyContinue';[Console]::OutputEncoding=[System.Text.Encoding]::UTF8;$OutputEncoding=[System.Text.Encoding]::UTF8\n";

pub fn commandLine(a: std.mem.Allocator, kind: Kind, command: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    switch (kind) {
        .powershell, .pwsh => {
            // -EncodedCommand: the command reaches PowerShell byte-exact, with
            // no quoting rules to get wrong.
            const script = try std.mem.concat(a, u8, &.{ ps_prelude, command });
            const w = try std.unicode.wtf8ToWtf16LeAlloc(a, script);
            const bytes = std.mem.sliceAsBytes(w);
            const enc = std.base64.standard.Encoder;
            const b64 = try a.alloc(u8, enc.calcSize(bytes.len));
            _ = enc.encode(b64, bytes);
            const exe = if (!is_windows) "pwsh" else if (kind == .pwsh) "pwsh.exe" else "powershell.exe";
            try out.print(a, "{s} -NoProfile -NonInteractive -OutputFormat Text -EncodedCommand {s}", .{ exe, b64 });
        },
        .cmd => try out.print(a, "cmd.exe /d /s /c \"{s}\"", .{command}),
        .bash, .sh => {
            const bash_path: ?[]const u8 = if (!is_windows and kind == .bash) posixBash() else null;
            if (is_windows) {
                try out.appendSlice(a, if (kind == .bash) "bash -c" else "sh -c");
            } else if (bash_path) |path| {
                try out.print(a, "{s} -lc", .{path});
            } else {
                try out.appendSlice(a, "/bin/sh -c");
            }
            try proc.appendQuotedArg(a, &out, command);
        },
    }
    return out.items;
}

// ------------------------------------------------------------------ state

const BgJob = struct {
    id: [6]u8,
    command: []u8,
    cwd: []u8,
    started_ms: i64,
    survive: bool,
    /// Null for a survivor found from a previous run.
    job: ?*proc.Job,
    out_path: ?[]u8,
    stopped: bool = false,
    refs: u32 = 0,
    ended_ms: ?i64 = null,
    exit_code: ?u32 = null,

    fn name(j: *const BgJob, a: std.mem.Allocator) ![]const u8 {
        return std.fmt.allocPrint(a, "Local\\DevSpace-job-{s}", .{j.id});
    }

    fn isRunning(j: *BgJob, a: std.mem.Allocator) bool {
        if (j.job) |pj| return pj.running();
        const n = j.name(a) catch return false;
        return proc.namedJobAlive(a, n);
    }

    /// Records the exit code and end time once.
    fn refresh(j: *BgJob, a: std.mem.Allocator) void {
        if (j.ended_ms != null) return;
        if (j.isRunning(a)) return;
        j.ended_ms = std.time.milliTimestamp();
        if (j.job) |pj| j.exit_code = pj.exitCode();
    }
};

pub const JobInfo = struct { id: []const u8, command: []const u8, running: bool, survive: bool };

pub const Shell = struct {
    gpa: std.mem.Allocator,
    kind: Kind,
    state_dir: ?[]u8,
    mutex: std.Thread.Mutex = .{},
    jobs: std.ArrayList(*BgJob) = .empty,
    /// Called after a job starts or ends (GUI refresh). May be null.
    on_change: ?*const fn () void = null,

    pub fn init(gpa: std.mem.Allocator, shell_name: []const u8, state_dir: ?[]const u8) !*Shell {
        const s = try gpa.create(Shell);
        s.* = .{ .gpa = gpa, .kind = parseKind(shell_name), .state_dir = if (state_dir) |d| try gpa.dupe(u8, d) else null };
        s.loadSurvivors() catch {};
        return s;
    }

    /// Stops every background job except running survivors (R: nothing is
    /// left running unless asked). Bounded: kills, never waits on output.
    pub fn deinit(s: *Shell) void {
        s.mutex.lock();
        for (s.jobs.items) |j| s.freeJob(j, true);
        s.jobs.deinit(s.gpa);
        s.mutex.unlock();
        if (s.state_dir) |d| s.gpa.free(d);
        s.gpa.destroy(s);
    }

    pub fn setKind(s: *Shell, shell_name: []const u8) void {
        s.mutex.lock();
        defer s.mutex.unlock();
        s.kind = parseKind(shell_name);
    }

    fn freeJob(s: *Shell, j: *BgJob, at_exit: bool) void {
        if (j.job) |pj| {
            if (at_exit and j.survive and pj.running()) {
                pj.detach();
            } else {
                const r = pj.finish(.cancelled) catch null;
                if (r) |res| s.gpa.free(res.output);
            }
        }
        if (!at_exit or !j.survive) if (j.out_path) |p| std.fs.cwd().deleteFile(p) catch {};
        if (j.out_path) |p| s.gpa.free(p);
        s.gpa.free(j.command);
        s.gpa.free(j.cwd);
        s.gpa.destroy(j);
    }

    /// Snapshot for the GUI (allocated in `a`).
    pub fn list(s: *Shell, a: std.mem.Allocator) ![]JobInfo {
        s.mutex.lock();
        defer s.mutex.unlock();
        var out: std.ArrayList(JobInfo) = .empty;
        for (s.jobs.items) |j| {
            j.refresh(a);
            try out.append(a, .{ .id = try a.dupe(u8, &j.id), .command = try a.dupe(u8, j.command), .running = j.ended_ms == null, .survive = j.survive });
        }
        return out.items;
    }

    /// Stops a job by id (GUI Stop button). True if found.
    pub fn stop(s: *Shell, id: []const u8) bool {
        const j = s.acquire(id) orelse return false;
        defer s.release(j);
        s.stopJob(j);
        return true;
    }

    fn stopJob(s: *Shell, j: *BgJob) void {
        var arena = std.heap.ArenaAllocator.init(s.gpa);
        defer arena.deinit();
        if (j.job) |pj| {
            pj.kill();
            pj.cancel();
        } else if (j.name(arena.allocator())) |n| {
            _ = proc.killNamedJob(arena.allocator(), n);
        } else |_| {}
        s.mutex.lock();
        j.stopped = true;
        s.mutex.unlock();
        if (j.survive) s.saveSurvivors();
        if (s.on_change) |f| f();
    }

    fn acquire(s: *Shell, id: []const u8) ?*BgJob {
        s.mutex.lock();
        defer s.mutex.unlock();
        for (s.jobs.items) |j| if (std.ascii.eqlIgnoreCase(&j.id, std.mem.trim(u8, id, " "))) {
            j.refs += 1;
            return j;
        };
        return null;
    }

    fn release(s: *Shell, j: *BgJob) void {
        s.mutex.lock();
        defer s.mutex.unlock();
        j.refs -= 1;
    }

    fn runningCount(s: *Shell, a: std.mem.Allocator) usize {
        var n: usize = 0;
        for (s.jobs.items) |j| {
            j.refresh(a);
            if (j.ended_ms == null) n += 1;
        }
        return n;
    }

    /// Drops the oldest finished, unused jobs beyond the list limit.
    fn prune(s: *Shell, a: std.mem.Allocator) void {
        var i: usize = 0;
        while (s.jobs.items.len > max_listed_jobs and i < s.jobs.items.len) {
            const j = s.jobs.items[i];
            j.refresh(a);
            if (j.ended_ms != null and j.refs == 0) {
                _ = s.jobs.orderedRemove(i);
                s.freeJob(j, false);
            } else i += 1;
        }
    }

    // ---- survivors on disk

    fn survivorsFile(s: *Shell, a: std.mem.Allocator) ?[]const u8 {
        const d = s.state_dir orelse return null;
        return std.fs.path.join(a, &.{ d, "jobs.tsv" }) catch null;
    }

    fn saveSurvivors(s: *Shell) void {
        var arena = std.heap.ArenaAllocator.init(s.gpa);
        defer arena.deinit();
        const a = arena.allocator();
        const file = s.survivorsFile(a) orelse return;
        var out: std.ArrayList(u8) = .empty;
        s.mutex.lock();
        for (s.jobs.items) |j| {
            if (!j.survive or j.stopped) continue;
            j.refresh(a);
            if (j.ended_ms != null) continue;
            out.print(a, "{s}\t{d}\t{s}\t{s}\n", .{ j.id, j.started_ms, oneLine(a, j.cwd), oneLine(a, j.command) }) catch {};
        }
        s.mutex.unlock();
        const tmp = std.fmt.allocPrint(a, "{s}.tmp", .{file}) catch return;
        std.fs.cwd().writeFile(.{ .sub_path = tmp, .data = out.items }) catch return;
        std.fs.cwd().rename(tmp, file) catch {};
    }

    fn loadSurvivors(s: *Shell) !void {
        var arena = std.heap.ArenaAllocator.init(s.gpa);
        defer arena.deinit();
        const a = arena.allocator();
        const file = s.survivorsFile(a) orelse return;
        const data = std.fs.cwd().readFileAlloc(a, file, 1 << 20) catch return;
        var lines = std.mem.splitScalar(u8, data, '\n');
        while (lines.next()) |line| {
            var f = std.mem.splitScalar(u8, std.mem.trimRight(u8, line, "\r"), '\t');
            const id = f.next() orelse continue;
            const started = std.fmt.parseInt(i64, f.next() orelse continue, 10) catch continue;
            const cwd = f.next() orelse continue;
            const command = f.rest();
            if (id.len != 6) continue;
            const j = try s.gpa.create(BgJob);
            j.* = .{ .id = id[0..6].*, .command = try s.gpa.dupe(u8, command), .cwd = try s.gpa.dupe(u8, cwd), .started_ms = started, .survive = true, .job = null, .out_path = try s.logPath(s.gpa, id) };
            if (!j.isRunning(a)) {
                s.freeJob(j, false); // gone: drop it and its log
                continue;
            }
            try s.jobs.append(s.gpa, j);
        }
        s.saveSurvivors();
    }

    fn logPath(s: *Shell, a: std.mem.Allocator, id: []const u8) !?[]u8 {
        const d = s.state_dir orelse return null;
        return try std.fs.path.join(a, &.{ d, "jobs", try std.fmt.allocPrint(a, "{s}.log", .{id}) });
    }
};

fn oneLine(a: std.mem.Allocator, s: []const u8) []const u8 {
    const out = a.dupe(u8, s) catch return "";
    for (out) |*ch| if (ch.* == '\t' or ch.* == '\n' or ch.* == '\r') {
        ch.* = ' ';
    };
    return out;
}

fn newJobId() [6]u8 {
    const alphabet = "abcdefghjkmnpqrstuvwxyz23456789";
    var raw: [6]u8 = undefined;
    std.crypto.random.bytes(&raw);
    var id: [6]u8 = undefined;
    for (raw, 0..) |b, i| id[i] = alphabet[b % alphabet.len];
    return id;
}

// ------------------------------------------------------------------- bash

pub fn bash(c: *const Ctx, args: Args) !Result {
    const z = common.zero_result;
    var d: paths.Diag = .{};
    const ws = c.reg.get(c.a, fs_tools.str(args, "workspaceId"), c.origin, &d) catch |e| switch (e) {
        error.Denied => return common.failMsg(c, z, d.msg),
        else => return e,
    };
    d = .{};
    const r = c.guard().resolve(c.a, ws.root, fs_tools.str(args, "workingDirectory"), .exec, &d) catch |e| switch (e) {
        error.Denied => return common.failMsg(c, z, d.msg),
        else => return e,
    };
    var timeout: i64 = fs_tools.int(args, "timeout");
    if (timeout <= 0) timeout = default_timeout_s;
    if (timeout > max_timeout_s) timeout = max_timeout_s;

    const command = fs_tools.str(args, "command");
    c.shell.mutex.lock();
    const kind = c.shell.kind;
    c.shell.mutex.unlock();
    const cmdline = try commandLine(c.a, kind, command);

    if (fs_tools.boolean(args, "background") or fs_tools.boolean(args, "survive"))
        return startBackground(c, command, cmdline, r.path, fs_tools.boolean(args, "survive"));

    const job = proc.Job.start(c.shell.gpa, .{ .command_line = cmdline, .cwd = r.path, .output = .{ .capped = common.max_tool_output_bytes } }) catch |e|
        return common.fail(c, z, "command failed: {s}", .{startError(e)});
    const outcome = job.waitExit(@intCast(timeout * 1000), c.cancel_event);
    var note: []const u8 = "";
    if (outcome == .exited and !job.waitOutputClosed(leftover_grace_ms))
        note = "\n[processes the command left running were stopped; to keep a process running use background: true]";
    const res = try job.finish(outcome);
    defer c.shell.gpa.free(res.output);

    var output: std.ArrayList(u8) = .empty;
    try output.appendSlice(c.a, try common.validUtf8(c.a, res.output));
    if (res.dropped > 0) try output.print(c.a, "\n\n[output truncated after {d} bytes; {d} more bytes discarded]", .{ common.max_tool_output_bytes, res.dropped });
    try output.appendSlice(c.a, note);

    const err: ?[]const u8 = switch (res.outcome) {
        .exited => |code| if (code == 0) null else try std.fmt.allocPrint(c.a, "exit status {d}", .{code}),
        .timed_out => try std.fmt.allocPrint(c.a, "command timed out after {s} and was terminated", .{try common.goDuration(c.a, @intCast(timeout))}),
        .cancelled => "command canceled: context canceled",
    };
    const code: ?u32 = switch (res.outcome) {
        .exited => |x| x,
        else => null,
    };
    if (err != null and output.items.len == 0) {
        var failed = try common.fail(c, z, "command failed: {s}", .{err.?});
        failed.exit_code = code;
        failed.timed_out = res.outcome == .timed_out;
        return failed;
    }
    if (err) |e| try output.print(c.a, "\n[stderr] {s}", .{e});
    var text: []const u8 = output.items;
    if (text.len == 0) text = "(no output)";
    var done = try common.ok(c, try common.truncateOutput(c.a, text));
    done.exit_code = code;
    done.timed_out = res.outcome == .timed_out;
    return done;
}

fn startError(e: anyerror) []const u8 {
    return switch (e) {
        error.CreateProcessFailed => "the shell could not be started (is it installed and on PATH?)",
        else => @errorName(e),
    };
}

fn startBackground(c: *const Ctx, command: []const u8, cmdline: []const u8, cwd: []const u8, survive: bool) !Result {
    const z = common.zero_result;
    const s = c.shell;
    {
        s.mutex.lock();
        defer s.mutex.unlock();
        s.prune(c.a);
        if (s.runningCount(c.a) >= max_running_background)
            return common.fail(c, z, "too many background jobs are running ({d}); stop one with bash_jobs first", .{max_running_background});
    }
    if (survive and s.state_dir == null) return common.fail(c, z, "survive needs a state folder; it is not configured", .{});
    const id = newJobId();
    const out_path: ?[]u8 = if (survive) try s.logPath(s.gpa, &id) else null;
    errdefer if (out_path) |p| s.gpa.free(p);
    if (out_path) |p| if (std.fs.path.dirname(p)) |dir| std.fs.cwd().makePath(dir) catch {};
    const job_name = try std.fmt.allocPrint(c.a, "Local\\DevSpace-job-{s}", .{id});
    const pj = proc.Job.start(s.gpa, .{
        .command_line = cmdline,
        .cwd = cwd,
        .output = .{ .ring = background_ring_bytes },
        .kill_on_close = !survive,
        .job_name = if (survive) job_name else null,
        .output_file = out_path,
    }) catch |e| return common.fail(c, z, "command failed: {s}", .{startError(e)});

    const j = try s.gpa.create(BgJob);
    j.* = .{ .id = id, .command = try s.gpa.dupe(u8, command), .cwd = try s.gpa.dupe(u8, cwd), .started_ms = std.time.milliTimestamp(), .survive = survive, .job = pj, .out_path = out_path, .refs = 1 };
    {
        s.mutex.lock();
        defer s.mutex.unlock();
        try s.jobs.append(s.gpa, j);
    }
    defer s.release(j);
    if (survive) s.saveSurvivors();
    if (s.on_change) |f| f();

    _ = pj.waitExit(first_output_wait_ms, null);
    const chunk = try pj.readOutput(c.a, 0, default_output_read);
    var out: std.ArrayList(u8) = .empty;
    try out.print(c.a, "Started background job {s}", .{id});
    if (pj.exitCode()) |code| try out.print(c.a, "; it has already exited with code {d}", .{code});
    try out.appendSlice(c.a, ".\n");
    if (chunk.data.len > 0) {
        try out.print(c.a, "Output so far:\n{s}\n", .{try common.validUtf8(c.a, chunk.data)});
    } else try out.appendSlice(c.a, "No output yet.\n");
    try out.print(c.a, "Use bash_jobs with jobId \"{s}\": action \"output\" with offset {d} for new output, \"wait\" to wait for it to finish, \"stop\" to stop it.", .{ id, chunk.next });
    if (survive) {
        try out.appendSlice(c.a, " It keeps running after DevSpace exits; stop it when it is no longer needed.");
    } else try out.appendSlice(c.a, " It is stopped when DevSpace exits.");
    return common.ok(c, out.items);
}

// --------------------------------------------------------------- bash_jobs

fn stateText(a: std.mem.Allocator, j: *BgJob) ![]const u8 {
    j.refresh(a);
    if (j.ended_ms == null) return if (j.job == null) "running (started by a previous DevSpace run)" else "running";
    if (j.stopped) return "stopped";
    if (j.exit_code) |code| return std.fmt.allocPrint(a, "exited with code {d}", .{code});
    return "exited";
}

fn runtimeText(a: std.mem.Allocator, j: *const BgJob) ![]const u8 {
    const end = j.ended_ms orelse std.time.milliTimestamp();
    const secs: u64 = @intCast(@max(@divFloor(end - j.started_ms, 1000), 0));
    return common.goDuration(a, secs);
}

fn readJobOutput(a: std.mem.Allocator, j: *BgJob, offset: u64, max: usize) !proc.OutputChunk {
    if (j.job) |pj| return pj.readOutput(a, offset, max);
    if (j.out_path) |p| return proc.readOutputFile(a, p, offset, max);
    return .{ .data = &.{}, .next = offset, .dropped = 0 };
}

fn appendOutput(c: *const Ctx, out: *std.ArrayList(u8), j: *BgJob, offset: u64, max: usize) !void {
    const chunk = try readJobOutput(c.a, j, offset, max);
    if (chunk.dropped > 0) try out.print(c.a, "[{d} earlier bytes are no longer kept; only the last {d} bytes are]\n", .{ chunk.dropped, background_ring_bytes });
    if (chunk.data.len > 0) {
        try out.appendSlice(c.a, try common.validUtf8(c.a, chunk.data));
        if (chunk.data[chunk.data.len - 1] != '\n') try out.append(c.a, '\n');
    } else try out.appendSlice(c.a, "(no new output)\n");
    try out.print(c.a, "[job {s}: {s}; next offset {d}]", .{ j.id, try stateText(c.a, j), chunk.next });
}

pub fn bashJobs(c: *const Ctx, args: Args) !Result {
    const z = common.zero_result;
    const s = c.shell;
    const action = fs_tools.str(args, "action");
    if (std.mem.eql(u8, action, "list") or action.len == 0) {
        var out: std.ArrayList(u8) = .empty;
        s.mutex.lock();
        defer s.mutex.unlock();
        for (s.jobs.items) |j| {
            try out.print(c.a, "{s}  {s}  {s}{s}  {s}\n", .{ j.id, try stateText(c.a, j), try runtimeText(c.a, j), if (j.survive) "  survives exit" else "", oneLine(c.a, j.command) });
        }
        if (out.items.len == 0) return common.ok(c, "No background jobs.");
        return common.ok(c, std.mem.trimRight(u8, out.items, "\n"));
    }
    const id = fs_tools.str(args, "jobId");
    if (id.len == 0) return common.fail(c, z, "jobId is required for action \"{s}\"", .{action});
    const j = s.acquire(id) orelse return common.fail(c, z, "unknown background job: {s} (see bash_jobs action \"list\")", .{id});
    defer s.release(j);
    const offset: u64 = @intCast(@max(fs_tools.int(args, "offset"), 0));
    var max: i64 = fs_tools.int(args, "maxBytes");
    if (max <= 0) max = default_output_read;
    if (max > common.max_tool_output_bytes) max = common.max_tool_output_bytes;
    var out: std.ArrayList(u8) = .empty;

    if (std.mem.eql(u8, action, "output")) {
        try appendOutput(c, &out, j, offset, @intCast(max));
    } else if (std.mem.eql(u8, action, "wait")) {
        var timeout: i64 = fs_tools.int(args, "timeout");
        if (timeout <= 0) timeout = default_timeout_s;
        if (timeout > max_timeout_s) timeout = max_timeout_s;
        const ms: u64 = @intCast(timeout * 1000);
        if (j.job) |pj| {
            _ = pj.waitExit(@intCast(ms), c.cancel_event);
        } else {
            // Survivor from a previous run: poll its job (bounded).
            var waited: u64 = 0;
            while (waited < ms and j.isRunning(c.a)) : (waited += 250) std.Thread.sleep(250 * std.time.ns_per_ms);
        }
        j.refresh(c.a);
        if (j.ended_ms == null) try out.print(c.a, "Job {s} is still running after {s}.\n", .{ j.id, try common.goDuration(c.a, @intCast(timeout)) });
        try appendOutput(c, &out, j, offset, @intCast(max));
    } else if (std.mem.eql(u8, action, "stop")) {
        j.refresh(c.a);
        if (j.ended_ms != null) {
            try out.print(c.a, "Job {s} had already finished ({s}).", .{ j.id, try stateText(c.a, j) });
        } else {
            s.stopJob(j);
            if (j.job) |pj| _ = pj.waitExit(5000, null);
            j.refresh(c.a);
            try out.print(c.a, "Stopped job {s} and every process it started.", .{j.id});
        }
    } else {
        return common.fail(c, z, "unknown action \"{s}\"; use list, output, wait or stop", .{action});
    }
    return common.ok(c, out.items);
}

test "command lines" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    if (!is_windows) {
        try std.testing.expectEqual(Kind.bash, parseKind("auto"));
        try std.testing.expectEqual(Kind.pwsh, parseKind("powershell"));
        const l = try commandLine(a, .bash, "ls -la");
        try std.testing.expect(std.mem.endsWith(u8, l, "bash -lc 'ls -la'") or std.mem.eql(u8, l, "/bin/sh -c 'ls -la'"));
        return;
    }
    try std.testing.expectEqualStrings("cmd.exe /d /s /c \"echo a & echo b\"", try commandLine(a, .cmd, "echo a & echo b"));
    try std.testing.expectEqualStrings("bash -c \"ls -la\"", try commandLine(a, .bash, "ls -la"));
    try std.testing.expect(std.mem.startsWith(u8, try commandLine(a, .powershell, "Get-Date"), "powershell.exe -NoProfile -NonInteractive -OutputFormat Text -EncodedCommand "));
    try std.testing.expectEqual(Kind.powershell, parseKind("auto"));
    try std.testing.expectEqual(Kind.cmd, parseKind("CMD.exe"));
}

test {
    std.testing.refAllDecls(@This());
}
