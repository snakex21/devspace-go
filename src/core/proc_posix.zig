//! Process runner for Linux and macOS, with the same API as
//! proc_windows.zig. Every command runs as `/bin/sh -c <command_line>` in
//! its own session and process group (setsid), so cancel or timeout kills
//! the whole tree with one killpg.
//!
//! * stdin is /dev/null; stdout+stderr share one pipe (or an output file).
//!   Every other descriptor is close-on-exec, and pipe creation + fork are
//!   serialised, so parallel commands never leak each other's pipe ends.
//! * Kill on close (Windows: JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE): a small
//!   guardian process, forked once, holds the read end of a pipe whose
//!   write end only DevSpace has. DevSpace tells it each job's group as it
//!   starts and ends; when DevSpace dies in any way (crash, SIGKILL) the
//!   pipe reaches EOF and the guardian kills every group still listed.
//!   Survivors (`kill_on_close = false`) are never listed.
//! * Difference from Windows (documented in RESILIENCE.md): a program that
//!   calls setsid itself leaves the group and is not killed with it.
//! * Named (surviving) jobs keep `<pgid> <leader start time>` in a file in
//!   the temp folder; a later run kills the group only when the leader is
//!   gone or is still the same process (never a reused PID).

const std = @import("std");
const builtin = @import("builtin");
const os = @import("os.zig");
const common = @import("proc_common.zig");

pub const Outcome = common.Outcome;
pub const Result = common.Result;
pub const OutputMode = common.OutputMode;
pub const Options = common.Options;
pub const OutputChunk = common.OutputChunk;
pub const readOutputFile = common.readOutputFile;
const Output = common.Output;

const posix = std.posix;
const pid_t = posix.pid_t;

/// Held while a pipe is created and the child forked (see the top comment).
var spawn_mutex: std.Thread.Mutex = .{};

// ------------------------------------------------------------ guardian

/// Write end of the guardian's pipe (-1: no guardian yet / not available).
var guardian_fd: posix.fd_t = -1;
var guardian_tried = false;

/// Starts the guardian on first use. Called with `spawn_mutex` held.
fn guardianStart() void {
    if (guardian_tried) return;
    guardian_tried = true;
    const fds = posix.pipe2(.{ .CLOEXEC = true }) catch return;
    const pid = posix.fork() catch {
        posix.close(fds[0]);
        posix.close(fds[1]);
        return;
    };
    if (pid == 0) guardianMain(fds[0], fds[1]);
    posix.close(fds[0]);
    guardian_fd = fds[1];
}

/// The guardian (a fork of a threaded process: only async-signal-safe
/// calls). Records are 5 bytes: '+' or '-' and a group id (native i32).
fn guardianMain(rd: posix.fd_t, wr: posix.fd_t) noreturn {
    _ = std.c.close(wr);
    // Keep nothing else open: a copy of a listening or client socket would
    // hold ports and connections after DevSpace closed them.
    var fd: c_int = 0;
    while (fd < 65536) : (fd += 1) if (fd != rd) {
        _ = std.c.close(fd);
    };
    _ = std.c.setsid(); // Ctrl+C in the terminal is for DevSpace, not for us
    const ign: posix.Sigaction = .{ .handler = .{ .handler = posix.SIG.IGN }, .mask = posix.sigemptyset(), .flags = 0 };
    for ([_]u8{ posix.SIG.INT, posix.SIG.HUP, posix.SIG.TERM, posix.SIG.PIPE }) |sig| posix.sigaction(sig, &ign, null);
    var groups: [4096]i32 = @splat(0);
    var buf: [5 * 64]u8 = undefined;
    var have: usize = 0;
    while (true) {
        const n = std.c.read(rd, buf[have..].ptr, buf.len - have);
        if (n <= 0) {
            if (n < 0 and std.c._errno().* == @intFromEnum(posix.E.INTR)) continue;
            break; // DevSpace is gone
        }
        have += @intCast(n);
        var i: usize = 0;
        while (have - i >= 5) : (i += 5) {
            const g = std.mem.readInt(i32, buf[i + 1 ..][0..4], .little);
            if (g <= 1) continue;
            if (buf[i] == '+') {
                for (&groups) |*slot| if (slot.* == 0) {
                    slot.* = g;
                    break;
                };
            } else {
                for (&groups) |*slot| if (slot.* == g) {
                    slot.* = 0;
                };
            }
        }
        std.mem.copyForwards(u8, buf[0 .. have - i], buf[i..have]);
        have -= i;
    }
    for (groups) |g| if (g > 1) {
        _ = std.c.kill(-g, posix.SIG.KILL);
    };
    std.c._exit(0);
}

