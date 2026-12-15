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
const INFINITE: DWORD = 0xFFFFFFFF;
const SYNCHRONIZE: DWORD = 0x00100000;
const PROCESS_QUERY_LIMITED_INFORMATION: DWORD = 0x1000;

pub const Outcome = union(enum) {
    exited: u32,
    timed_out,
    cancelled,
};

pub const Result = struct {
    outcome: Outcome,
    /// Captured stdout+stderr (first `max_output` bytes).
    output: []u8,
    truncated: bool,
};

pub const Options = struct {
    /// Full command line (already quoted, see `appendQuotedArg`).
    command_line: []const u8,
    cwd: ?[]const u8 = null,
    max_output: usize = 1024 * 1024,
};

pub const Job = struct {
    gpa: std.mem.Allocator,
    job: HANDLE,
    process: HANDLE,
    pid: u32,
    cancel_event: HANDLE,
    out_read: HANDLE,
    reader: std.Thread,
    mutex: std.Thread.Mutex = .{},
    output: std.ArrayList(u8) = .empty,
    truncated: bool = false,
    max_output: usize,

    /// Starts the command. The returned Job must be finished with `wait`.
    pub fn start(gpa: std.mem.Allocator, opts: Options) !*Job {
        const job = CreateJobObjectW(null, null) orelse return error.CreateJobFailed;
        errdefer windows.CloseHandle(job);
        var limits: JOBOBJECT_EXTENDED_LIMIT_INFORMATION = .{};
        limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
        if (SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits, @sizeOf(@TypeOf(limits))) == 0)
            return error.SetJobInfoFailed;

        const sa: windows.SECURITY_ATTRIBUTES = .{ .nLength = @sizeOf(windows.SECURITY_ATTRIBUTES), .lpSecurityDescriptor = null, .bInheritHandle = 1 };
        var out_r: HANDLE = undefined;
        var out_w: HANDLE = undefined;
        if (CreatePipe(&out_r, &out_w, &sa, 0) == 0) return error.PipeFailed;
        errdefer windows.CloseHandle(out_r);
        var out_w_open = true;
        defer if (out_w_open) windows.CloseHandle(out_w);
        try windows.SetHandleInformation(out_r, windows.HANDLE_FLAG_INHERIT, 0);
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
        if (CreateProcessW(null, cmd_w.ptr, null, null, 1, flags, null, if (cwd_w) |c| c.ptr else null, &si, &pi) == 0)
            return error.CreateProcessFailed;
        defer windows.CloseHandle(pi.hThread);
        if (AssignProcessToJobObject(job, pi.hProcess) == 0) {
            _ = TerminateProcess(pi.hProcess, 1);
            windows.CloseHandle(pi.hProcess);
            return error.AssignJobFailed;
        }
        _ = ResumeThread(pi.hThread);
        windows.CloseHandle(out_w); // only the child holds the write end now
        out_w_open = false;

        const cancel_event = CreateEventW(null, 1, 0, null) orelse return error.EventFailed;
        const self = try gpa.create(Job);
        self.* = .{
            .gpa = gpa,
            .job = job,
            .process = pi.hProcess,
            .pid = pi.dwProcessId,
            .cancel_event = cancel_event,
            .out_read = out_r,
            .reader = undefined,
            .max_output = opts.max_output,
        };
        self.reader = try std.Thread.spawn(.{ .stack_size = 64 * 1024 }, readLoop, .{self});
        return self;
    }

    fn readLoop(self: *Job) void {
        var buf: [8192]u8 = undefined;
        while (true) {
            const n = windows.ReadFile(self.out_read, &buf, null) catch break;
            if (n == 0) break;
            self.mutex.lock();
            defer self.mutex.unlock();
            const room = self.max_output -| self.output.items.len;
            const take = @min(room, n);
            self.output.appendSlice(self.gpa, buf[0..take]) catch {};
            if (take < n) self.truncated = true;
        }
    }

    /// Thread-safe; may be called from any thread (e.g. when the HTTP request
    /// that started the command is cancelled).
    pub fn cancel(self: *Job) void {
        _ = SetEvent(self.cancel_event);
    }

    /// Process IDs currently in the job (for diagnostics and tests).
    pub fn processIds(self: *Job, out: []usize) []usize {
        var info: extern struct { assigned: u32, listed: u32, ids: [64]usize } = undefined;
        if (QueryInformationJobObject(self.job, JobObjectBasicProcessIdList, &info, @sizeOf(@TypeOf(info)), null) == 0) return out[0..0];
        const n = @min(@min(info.listed, 64), out.len);
        @memcpy(out[0..n], info.ids[0..n]);
        return out[0..n];
    }

    /// Waits for exit, timeout or cancel; on the last two kills the tree.
    /// Always terminates leftovers, joins the reader and frees the Job.
    pub fn wait(self: *Job, timeout_ms: u32) !Result {
        const handles = [_]HANDLE{ self.process, self.cancel_event };
        const r = WaitForMultipleObjects(2, &handles, 0, timeout_ms);
        var outcome: Outcome = switch (r) {
            WAIT_OBJECT_0 => .{ .exited = 0 },
            WAIT_OBJECT_0 + 1 => .cancelled,
            WAIT_TIMEOUT => .timed_out,
            else => .cancelled,
        };
        _ = TerminateJobObject(self.job, 1);
        _ = WaitForSingleObject(self.process, INFINITE);
        if (outcome == .exited) {
            var code: DWORD = 0;
            _ = GetExitCodeProcess(self.process, &code);
            outcome = .{ .exited = code };
        }
        self.reader.join();
        const out = try self.output.toOwnedSlice(self.gpa);
        const result: Result = .{ .outcome = outcome, .output = out, .truncated = self.truncated };
        windows.CloseHandle(self.out_read);
        windows.CloseHandle(self.cancel_event);
        windows.CloseHandle(self.process);
        windows.CloseHandle(self.job);
        self.gpa.destroy(self);
        return result;
    }
};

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
