//! Types shared by the per-OS process runners (proc_windows.zig,
//! proc_posix.zig): options, outcomes and the captured-output buffer.

const std = @import("std");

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
    /// Full command line (already quoted, see `appendQuotedArg`). POSIX:
    /// run by `/bin/sh -c`.
    command_line: []const u8,
    cwd: ?[]const u8 = null,
    output: OutputMode = .{ .capped = 1024 * 1024 },
    /// Kill the tree when the last job handle closes (DevSpace exits or
    /// crashes). False only for background jobs marked to survive.
    kill_on_close: bool = true,
    /// Named job object (`Local\...`), so a surviving job can be re-opened
    /// after a restart. POSIX: the process group id is kept in a file.
    job_name: ?[]const u8 = null,
    /// Send stdout+stderr to this file instead of a pipe (survivors: the
    /// output stays readable after DevSpace restarts, and the child never
    /// writes into a closed pipe). `output` is ignored.
    output_file: ?[]const u8 = null,
    /// Extra environment variables (NAME, value) on top of DevSpace's own,
    /// e.g. a secret that must not appear on the command line.
    extra_env: []const [2][]const u8 = &.{},
};

pub const OutputChunk = struct { data: []u8, next: u64, dropped: u64 };

/// Output buffer shared by the reader thread and readers.
pub const Output = struct {
    mutex: std.Thread.Mutex = .{},
    mode: OutputMode,
    buf: []u8,
    /// capped: bytes kept; ring: unused.
    len: usize = 0,
    /// Total bytes produced by the process.
    total: u64 = 0,

    pub fn append(o: *Output, data: []const u8) void {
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
    pub fn readFrom(o: *Output, a: std.mem.Allocator, offset: u64, max: usize) !OutputChunk {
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