fn guardianTell(op: u8, pgid: pid_t) void {
    if (guardian_fd < 0) return;
    var rec: [5]u8 = undefined;
    rec[0] = op;
    std.mem.writeInt(i32, rec[1..5], @intCast(pgid), .little);
    // 5 bytes < PIPE_BUF: one atomic write.
    _ = std.c.write(guardian_fd, &rec, rec.len);
}

pub const Job = struct {
    gpa: std.mem.Allocator,
    pid: pid_t,
    out_read: ?posix.fd_t,
    reader: std.Thread,
    reader_done: std.atomic.Value(bool) = .init(false),
    reader_stop: std.atomic.Value(bool) = .init(false),
    cancelled: std.atomic.Value(bool) = .init(false),
    out: Output,
    kill_on_close: bool,
    /// Owned path when output goes to a file.
    out_path: ?[]u8 = null,
    /// Exit status once reaped (guarded by `wait_mutex`).
    wait_mutex: std.Thread.Mutex = .{},
    status: ?u32 = null,

    /// Starts the command. Finish with `wait`, or `waitExit` + `finish`.
    pub fn start(gpa: std.mem.Allocator, opts: Options) !*Job {
        var arena_state = std.heap.ArenaAllocator.init(gpa);
        defer arena_state.deinit();
        const a = arena_state.allocator();

        // Everything the child needs is prepared before fork: after it only
        // async-signal-safe calls are allowed.
        const sh: [*:0]const u8 = "/bin/sh";
        const cmd_z = try a.dupeZ(u8, opts.command_line);
        const argv = try a.allocSentinel(?[*:0]const u8, 3, null);
        argv[0] = "sh";
        argv[1] = "-c";
        argv[2] = cmd_z.ptr;
        const envp = try environment(a, opts.extra_env);
        // The added entries may hold a secret (the others are our own environ).
        defer for (envp[envp.len - opts.extra_env.len ..]) |e| if (e) |z| {
            const sl = std.mem.span(z);
            @memset(@constCast(sl), 0);
        };
        const cwd_z: ?[*:0]const u8 = if (opts.cwd) |c| (try a.dupeZ(u8, c)).ptr else null;
        const out_path_z: ?[*:0]const u8 = if (opts.output_file) |p| (try a.dupeZ(u8, p)).ptr else null;

        const devnull = try posix.openZ("/dev/null", .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0);
        defer posix.close(devnull);
        var out_w: posix.fd_t = -1;
        var out_r: ?posix.fd_t = null;
        if (out_path_z) |p| {
            out_w = try posix.openZ(p, .{ .ACCMODE = .WRONLY, .CREAT = true, .APPEND = true, .CLOEXEC = true }, 0o600);
        }
        errdefer if (out_r) |r| posix.close(r);

        spawn_mutex.lock();
        const pid = blk: {
            defer spawn_mutex.unlock();
            if (opts.kill_on_close) guardianStart();
            if (out_path_z == null) {
                const fds = try posix.pipe2(.{ .CLOEXEC = true });
                out_r = fds[0];
                out_w = fds[1];
            }
            const pid = posix.fork() catch |e| {
                posix.close(out_w);
                return e;
            };
            if (pid == 0) childExec(devnull, out_w, cwd_z, sh, argv.ptr, envp.ptr);
            // The group id is the child's PID (it calls setsid); listed
            // before anything can crash.
            if (opts.kill_on_close) guardianTell('+', pid);
            break :blk pid;
        };
        posix.close(out_w); // only the child holds the write end now

        const cap = switch (opts.output) {
            .capped => |n| n,
            .ring => |n| n,
        };
        const self = try gpa.create(Job);
        errdefer gpa.destroy(self);
        self.* = .{
            .gpa = gpa,
            .pid = pid,
            .out_read = out_r,
            .reader = undefined,
            .out = .{ .mode = opts.output, .buf = try gpa.alloc(u8, cap) },
            .kill_on_close = opts.kill_on_close,
            .out_path = if (opts.output_file) |p| try gpa.dupe(u8, p) else null,
        };
        if (opts.job_name) |n| if (!opts.kill_on_close) saveNamedJob(n, pid);
        if (out_r == null) {
            self.reader_done.store(true, .release);
            self.reader = try std.Thread.spawn(.{ .stack_size = 16 * 1024 }, noop, .{});
        } else {
            self.reader = try std.Thread.spawn(.{ .stack_size = 64 * 1024 }, readLoop, .{self});
        }
        return self;
    }

    fn noop() void {}

    fn readLoop(self: *Job) void {
        defer self.reader_done.store(true, .release);
        const fd = self.out_read.?;
        var buf: [8192]u8 = undefined;
        while (!self.reader_stop.load(.acquire)) {
            // Bounded: the stop flag is checked at least every 200 ms.
            var pfd = [_]posix.pollfd{.{ .fd = fd, .events = posix.POLL.IN, .revents = 0 }};
            const n = posix.poll(&pfd, 200) catch break;
            if (n == 0) continue;
            const got = posix.read(fd, &buf) catch break;
            if (got == 0) break;
            self.out.append(buf[0..got]);
        }
    }

    /// Thread-safe; may be called from any thread.
    pub fn cancel(self: *Job) void {
        self.cancelled.store(true, .release);
    }

    /// Kills the whole tree now.
    pub fn kill(self: *Job) void {
        self.killGroup();
    }

    fn killGroup(self: *Job) void {
        _ = std.c.kill(-self.pid, posix.SIG.KILL);
        // Before the child's setsid the group does not exist yet; once
        // reaped, the PID is no longer ours to signal.
        self.wait_mutex.lock();
        defer self.wait_mutex.unlock();
        if (self.status == null) _ = std.c.kill(self.pid, posix.SIG.KILL);
    }

    /// Reaps the main process if it has exited; true when it has.
    fn reap(self: *Job) bool {
        self.wait_mutex.lock();
        defer self.wait_mutex.unlock();
        if (self.status != null) return true;
        var st: c_int = 0;
        const r = std.c.waitpid(self.pid, &st, 1); // WNOHANG
        if (r == self.pid) {
            self.status = decodeStatus(@bitCast(st));
            return true;
        }
        if (r < 0 and posix.errno(r) == .CHILD) {
            self.status = 1; // reaped elsewhere: unknown code
            return true;
        }
        return false;
    }

    pub fn running(self: *Job) bool {
        return !self.reap();
    }

    pub fn exitCode(self: *Job) ?u32 {
        if (!self.reap()) return null;
        self.wait_mutex.lock();
        defer self.wait_mutex.unlock();
        return self.status;
    }

    /// Process IDs currently in the job's process group.
    pub fn processIds(self: *Job, out: []usize) []usize {
        return groupMembers(self.pid, out);
    }

    /// Waits for the main process to exit, the timeout, `cancel`, or the
    /// optional external event. Kills nothing.
    pub fn waitExit(self: *Job, timeout_ms: u32, external_cancel: ?os.Event) Outcome {
        var timer = std.time.Timer.start() catch null;
        var nap: u64 = 2;
        while (true) {
            if (self.reap()) return .{ .exited = self.exitCode() orelse 0 };
            if (self.cancelled.load(.acquire)) return .cancelled;
            if (external_cancel) |e| if (os.eventIsSet(e)) return .cancelled;
            const elapsed: u64 = if (timer) |*t| t.read() / std.time.ns_per_ms else 0;
            if (elapsed >= timeout_ms) return .timed_out;
            std.Thread.sleep(@min(nap, timeout_ms - elapsed) * std.time.ns_per_ms);
            nap = @min(nap * 2, 50);
        }
    }

    pub fn readOutput(self: *Job, a: std.mem.Allocator, offset: u64, max: usize) !OutputChunk {
        if (self.out_path) |p| return readOutputFile(a, p, offset, max);
        const r = try self.out.readFrom(a, offset, max);
        return .{ .data = r.data, .next = r.next, .dropped = r.dropped };
    }

    pub fn totalOutput(self: *Job) u64 {
        if (self.out_path) |p| return (std.fs.cwd().statFile(p) catch return 0).size;
        self.out.mutex.lock();
        defer self.out.mutex.unlock();
        return self.out.total;
    }

    /// Waits until every process holding the output pipe has exited. False
    /// on timeout.
    pub fn waitOutputClosed(self: *Job, timeout_ms: u32) bool {
        return waitFlag(&self.reader_done, timeout_ms);
    }

    /// Number of processes still in the group.
    pub fn activeProcesses(self: *Job) u32 {
        var buf: [256]usize = undefined;
        return @intCast(groupMembers(self.pid, &buf).len);
    }

    /// Ends the job: kills the group, reaps, joins the reader with a bounded
    /// wait, returns the captured output and frees the Job.
    pub fn finish(self: *Job, outcome: Outcome) !Result {
        self.killGroup();
        var tries: usize = 0;
        while (!self.reap() and tries < 1000) : (tries += 1) std.Thread.sleep(10 * std.time.ns_per_ms);
        var final = outcome;
        if (final == .exited) final = .{ .exited = self.exitCode() orelse 1 };
        // R0.1: bounded join. All writers are dead, so the pipe closes; if a
        // process that left the group keeps it open, stop the reader.
        if (!waitFlag(&self.reader_done, 5_000)) self.reader_stop.store(true, .release);
        self.reader.join(); // bounded: the reader polls its stop flag every 200 ms
        const kept = switch (self.out.mode) {
            .capped => self.out.len,
            .ring => @min(self.out.total, self.out.buf.len),
        };
        const from: u64 = switch (self.out.mode) {
            .capped => 0,
            .ring => self.out.total - kept,
        };
        const data = try self.out.readFrom(self.gpa, from, kept);
        const result: Result = .{
            .outcome = final,
            .output = data.data,
            .dropped = self.out.total - kept,
            .truncated = self.out.total > kept,
        };
        self.release();
        return result;
    }

    /// Frees the Job without killing anything (surviving background jobs).
    pub fn detach(self: *Job) void {
        self.reader_stop.store(true, .release);
        self.reader.join(); // bounded: the reader polls its stop flag every 200 ms
        // Not reaped here: once DevSpace exits, init adopts and reaps it.
        self.release();
    }

    fn release(self: *Job) void {
        if (self.kill_on_close) guardianTell('-', self.pid);
        if (self.out_read) |r| posix.close(r);
        if (self.out_path) |p| self.gpa.free(p);
        self.gpa.free(self.out.buf);
        self.gpa.destroy(self);
    }

    pub fn wait(self: *Job, timeout_ms: u32) !Result {
        return self.finish(self.waitExit(timeout_ms, null));
    }
};

