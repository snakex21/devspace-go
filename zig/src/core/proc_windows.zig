//! Process runner for Windows: every command runs in its own job object, so
//! cancel or timeout kills the whole process tree (grandchildren included).
//!
//! * The process is created suspended, assigned to the job, then resumed:
//!   nothing it spawns can escape before the job exists.
//! * JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE: if DevSpace itself dies, the job
//!   handle closes and Windows kills the tree.
//! * stdout+stderr share one pipe; only the pipe ends meant for the child are
//!   inherited (PROC_THREAD_ATTRIBUTE_HANDLE_LIST), so parallel commands never
//!   leak each other's pipe handles (a classic cause of hangs).
//! * When the main process exits, leftovers in the job are terminated, so a
//!   background grandchild cannot keep the pipe open and stall the reply.

const std = @import("std");
const builtin = @import("builtin");
const windows = std.os.windows;
const HANDLE = windows.HANDLE;
const BOOL = windows.BOOL;
const DWORD = windows.DWORD;

extern "kernel32" fn CreateJobObjectW(?*anyopaque, ?[*:0]const u16) callconv(.winapi) ?HANDLE;
extern "kernel32" fn SetInformationJobObject(HANDLE, c_int, *const anyopaque, DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn AssignProcessToJobObject(HANDLE, HANDLE) callconv(.winapi) BOOL;
extern "kernel32" fn TerminateJobObject(HANDLE, c_uint) callconv(.winapi) BOOL;
extern "kernel32" fn QueryInformationJobObject(HANDLE, c_int, *anyopaque, DWORD, ?*DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn CreateProcessW(?[*:0]const u16, ?[*:0]u16, ?*anyopaque, ?*anyopaque, BOOL, DWORD, ?*anyopaque, ?[*:0]const u16, *STARTUPINFOEXW, *windows.PROCESS_INFORMATION) callconv(.winapi) BOOL;
extern "kernel32" fn ResumeThread(HANDLE) callconv(.winapi) DWORD;
extern "kernel32" fn TerminateProcess(HANDLE, c_uint) callconv(.winapi) BOOL;
extern "kernel32" fn InitializeProcThreadAttributeList(?*anyopaque, DWORD, DWORD, *usize) callconv(.winapi) BOOL;
extern "kernel32" fn UpdateProcThreadAttribute(*anyopaque, DWORD, usize, *const anyopaque, usize, ?*anyopaque, ?*usize) callconv(.winapi) BOOL;
extern "kernel32" fn DeleteProcThreadAttributeList(*anyopaque) callconv(.winapi) void;
extern "kernel32" fn CreatePipe(*HANDLE, *HANDLE, ?*const windows.SECURITY_ATTRIBUTES, DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn WaitForMultipleObjects(DWORD, [*]const HANDLE, BOOL, DWORD) callconv(.winapi) DWORD;
extern "kernel32" fn WaitForSingleObject(HANDLE, DWORD) callconv(.winapi) DWORD;
extern "kernel32" fn CreateEventW(?*anyopaque, BOOL, BOOL, ?[*:0]const u16) callconv(.winapi) ?HANDLE;
extern "kernel32" fn SetEvent(HANDLE) callconv(.winapi) BOOL;
extern "kernel32" fn GetExitCodeProcess(HANDLE, *DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn OpenProcess(DWORD, BOOL, DWORD) callconv(.winapi) ?HANDLE;

const STARTUPINFOEXW = extern struct {
    StartupInfo: windows.STARTUPINFOW,
    lpAttributeList: ?*anyopaque,
};

const JOBOBJECT_BASIC_LIMIT_INFORMATION = extern struct {
    PerProcessUserTimeLimit: i64 = 0,
    PerJobUserTimeLimit: i64 = 0,
    LimitFlags: u32 = 0,
    MinimumWorkingSetSize: usize = 0,
    MaximumWorkingSetSize: usize = 0,
    ActiveProcessLimit: u32 = 0,
    Affinity: usize = 0,
    PriorityClass: u32 = 0,
    SchedulingClass: u32 = 0,
};
const IO_COUNTERS = extern struct { r: u64 = 0, w: u64 = 0, o: u64 = 0, rt: u64 = 0, wt: u64 = 0, ot: u64 = 0 };
const JOBOBJECT_EXTENDED_LIMIT_INFORMATION = extern struct {
    BasicLimitInformation: JOBOBJECT_BASIC_LIMIT_INFORMATION = .{},
    IoInfo: IO_COUNTERS = .{},
    ProcessMemoryLimit: usize = 0,
    JobMemoryLimit: usize = 0,
    PeakProcessMemoryUsed: usize = 0,
    PeakJobMemoryUsed: usize = 0,
};
comptime {
    if (builtin.os.tag == .windows and @sizeOf(usize) == 8) {
        std.debug.assert(@sizeOf(JOBOBJECT_EXTENDED_LIMIT_INFORMATION) == 144);
    }
}

const JobObjectBasicProcessIdList: c_int = 3;
const JobObjectExtendedLimitInformation: c_int = 9;
const JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE: u32 = 0x2000;
const CREATE_SUSPENDED: DWORD = 0x4;
const CREATE_UNICODE_ENVIRONMENT: DWORD = 0x400;
const CREATE_NEW_PROCESS_GROUP: DWORD = 0x200;
const CREATE_NO_WINDOW: DWORD = 0x08000000;
const EXTENDED_STARTUPINFO_PRESENT: DWORD = 0x00080000;
const STARTF_USESTDHANDLES: DWORD = 0x100;
const PROC_THREAD_ATTRIBUTE_HANDLE_LIST: usize = 0x20002;
const WAIT_OBJECT_0: DWORD = 0;
const WAIT_TIMEOUT: DWORD = 258;
const SYNCHRONIZE: DWORD = 0x00100000;
const PROCESS_QUERY_LIMITED_INFORMATION: DWORD = 0x1000;

pub const Outcome = union(enum) {
    exited: u32,
    timed_out,
    cancelled,
};

pub const Result = struct {
    outcome: Outcome,
    /// Captured stdout+stderr (capped mode: the first bytes; ring mode: the last).
    output: []u8,
    /// Bytes not kept.
    dropped: u64,
    truncated: bool,
};

pub const OutputMode = union(enum) {
    /// Keep the first N bytes, count the rest (foreground commands).
    capped: usize,
    /// Keep the last N bytes with absolute offsets (background jobs).
    ring: usize,
};

pub const Options = struct {
    /// Full command line (already quoted, see `appendQuotedArg`).
    command_line: []const u8,
    cwd: ?[]const u8 = null,
    output: OutputMode = .{ .capped = 1024 * 1024 },
    /// Kill the tree when the last job handle closes (DevSpace exits or
    /// crashes). False only for background jobs marked to survive.
    kill_on_close: bool = true,
    /// Named job object (`Local\...`), so a surviving job can be re-opened
    /// after a restart.
    job_name: ?[]const u8 = null,
    /// Send stdout+stderr to this file instead of a pipe (survivors: the
    /// output stays readable after DevSpace restarts, and the child never
    /// writes into a closed pipe). `output` is ignored.
    output_file: ?[]const u8 = null,
    /// Extra environment variables (NAME, value) on top of DevSpace's own,
    /// e.g. a secret that must not appear on the command line.
    extra_env: []const [2][]const u8 = &.{},
};

/// The current environment plus `extra` as a CreateProcessW UTF-16 block.
fn environmentBlock(gpa: std.mem.Allocator, extra: []const [2][]const u8) ![]u16 {
    var out: std.ArrayList(u16) = .empty;
    errdefer out.deinit(gpa);
    const cur = GetEnvironmentStringsW() orelse return error.Unexpected;
    defer _ = FreeEnvironmentStringsW(cur);
    var i: usize = 0;
    while (cur[i] != 0) {
        const start = i;
        while (cur[i] != 0) i += 1;
        const entry = cur[start..i];
        i += 1;
        var replaced = false;
        for (extra) |kv| {
            const eq = std.mem.indexOfScalarPos(u16, entry, 1, '=') orelse entry.len;
            var name_buf: [256]u16 = undefined;
            const n = std.unicode.wtf8ToWtf16Le(&name_buf, kv[0]) catch continue;
            if (eq == n and std.mem.eql(u16, entry[0..eq], name_buf[0..n])) replaced = true;
        }
        if (!replaced) {
            try out.appendSlice(gpa, entry);
            try out.append(gpa, 0);
        }
    }
    for (extra) |kv| {
        const w = try std.unicode.wtf8ToWtf16LeAlloc(gpa, kv[0]);
        defer gpa.free(w);
        const v = try std.unicode.wtf8ToWtf16LeAlloc(gpa, kv[1]);
        defer gpa.free(v);
        try out.appendSlice(gpa, w);
        try out.append(gpa, '=');
        try out.appendSlice(gpa, v);
        try out.append(gpa, 0);
    }
    try out.append(gpa, 0);
    return out.toOwnedSlice(gpa);
}

extern "kernel32" fn GetEnvironmentStringsW() callconv(.winapi) ?[*:0]u16;
extern "kernel32" fn FreeEnvironmentStringsW([*:0]u16) callconv(.winapi) BOOL;

/// Output buffer shared by the reader thread and readers.
const Output = struct {
    mutex: std.Thread.Mutex = .{},
    mode: OutputMode,
    buf: []u8,
    /// capped: bytes kept; ring: unused.
    len: usize = 0,
    /// Total bytes produced by the process.
    total: u64 = 0,

    fn append(o: *Output, data: []const u8) void {
        o.mutex.lock();
        defer o.mutex.unlock();
        switch (o.mode) {
            .capped => {
                const take = @min(o.buf.len - o.len, data.len);
                @memcpy(o.buf[o.len .. o.len + take], data[0..take]);
                o.len += take;
            },
            .ring => {
                const cap = o.buf.len;
                var src = data;
                if (src.len > cap) src = src[src.len - cap ..];
                var pos: usize = @intCast((o.total + (data.len - src.len)) % cap);
                while (src.len > 0) {
                    const n = @min(cap - pos, src.len);
                    @memcpy(o.buf[pos .. pos + n], src[0..n]);
                    src = src[n..];
                    pos = (pos + n) % cap;
                }
            },
        }
        o.total += data.len;
    }

    /// Ring read from absolute `offset`: data, the next offset, bytes lost.
    fn readFrom(o: *Output, a: std.mem.Allocator, offset: u64, max: usize) !OutputChunk {
        o.mutex.lock();
        defer o.mutex.unlock();
        const cap: u64 = o.buf.len;
        const kept: u64 = switch (o.mode) {
            .capped => o.len,
            .ring => @min(o.total, cap),
        };
        const start: u64 = switch (o.mode) {
            .capped => 0,
            .ring => o.total - kept,
        };
        const end: u64 = start + kept;
        const from = @max(offset, start);
        const dropped = from - @min(offset, from);
        if (from >= end) return .{ .data = &.{}, .next = @max(offset, end), .dropped = dropped };
        const n: usize = @intCast(@min(end - from, max));
        const out = try a.alloc(u8, n);
        switch (o.mode) {
            .capped => @memcpy(out, o.buf[@intCast(from)..][0..n]),
            .ring => {
                var pos: usize = @intCast(from % cap);
                var w: usize = 0;
                while (w < n) {
                    const k = @min(o.buf.len - pos, n - w);
                    @memcpy(out[w .. w + k], o.buf[pos .. pos + k]);
                    w += k;
                    pos = (pos + k) % o.buf.len;
                }
            },
        }
        return .{ .data = out, .next = from + n, .dropped = dropped };
    }
};

pub const Job = struct {
    gpa: std.mem.Allocator,
    job: HANDLE,
    process: HANDLE,
    pid: u32,
    cancel_event: HANDLE,
    reader_done: HANDLE,
    out_read: HANDLE,
    reader: std.Thread,
    out: Output,
    kill_on_close: bool,
    /// Owned path when output goes to a file.
    out_path: ?[]u8 = null,

    /// Starts the command. Finish with `wait`, or `waitExit` + `finish`.
    pub fn start(gpa: std.mem.Allocator, opts: Options) !*Job {
        const name_w: ?[:0]u16 = if (opts.job_name) |n| try std.unicode.utf8ToUtf16LeAllocZ(gpa, n) else null;
        defer if (name_w) |n| gpa.free(n);
        const job = CreateJobObjectW(null, if (name_w) |n| n.ptr else null) orelse return error.CreateJobFailed;
        errdefer windows.CloseHandle(job);
        if (opts.kill_on_close) {
            var limits: JOBOBJECT_EXTENDED_LIMIT_INFORMATION = .{};
            limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
            if (SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits, @sizeOf(@TypeOf(limits))) == 0)
                return error.SetJobInfoFailed;
        }

        const sa: windows.SECURITY_ATTRIBUTES = .{ .nLength = @sizeOf(windows.SECURITY_ATTRIBUTES), .lpSecurityDescriptor = null, .bInheritHandle = 1 };
        var out_r: HANDLE = windows.INVALID_HANDLE_VALUE;
        var out_w: HANDLE = undefined;
        if (opts.output_file) |path| {
            const pw = try std.unicode.wtf8ToWtf16LeAllocZ(gpa, path);
            defer gpa.free(pw);
            // FILE_APPEND_DATA | SYNCHRONIZE; shared so readers can follow it.
            out_w = CreateFileW(pw.ptr, 0x0004 | 0x00100000, 0x7, &sa, 2, 0x80, null);
            if (out_w == windows.INVALID_HANDLE_VALUE) return error.OutputFileFailed;
        } else {
            if (CreatePipe(&out_r, &out_w, &sa, 0) == 0) return error.PipeFailed;
            try windows.SetHandleInformation(out_r, windows.HANDLE_FLAG_INHERIT, 0);
        }
        errdefer if (out_r != windows.INVALID_HANDLE_VALUE) windows.CloseHandle(out_r);
        var out_w_open = true;
        defer if (out_w_open) windows.CloseHandle(out_w);
        // stdin: a pipe whose write end is closed at once -> immediate EOF.
        var in_r: HANDLE = undefined;
        var in_w: HANDLE = undefined;
        if (CreatePipe(&in_r, &in_w, &sa, 0) == 0) return error.PipeFailed;
        defer windows.CloseHandle(in_r);
        windows.CloseHandle(in_w);

        // Inherit exactly these two handles.
        var attr_size: usize = 0;
        _ = InitializeProcThreadAttributeList(null, 1, 0, &attr_size);
        const attr_mem = try gpa.alignedAlloc(u8, .of(usize), attr_size);
        defer gpa.free(attr_mem);
        if (InitializeProcThreadAttributeList(attr_mem.ptr, 1, 0, &attr_size) == 0) return error.AttrListFailed;
        defer DeleteProcThreadAttributeList(attr_mem.ptr);
        const inherit = [_]HANDLE{ in_r, out_w };
        if (UpdateProcThreadAttribute(attr_mem.ptr, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST, @ptrCast(&inherit), @sizeOf(@TypeOf(inherit)), null, null) == 0)
            return error.AttrListFailed;

        var si: STARTUPINFOEXW = .{
            .StartupInfo = std.mem.zeroes(windows.STARTUPINFOW),
            .lpAttributeList = attr_mem.ptr,
        };
        si.StartupInfo.cb = @sizeOf(STARTUPINFOEXW);
        si.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
        si.StartupInfo.hStdInput = in_r;
        si.StartupInfo.hStdOutput = out_w;
        si.StartupInfo.hStdError = out_w;

        const cmd_w = try std.unicode.utf8ToUtf16LeAllocZ(gpa, opts.command_line);
        defer gpa.free(cmd_w);
        const cwd_w: ?[:0]u16 = if (opts.cwd) |c| try std.unicode.utf8ToUtf16LeAllocZ(gpa, c) else null;
        defer if (cwd_w) |c| gpa.free(c);

        var pi: windows.PROCESS_INFORMATION = undefined;
        const flags = CREATE_SUSPENDED | CREATE_UNICODE_ENVIRONMENT | CREATE_NEW_PROCESS_GROUP | CREATE_NO_WINDOW | EXTENDED_STARTUPINFO_PRESENT;
        const env_block: ?[]u16 = if (opts.extra_env.len > 0) try environmentBlock(gpa, opts.extra_env) else null;
        defer if (env_block) |e| {
            @memset(e, 0); // may hold a secret
            gpa.free(e);
        };
        if (CreateProcessW(null, cmd_w.ptr, null, null, 1, flags, if (env_block) |e| @ptrCast(e.ptr) else null, if (cwd_w) |c| c.ptr else null, &si, &pi) == 0)
            return error.CreateProcessFailed;
        defer windows.CloseHandle(pi.hThread);
        if (AssignProcessToJobObject(job, pi.hProcess) == 0) {
            _ = TerminateProcess(pi.hProcess, 1);
            windows.CloseHandle(pi.hProcess);
            return error.AssignJobFailed;
        }
        if (!opts.kill_on_close and opts.job_name != null) {
            // A job object (and its name) lives only while someone holds a
            // handle. Give the survivor's main process one, so a later
            // DevSpace run can open the job by name and stop the tree.
            var dup: HANDLE = undefined;
            _ = DuplicateHandle(windows.GetCurrentProcess(), job, pi.hProcess, &dup, 0, 0, 2); // DUPLICATE_SAME_ACCESS
        }
        _ = ResumeThread(pi.hThread);
        windows.CloseHandle(out_w); // only the child holds the write end now
        out_w_open = false;

        const cancel_event = CreateEventW(null, 1, 0, null) orelse return error.EventFailed;
        const reader_done = CreateEventW(null, 1, 0, null) orelse return error.EventFailed;
        const cap = switch (opts.output) {
            .capped => |n| n,
            .ring => |n| n,
        };
        const self = try gpa.create(Job);
        self.* = .{
            .gpa = gpa,
            .job = job,
            .process = pi.hProcess,
            .pid = pi.dwProcessId,
            .cancel_event = cancel_event,
            .reader_done = reader_done,
            .out_read = out_r,
            .reader = undefined,
            .out = .{ .mode = opts.output, .buf = try gpa.alloc(u8, cap) },
            .kill_on_close = opts.kill_on_close,
            .out_path = if (opts.output_file) |p| try gpa.dupe(u8, p) else null,
        };
        if (opts.output_file != null) {
            _ = SetEvent(reader_done);
            self.reader = try std.Thread.spawn(.{ .stack_size = 16 * 1024 }, noop, .{});
        } else {
            self.reader = try std.Thread.spawn(.{ .stack_size = 64 * 1024 }, readLoop, .{self});
        }
        return self;
    }

    fn noop() void {}

    fn readLoop(self: *Job) void {
        defer _ = SetEvent(self.reader_done);
        var buf: [8192]u8 = undefined;
        while (true) {
            const n = windows.ReadFile(self.out_read, &buf, null) catch break;
            if (n == 0) break;
            self.out.append(buf[0..n]);
        }
    }

    /// Thread-safe; may be called from any thread (e.g. when the HTTP request
    /// that started the command is cancelled).
    pub fn cancel(self: *Job) void {
        _ = SetEvent(self.cancel_event);
    }

    /// Kills the whole tree now.
    pub fn kill(self: *Job) void {
        _ = TerminateJobObject(self.job, 1);
    }

    pub fn running(self: *Job) bool {
        return WaitForSingleObject(self.process, 0) == WAIT_TIMEOUT;
    }

    pub fn exitCode(self: *Job) ?u32 {
        if (self.running()) return null;
        var code: DWORD = 0;
        _ = GetExitCodeProcess(self.process, &code);
        return code;
    }

    /// Process IDs currently in the job (for diagnostics and tests).
    pub fn processIds(self: *Job, out: []usize) []usize {
        var info: extern struct { assigned: u32, listed: u32, ids: [64]usize } = undefined;
        if (QueryInformationJobObject(self.job, JobObjectBasicProcessIdList, &info, @sizeOf(@TypeOf(info)), null) == 0) return out[0..0];
        const n = @min(@min(info.listed, 64), out.len);
        @memcpy(out[0..n], info.ids[0..n]);
        return out[0..n];
    }

    /// Waits for the main process to exit, the timeout, `cancel`, or the
    /// optional external event. Kills nothing.
    pub fn waitExit(self: *Job, timeout_ms: u32, external_cancel: ?HANDLE) Outcome {
        var handles = [_]HANDLE{ self.process, self.cancel_event, self.cancel_event };
        if (external_cancel) |h| handles[2] = h;
        const r = WaitForMultipleObjects(3, &handles, 0, timeout_ms);
        return switch (r) {
            WAIT_OBJECT_0 => .{ .exited = self.exitCode() orelse 0 },
            WAIT_OBJECT_0 + 1, WAIT_OBJECT_0 + 2 => .cancelled,
            WAIT_TIMEOUT => .timed_out,
            else => .cancelled,
        };
    }

    /// Reads ring output from an absolute offset (background jobs).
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

    /// Waits until every process holding the output pipe has exited (the
    /// shell and anything it left running). False on timeout.
    pub fn waitOutputClosed(self: *Job, timeout_ms: u32) bool {
        return WaitForSingleObject(self.reader_done, timeout_ms) == WAIT_OBJECT_0;
    }

    /// Number of processes still in the job.
    pub fn activeProcesses(self: *Job) u32 {
        var info: extern struct { assigned: u32, listed: u32, ids: [1]usize } = undefined;
        if (QueryInformationJobObject(self.job, JobObjectBasicProcessIdList, &info, @sizeOf(@TypeOf(info)), null) == 0) return 0;
        return info.assigned;
    }

    /// Ends the job: kills leftovers (unless it is a survivor that is still
    /// running and `keep_running`), joins the reader with a bounded wait,
    /// returns the captured output and frees the Job.
    pub fn finish(self: *Job, outcome: Outcome) !Result {
        _ = TerminateJobObject(self.job, 1);
        _ = WaitForSingleObject(self.process, 10_000);
        var final = outcome;
        if (final == .exited) final = .{ .exited = self.exitCode() orelse 1 };
        // R0.1: bounded join. All writers are dead, so the pipe closes; if a
        // stray handle keeps it open, cancel the blocking read.
        if (WaitForSingleObject(self.reader_done, 5_000) != WAIT_OBJECT_0) {
            _ = CancelSynchronousIo(self.reader.getHandle());
            _ = WaitForSingleObject(self.reader_done, 5_000);
        }
        self.reader.join(); // bounded: reader_done was awaited (5 s + CancelSynchronousIo) above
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

    /// Frees the Job without killing anything that survives (`kill_on_close`
    /// false). Used for surviving background jobs at DevSpace exit.
    pub fn detach(self: *Job) void {
        if (WaitForSingleObject(self.reader_done, 0) != WAIT_OBJECT_0) {
            _ = CancelSynchronousIo(self.reader.getHandle());
            _ = WaitForSingleObject(self.reader_done, 5_000);
        }
        self.reader.join(); // bounded: reader_done was awaited (5 s + CancelSynchronousIo) above
        self.release();
    }

    fn release(self: *Job) void {
        if (self.out_read != windows.INVALID_HANDLE_VALUE) windows.CloseHandle(self.out_read);
        if (self.out_path) |p| self.gpa.free(p);
        windows.CloseHandle(self.cancel_event);
        windows.CloseHandle(self.reader_done);
        windows.CloseHandle(self.process);
        windows.CloseHandle(self.job);
        self.gpa.free(self.out.buf);
        self.gpa.destroy(self);
    }

    /// Waits for exit, timeout or cancel; then kills the tree (leftovers
    /// included) and returns the output. Frees the Job.
    pub fn wait(self: *Job, timeout_ms: u32) !Result {
        return self.finish(self.waitExit(timeout_ms, null));
    }
};

pub const OutputChunk = struct { data: []u8, next: u64, dropped: u64 };

/// Reads job output from a file (survivors, also after a restart).
pub fn readOutputFile(a: std.mem.Allocator, path: []const u8, offset: u64, max: usize) !OutputChunk {
    var f = std.fs.cwd().openFile(path, .{}) catch return .{ .data = &.{}, .next = offset, .dropped = 0 };
    defer f.close();
    const size = (try f.stat()).size;
    if (offset >= size) return .{ .data = &.{}, .next = offset, .dropped = 0 };
    const n: usize = @intCast(@min(size - offset, max));
    const buf = try a.alloc(u8, n);
    const got = try f.preadAll(buf, offset);
    return .{ .data = buf[0..got], .next = offset + got, .dropped = 0 };
}

extern "kernel32" fn CreateFileW([*:0]const u16, DWORD, DWORD, ?*const windows.SECURITY_ATTRIBUTES, DWORD, DWORD, ?HANDLE) callconv(.winapi) HANDLE;
extern "kernel32" fn DuplicateHandle(HANDLE, HANDLE, HANDLE, *HANDLE, DWORD, BOOL, DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn CancelSynchronousIo(HANDLE) callconv(.winapi) BOOL;

/// Kills the tree of a surviving job from a previous run (named job object).
pub fn killNamedJob(gpa: std.mem.Allocator, name: []const u8) bool {
    const w = std.unicode.utf8ToUtf16LeAllocZ(gpa, name) catch return false;
    defer gpa.free(w);
    const h = OpenJobObjectW(0x1F001F, 0, w.ptr) orelse return false; // JOB_OBJECT_ALL_ACCESS
    defer windows.CloseHandle(h);
    return TerminateJobObject(h, 1) != 0;
}
/// True if a named job from a previous run still has processes.
pub fn namedJobAlive(gpa: std.mem.Allocator, name: []const u8) bool {
    const w = std.unicode.utf8ToUtf16LeAllocZ(gpa, name) catch return false;
    defer gpa.free(w);
    const h = OpenJobObjectW(0x0004, 0, w.ptr) orelse return false; // JOB_OBJECT_QUERY
    defer windows.CloseHandle(h);
    var info: extern struct { assigned: u32, listed: u32, ids: [1]usize } = undefined;
    _ = QueryInformationJobObject(h, JobObjectBasicProcessIdList, &info, @sizeOf(@TypeOf(info)), null);
    return info.assigned > 0;
}
extern "kernel32" fn OpenJobObjectW(DWORD, BOOL, [*:0]const u16) callconv(.winapi) ?HANDLE;

/// Appends `arg` quoted for CommandLineToArgvW / the MSVC runtime
/// (same rules as Go's syscall.EscapeArg).
pub fn appendQuotedArg(gpa: std.mem.Allocator, list: *std.ArrayList(u8), arg: []const u8) !void {
    if (list.items.len > 0) try list.append(gpa, ' ');
    const needs = arg.len == 0 or std.mem.indexOfAny(u8, arg, " \t\"") != null;
    if (!needs) return list.appendSlice(gpa, arg);
    try list.append(gpa, '"');
    var backslashes: usize = 0;
    for (arg) |c| {
        if (c == '\\') {
            backslashes += 1;
            continue;
        }
        if (c == '"') try list.appendNTimes(gpa, '\\', backslashes * 2 + 1) else try list.appendNTimes(gpa, '\\', backslashes);
        backslashes = 0;
        try list.append(gpa, c);
    }
    try list.appendNTimes(gpa, '\\', backslashes * 2);
    try list.append(gpa, '"');
}

/// True if no process with this id is alive (or it exits within `ms`).
pub fn pidGone(pid: usize, ms: u32) bool {
    const h = OpenProcess(SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION, 0, @intCast(pid)) orelse return true;
    defer windows.CloseHandle(h);
    return WaitForSingleObject(h, ms) == WAIT_OBJECT_0;
}

// ---------------------------------------------------------------- tests

const testing = std.testing;

fn isWindows() bool {
    return builtin.os.tag == .windows;
}

test "captures output and exit code" {
    if (!isWindows()) return error.SkipZigTest;
    const job = try Job.start(testing.allocator, .{ .command_line = "cmd.exe /d /c echo hello& exit /b 3" });
    const r = try job.wait(10_000);
    defer testing.allocator.free(r.output);
    try testing.expectEqual(Outcome{ .exited = 3 }, r.outcome);
    try testing.expectEqual(@as(u64, 0), r.dropped);
    try testing.expect(std.mem.startsWith(u8, r.output, "hello"));
}

/// cmd -> (background ping) + (foreground ping): a three-process tree.
const tree_cmd = "cmd.exe /d /c \"start /b ping -n 60 127.0.0.1 >nul & ping -n 60 127.0.0.1 >nul\"";

fn waitForTree(job: *Job, buf: []usize) []usize {
    var tries: usize = 0;
    while (tries < 50) : (tries += 1) {
        const ids = job.processIds(buf);
        if (ids.len >= 3) return ids;
        std.Thread.sleep(100 * std.time.ns_per_ms);
    }
    return job.processIds(buf);
}

test "cancel kills the whole process tree" {
    if (!isWindows()) return error.SkipZigTest;
    const job = try Job.start(testing.allocator, .{ .command_line = tree_cmd });
    var buf: [64]usize = undefined;
    const ids = waitForTree(job, &buf);
    try testing.expect(ids.len >= 3);
    var saved: [64]usize = undefined;
    @memcpy(saved[0..ids.len], ids);

    // Cancel from another thread, as an aborted HTTP request would.
    const canceller = try std.Thread.spawn(.{}, Job.cancel, .{job});
    canceller.join();
    var timer = try std.time.Timer.start();
    const r = try job.wait(60_000);
    defer testing.allocator.free(r.output);
    try testing.expectEqual(Outcome.cancelled, r.outcome);
    try testing.expect(timer.read() < 5 * std.time.ns_per_s);
    for (saved[0..ids.len]) |pid| try testing.expect(pidGone(pid, 3000));
}

test "timeout kills the whole process tree" {
    if (!isWindows()) return error.SkipZigTest;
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

test "a background grandchild cannot stall the reply" {
    if (!isWindows()) return error.SkipZigTest;
    // The parent exits at once; ping keeps the inherited pipe open.
    const job = try Job.start(testing.allocator, .{ .command_line = "cmd.exe /d /c \"start /b ping -n 60 127.0.0.1\"" });
    var timer = try std.time.Timer.start();
    const r = try job.wait(30_000);
    defer testing.allocator.free(r.output);
    try testing.expect(r.outcome == .exited);
    try testing.expect(timer.read() < 10 * std.time.ns_per_s);
}

test "quoting matches EscapeArg" {
    var list: std.ArrayList(u8) = .empty;
    defer list.deinit(testing.allocator);
    try appendQuotedArg(testing.allocator, &list, "powershell.exe");
    try appendQuotedArg(testing.allocator, &list, "Write-Output \"a b\"");
    try appendQuotedArg(testing.allocator, &list, "C:\\x y\\");
    try testing.expectEqualStrings("powershell.exe \"Write-Output \\\"a b\\\"\" \"C:\\x y\\\\\"", list.items);
}

test "capped output counts dropped bytes" {
    if (!isWindows()) return error.SkipZigTest;
    const job = try Job.start(testing.allocator, .{ .command_line = "cmd.exe /d /c for /l %i in (1,1,200) do @echo 0123456789", .output = .{ .capped = 100 } });
    const r = try job.wait(30_000);
    defer testing.allocator.free(r.output);
    try testing.expectEqual(@as(usize, 100), r.output.len);
    try testing.expect(r.dropped > 1000);
}

test "ring output reads by offset" {
    if (!isWindows()) return error.SkipZigTest;
    const job = try Job.start(testing.allocator, .{ .command_line = "cmd.exe /d /c for /l %i in (1,1,200) do @echo 0123456789", .output = .{ .ring = 64 } });
    _ = job.waitExit(30_000, null);
    // Give the reader a moment to drain the pipe.
    _ = WaitForSingleObject(job.reader_done, 5_000);
    const total = job.totalOutput();
    try testing.expect(total > 64);
    const r = try job.readOutput(testing.allocator, 0, 1 << 20);
    defer testing.allocator.free(r.data);
    try testing.expectEqual(@as(usize, 64), r.data.len);
    try testing.expectEqual(total - 64, r.dropped);
    try testing.expectEqual(total, r.next);
    const empty = try job.readOutput(testing.allocator, r.next, 1 << 20);
    try testing.expectEqual(@as(usize, 0), empty.data.len);
    const res = try job.finish(.{ .exited = 0 });
    testing.allocator.free(res.output);
}

test "external cancel event" {
    if (!isWindows()) return error.SkipZigTest;
    const ev = CreateEventW(null, 1, 1, null).?; // already signalled
    defer windows.CloseHandle(ev);
    const job = try Job.start(testing.allocator, .{ .command_line = tree_cmd });
    const o = job.waitExit(30_000, ev);
    try testing.expectEqual(Outcome.cancelled, o);
    const r = try job.finish(o);
    testing.allocator.free(r.output);
}

test "survivor: output file, not killed on close, found again by name" {
    if (!isWindows()) return error.SkipZigTest;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try tmp.dir.realpathAlloc(testing.allocator, ".");
    defer testing.allocator.free(dir);
    const log_path = try std.fs.path.join(testing.allocator, &.{ dir, "out.log" });
    defer testing.allocator.free(log_path);
    const name = "Local\\DevSpace-test-survivor";
    const job = try Job.start(testing.allocator, .{
        .command_line = "cmd.exe /d /c \"echo hello & ping -n 60 127.0.0.1 >nul\"",
        .kill_on_close = false,
        .job_name = name,
        .output_file = log_path,
    });
    var tries: usize = 0;
    while (job.totalOutput() == 0 and tries < 100) : (tries += 1) std.Thread.sleep(50 * std.time.ns_per_ms);
    job.detach(); // all our handles closed; the tree keeps running
    try testing.expect(namedJobAlive(testing.allocator, name));
    const chunk = try readOutputFile(testing.allocator, log_path, 0, 1024);
    defer testing.allocator.free(chunk.data);
    try testing.expect(std.mem.startsWith(u8, chunk.data, "hello"));
    try testing.expect(killNamedJob(testing.allocator, name));
    tries = 0;
    while (namedJobAlive(testing.allocator, name) and tries < 100) : (tries += 1) std.Thread.sleep(50 * std.time.ns_per_ms);
    try testing.expect(!namedJobAlive(testing.allocator, name));
}

test "extra environment variables reach the child" {
    const gpa = std.testing.allocator;
    const job = try Job.start(gpa, .{ .command_line = "cmd.exe /d /c echo %DEVSPACE_TEST_ENV%", .extra_env = &.{.{ "DEVSPACE_TEST_ENV", "hello-env" }} });
    _ = job.waitExit(10_000, null);
    const r = try job.finish(.{ .exited = 0 });
    defer gpa.free(r.output);
    try std.testing.expect(std.mem.indexOf(u8, r.output, "hello-env") != null);
}