/// The child side of fork: only async-signal-safe calls.
fn childExec(devnull: posix.fd_t, out: posix.fd_t, cwd: ?[*:0]const u8, sh: [*:0]const u8, argv: [*:null]const ?[*:0]const u8, envp: [*:null]const ?[*:0]const u8) noreturn {
    _ = std.c.setsid();
    // DevSpace ignores SIGPIPE; the child must not inherit that.
    const dfl: posix.Sigaction = .{ .handler = .{ .handler = posix.SIG.DFL }, .mask = posix.sigemptyset(), .flags = 0 };
    posix.sigaction(posix.SIG.PIPE, &dfl, null);
    const empty = posix.sigemptyset();
    posix.sigprocmask(posix.SIG.SETMASK, &empty, null);
    if (std.c.dup2(devnull, 0) < 0) std.c._exit(126);
    if (std.c.dup2(out, 1) < 0) std.c._exit(126);
    if (std.c.dup2(out, 2) < 0) std.c._exit(126);
    if (cwd) |c| if (std.c.chdir(c) != 0) std.c._exit(126);
    _ = std.c.execve(sh, argv, envp);
    std.c._exit(127);
}

fn decodeStatus(st: u32) u32 {
    if (st & 0x7f == 0) return (st >> 8) & 0xff; // exited
    return 128 + (st & 0x7f); // killed by a signal, as shells report it
}

fn waitFlag(flag: *std.atomic.Value(bool), timeout_ms: u32) bool {
    var waited: u32 = 0;
    while (!flag.load(.acquire)) {
        if (waited >= timeout_ms) return false;
        std.Thread.sleep(10 * std.time.ns_per_ms);
        waited += 10;
    }
    return true;
}

/// The current environment with `extra` added or replaced.
fn environment(a: std.mem.Allocator, extra: []const [2][]const u8) ![:null]?[*:0]const u8 {
    var list: std.ArrayList(?[*:0]const u8) = .empty;
    var i: usize = 0;
    while (std.c.environ[i]) |e| : (i += 1) {
        const entry = std.mem.span(e);
        const eq = std.mem.indexOfScalar(u8, entry, '=') orelse entry.len;
        var replaced = false;
        for (extra) |kv| if (std.mem.eql(u8, entry[0..eq], kv[0])) {
            replaced = true;
        };
        if (!replaced) try list.append(a, e);
    }
    for (extra) |kv| try list.append(a, (try std.fmt.allocPrintSentinel(a, "{s}={s}", .{ kv[0], kv[1] }, 0)).ptr);
    return list.toOwnedSliceSentinel(a, null);
}

// ------------------------------------------------------------ groups

/// PIDs whose process group is `pgid`.
fn groupMembers(pgid: pid_t, out: []usize) []usize {
    var n: usize = 0;
    if (os.is_linux) {
        var proc = std.fs.openDirAbsolute("/proc", .{ .iterate = true }) catch return out[0..0];
        defer proc.close();
        var it = proc.iterate();
        while (it.next() catch null) |e| {
            if (n == out.len) break;
            const pid = std.fmt.parseInt(u32, e.name, 10) catch continue;
            const st = linuxStat(pid) orelse continue;
            if (st.pgrp == pgid and st.state != 'Z') {
                out[n] = pid;
                n += 1;
            }
        }
    } else if (os.is_macos) {
        var pids: [1024]c_int = undefined;
        const PROC_PGRP_ONLY = 2;
        const bytes = proc_listpids(PROC_PGRP_ONLY, @intCast(pgid), &pids, @sizeOf(@TypeOf(pids)));
        if (bytes <= 0) return out[0..0];
        const count: usize = @intCast(@divTrunc(bytes, @sizeOf(c_int)));
        for (pids[0..count]) |p| {
            if (p <= 0 or n == out.len) continue;
            out[n] = @intCast(p);
            n += 1;
        }
    }
    return out[0..n];
}

extern "c" fn proc_listpids(type: u32, typeinfo: u32, buffer: ?*anyopaque, buffersize: c_int) c_int;
extern "c" fn proc_pidinfo(pid: c_int, flavor: c_int, arg: u64, buffer: ?*anyopaque, buffersize: c_int) c_int;

const LinuxStat = struct { state: u8, pgrp: i32, start: u64 };

/// Fields of /proc/<pid>/stat (the name may contain spaces and parens).
fn linuxStat(pid: u32) ?LinuxStat {
    var pb: [64]u8 = undefined;
    const p = std.fmt.bufPrint(&pb, "/proc/{d}/stat", .{pid}) catch return null;
    var buf: [1024]u8 = undefined;
    const f = std.fs.openFileAbsolute(p, .{}) catch return null;
    defer f.close();
    const n = f.read(&buf) catch return null;
    const data = buf[0..n];
    const close = std.mem.lastIndexOfScalar(u8, data, ')') orelse return null;
    var it = std.mem.tokenizeScalar(u8, data[close + 1 ..], ' ');
    var st: LinuxStat = .{ .state = 0, .pgrp = 0, .start = 0 };
    var field: usize = 3;
    while (it.next()) |t| : (field += 1) {
        switch (field) {
            3 => st.state = t[0],
            5 => st.pgrp = std.fmt.parseInt(i32, t, 10) catch return null,
            22 => {
                st.start = std.fmt.parseInt(u64, t, 10) catch return null;
                return st;
            },
            else => {},
        }
    }
    return null;
}

/// When the process started (a token only compared for equality); null
/// when it does not exist (or is a zombie).
fn startTime(pid: pid_t) ?u64 {
    if (pid <= 0) return null;
    if (os.is_linux) {
        const st = linuxStat(@intCast(pid)) orelse return null;
        if (st.state == 'Z') return null;
        return st.start;
    }
    if (os.is_macos) {
        // struct proc_bsdinfo (PROC_PIDTBSDINFO): pbi_start_tvsec at 120,
        // pbi_start_tvusec at 128.
        var info: [136]u8 align(8) = undefined;
        const PROC_PIDTBSDINFO = 3;
        if (proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, info.len) != info.len) return null;
        return std.mem.bytesToValue(u64, info[120..128]) *% 1_000_000 +% std.mem.bytesToValue(u64, info[128..136]);
    }
    return null;
}

// ------------------------------------------------------------ named jobs

fn namedJobPath(buf: []u8, name: []const u8) ?[]const u8 {
    var tb: [std.fs.max_path_bytes]u8 = undefined;
    const tmp = os.tempDir(&tb);
    var h = std.hash.Wyhash.init(0);
    h.update(name);
    return std.fmt.bufPrint(buf, "{s}/devspace-{d}-job-{x}.pgid", .{ tmp, os.uid(), h.final() }) catch null;
}

fn saveNamedJob(name: []const u8, pid: pid_t) void {
    var pb: [std.fs.max_path_bytes]u8 = undefined;
    const path = namedJobPath(&pb, name) orelse return;
    // The child may not have run setsid yet; its start time is already set.
    const start = startTime(pid) orelse 0;
    var lb: [64]u8 = undefined;
    const line = std.fmt.bufPrint(&lb, "{d} {d}\n", .{ pid, start }) catch return;
    const f = std.fs.createFileAbsolute(path, .{ .mode = 0o600 }) catch return;
    defer f.close();
    f.writeAll(line) catch {};
}

/// The saved group id, if that group may still be ours.
fn loadNamedJob(name: []const u8) ?pid_t {
    var pb: [std.fs.max_path_bytes]u8 = undefined;
    const path = namedJobPath(&pb, name) orelse return null;
    var buf: [64]u8 = undefined;
    const data = std.fs.cwd().readFile(path, &buf) catch return null;
    var it = std.mem.tokenizeAny(u8, data, " \n");
    const pgid = std.fmt.parseInt(pid_t, it.next() orelse return null, 10) catch return null;
    const start = std.fmt.parseInt(u64, it.next() orelse return null, 10) catch return null;
    if (pgid <= 1) return null;
    // A live process with that PID that started at another time is not
    // ours (PID reuse): never touch it.
    if (startTime(pgid)) |now| if (start != 0 and now != start) return null;
    return pgid;
}

/// Kills the tree of a surviving job from a previous run.
pub fn killNamedJob(gpa: std.mem.Allocator, name: []const u8) bool {
    _ = gpa;
    const pgid = loadNamedJob(name) orelse return false;
    return std.c.kill(-pgid, posix.SIG.KILL) == 0;
}

/// True if a named job from a previous run still has processes.
pub fn namedJobAlive(gpa: std.mem.Allocator, name: []const u8) bool {
    _ = gpa;
    const pgid = loadNamedJob(name) orelse return false;
    var buf: [4]usize = undefined;
    return groupMembers(pgid, &buf).len > 0;
}

/// Appends `arg` quoted for /bin/sh (single quotes; ' becomes '\'').
pub fn appendQuotedArg(gpa: std.mem.Allocator, list: *std.ArrayList(u8), arg: []const u8) !void {
    if (list.items.len > 0) try list.append(gpa, ' ');
    const safe = arg.len > 0 and for (arg) |c| {
        if (!(std.ascii.isAlphanumeric(c) or std.mem.indexOfScalar(u8, "-_./:=@%+,", c) != null)) break false;
    } else true;
    if (safe) return list.appendSlice(gpa, arg);
    try list.append(gpa, '\'');
    for (arg) |c| {
        if (c == '\'') try list.appendSlice(gpa, "'\\''") else try list.append(gpa, c);
    }
    try list.append(gpa, '\'');
}

/// True if no process with this id is alive (or it exits within `ms`).
pub fn pidGone(pid: usize, ms: u32) bool {
    var waited: u32 = 0;
    while (true) {
        // Linux: a zombie counts as gone; macOS: only a missing process.
        const gone = if (os.is_linux) startTime(@intCast(pid)) == null else std.c.kill(@intCast(pid), 0) != 0;
        if (gone) return true;
        if (waited >= ms) return false;
        std.Thread.sleep(20 * std.time.ns_per_ms);
        waited += 20;
    }
}

// ---------------------------------------------------------------- tests

const testing = std.testing;

test "posix: captures output and exit code" {
    const job = try Job.start(testing.allocator, .{ .command_line = "echo hello; exit 3" });
    const r = try job.wait(10_000);
    defer testing.allocator.free(r.output);
    try testing.expectEqual(Outcome{ .exited = 3 }, r.outcome);
    try testing.expect(std.mem.startsWith(u8, r.output, "hello"));
}

/// sh -> (background sleep) + (foreground sleep): a three-process tree.
const tree_cmd = "sleep 60 & sleep 60; :";

fn waitForTree(job: *Job, buf: []usize) []usize {
    var tries: usize = 0;
    while (tries < 50) : (tries += 1) {
        const ids = job.processIds(buf);
        if (ids.len >= 3) return ids;
        std.Thread.sleep(100 * std.time.ns_per_ms);
    }
    return job.processIds(buf);
}

test "posix: cancel kills the whole process tree" {
    const job = try Job.start(testing.allocator, .{ .command_line = tree_cmd });
    var buf: [64]usize = undefined;
    const ids = waitForTree(job, &buf);
    try testing.expect(ids.len >= 3);
    var saved: [64]usize = undefined;
    @memcpy(saved[0..ids.len], ids);
    const canceller = try std.Thread.spawn(.{}, Job.cancel, .{job});
    canceller.join();
    var timer = try std.time.Timer.start();
    const r = try job.wait(60_000);
    defer testing.allocator.free(r.output);
    try testing.expectEqual(Outcome.cancelled, r.outcome);
    try testing.expect(timer.read() < 5 * std.time.ns_per_s);
    for (saved[0..ids.len]) |pid| try testing.expect(pidGone(pid, 3000));
}

test "posix: timeout kills the whole process tree" {
    const job = try Job.start(testing.allocator, .{ .command_line = tree_cmd });
    var buf: [64]usize = undefined;
    const ids = waitForTree(job, &buf);
    try testing.expect(ids.len >= 3);
    var saved: [64]usize = undefined;
    @memcpy(saved[0..ids.len], ids);
    const r = try job.wait(500);
    defer testing.allocator.free(r.output);
    try testing.expectEqual(Outcome.timed_out, r.outcome);
    for (saved[0..ids.len]) |pid| try testing.expect(pidGone(pid, 3000));
}

test "posix: a background grandchild cannot stall the reply" {
    const job = try Job.start(testing.allocator, .{ .command_line = "sleep 60 &" });
    var timer = try std.time.Timer.start();
    const r = try job.wait(30_000);
    defer testing.allocator.free(r.output);
    try testing.expect(r.outcome == .exited);
    try testing.expect(timer.read() < 10 * std.time.ns_per_s);
}

test "posix: quoting for sh" {
    var list: std.ArrayList(u8) = .empty;
    defer list.deinit(testing.allocator);
    try appendQuotedArg(testing.allocator, &list, "/usr/bin/ngrok");
    try appendQuotedArg(testing.allocator, &list, "it's a b");
    try appendQuotedArg(testing.allocator, &list, "");
    try testing.expectEqualStrings("/usr/bin/ngrok 'it'\\''s a b' ''", list.items);
    const cmd = try std.fmt.allocPrint(testing.allocator, "printf %s {s}", .{list.items[15..]});
    defer testing.allocator.free(cmd);
    const job = try Job.start(testing.allocator, .{ .command_line = cmd });
    const r = try job.wait(10_000);
    defer testing.allocator.free(r.output);
    try testing.expectEqualStrings("it's a b", r.output);
}

test "posix: capped output counts dropped bytes" {
    const job = try Job.start(testing.allocator, .{ .command_line = "i=0; while [ $i -lt 200 ]; do echo 0123456789; i=$((i+1)); done", .output = .{ .capped = 100 } });
    const r = try job.wait(30_000);
    defer testing.allocator.free(r.output);
    try testing.expectEqual(@as(usize, 100), r.output.len);
    try testing.expect(r.dropped > 1000);
}

test "posix: external cancel event" {
    const ev = try os.eventCreate();
    defer os.eventDestroy(ev);
    os.eventSet(ev);
    const job = try Job.start(testing.allocator, .{ .command_line = tree_cmd });
    const o = job.waitExit(30_000, ev);
    try testing.expectEqual(Outcome.cancelled, o);
    const r = try job.finish(o);
    testing.allocator.free(r.output);
}

test "posix: survivor: output file, not killed on close, found again by name" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try tmp.dir.realpathAlloc(testing.allocator, ".");
    defer testing.allocator.free(dir);
    const log_path = try std.fs.path.join(testing.allocator, &.{ dir, "out.log" });
    defer testing.allocator.free(log_path);
    const name = "Local\\DevSpace-test-survivor-posix";
    const job = try Job.start(testing.allocator, .{
        .command_line = "echo hello; sleep 60",
        .kill_on_close = false,
        .job_name = name,
        .output_file = log_path,
    });
    var tries: usize = 0;
    while (job.totalOutput() == 0 and tries < 100) : (tries += 1) std.Thread.sleep(50 * std.time.ns_per_ms);
    const pid = job.pid;
    job.detach();
    try testing.expect(namedJobAlive(testing.allocator, name));
    const chunk = try readOutputFile(testing.allocator, log_path, 0, 1024);
    defer testing.allocator.free(chunk.data);
    try testing.expect(std.mem.startsWith(u8, chunk.data, "hello"));
    try testing.expect(killNamedJob(testing.allocator, name));
    var st: c_int = 0;
    _ = std.c.waitpid(pid, &st, 0); // our child: reap it (bounded: it was just killed)
    tries = 0;
    while (namedJobAlive(testing.allocator, name) and tries < 100) : (tries += 1) std.Thread.sleep(50 * std.time.ns_per_ms);
    try testing.expect(!namedJobAlive(testing.allocator, name));
}

test "posix: extra environment variables reach the child" {
    const gpa = std.testing.allocator;
    const job = try Job.start(gpa, .{ .command_line = "echo $DEVSPACE_TEST_ENV", .extra_env = &.{.{ "DEVSPACE_TEST_ENV", "hello-env" }} });
    _ = job.waitExit(10_000, null);
    const r = try job.finish(.{ .exited = 0 });
    defer gpa.free(r.output);
    try std.testing.expect(std.mem.indexOf(u8, r.output, "hello-env") != null);
}
