//! Stall watchdog (RESILIENCE.md R0.1): every request, tool call and tunnel
//! check registers a stage with a time budget; a background thread writes a
//! "stall" line to devspace.log when one runs past its budget, and a second
//! line when it finally ends. Nothing is killed here: the timeouts of each
//! stage do that. This only makes a hang visible, with the stage's name.
//!
//! `begin` and `end` take a short lock and copy at most 64 bytes, so they
//! cost next to nothing on the request path.

const std = @import("std");
const builtin = @import("builtin");
const log = @import("log.zig");

const max_slots = 128;
const name_len = 64;

const Slot = struct {
    used: bool = false,
    gen: u32 = 0,
    name: [name_len]u8 = undefined,
    name_n: u8 = 0,
    started_ms: i64 = 0,
    budget_ms: u64 = 0,
    reported: bool = false,
};

var mutex: std.Thread.Mutex = .{};
var slots: [max_slots]Slot = @splat(.{});
var started = std.atomic.Value(bool).init(false);
/// Debug builds only: DEVSPACE_TEST_STALL_MS replaces every budget (tests).
var test_budget_ms: ?u64 = null;
var check_every_ms: u64 = 1000;

pub const Token = struct { index: u16, gen: u32 };
pub const none: Token = .{ .index = std.math.maxInt(u16), .gen = 0 };

/// Starts the watchdog thread once per process.
pub fn start() void {
    if (started.swap(true, .acq_rel)) return;
    if (builtin.mode == .Debug) {
        var buf: [32]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&buf);
        if (std.process.getEnvVarOwned(fba.allocator(), "DEVSPACE_TEST_STALL_MS")) |v| {
            test_budget_ms = std.fmt.parseInt(u64, v, 10) catch null;
            check_every_ms = 200;
        } else |_| {}
    }
    const t = std.Thread.spawn(.{ .stack_size = 64 * 1024 }, loop, .{}) catch {
        started.store(false, .release);
        return;
    };
    t.detach(); // waits-forever: lives as long as the process, sleeps between checks
}

/// Registers a stage; `name` is copied (cut to 64 bytes).
pub fn begin(name: []const u8, budget_ms: u64) Token {
    mutex.lock();
    defer mutex.unlock();
    for (&slots, 0..) |*s, i| if (!s.used) {
        s.used = true;
        s.gen +%= 1;
        const n = @min(name.len, name_len);
        @memcpy(s.name[0..n], name[0..n]);
        s.name_n = @intCast(n);
        s.started_ms = std.time.milliTimestamp();
        s.budget_ms = test_budget_ms orelse budget_ms;
        s.reported = false;
        return .{ .index = @intCast(i), .gen = s.gen };
    };
    return none; // full: this stage is not watched
}

pub fn end(t: Token) void {
    if (t.index >= max_slots) return;
    mutex.lock();
    const s = &slots[t.index];
    if (!s.used or s.gen != t.gen) {
        mutex.unlock();
        return;
    }
    s.used = false;
    const was_reported = s.reported;
    var name: [name_len]u8 = undefined;
    const n = s.name_n;
    @memcpy(name[0..n], s.name[0..n]);
    const took = std.time.milliTimestamp() - s.started_ms;
    mutex.unlock();
    if (was_reported) log.detail("stall over: {s} finished after {d} ms", .{ name[0..n], took });
}

fn loop() void {
    while (true) {
        std.Thread.sleep(check_every_ms * std.time.ns_per_ms);
        check();
    }
}

/// One pass: reports stages past their budget (each once).
pub fn check() void {
    const now = std.time.milliTimestamp();
    var report: [8]struct { name: [name_len]u8, n: u8, age: i64, budget: u64 } = undefined;
    var count: usize = 0;
    mutex.lock();
    for (&slots) |*s| {
        if (!s.used or s.reported) continue;
        const age = now - s.started_ms;
        if (age < 0 or @as(u64, @intCast(age)) <= s.budget_ms) continue;
        s.reported = true;
        if (count < report.len) {
            report[count] = .{ .name = s.name, .n = s.name_n, .age = age, .budget = s.budget_ms };
            count += 1;
        }
    }
    mutex.unlock();
    for (report[0..count]) |r| log.detail("stall: {s} has been running for {d} ms (budget {d} ms)", .{ r.name[0..r.n], r.age, r.budget });
}

test "a stage past its budget is reported once and its end is noted" {
    const t = begin("test stage", 0);
    defer end(t);
    std.Thread.sleep(5 * std.time.ns_per_ms);
    check();
    try std.testing.expect(slots[t.index].reported);
    const t2 = begin("quick stage", 60_000);
    check();
    try std.testing.expect(!slots[t2.index].reported);
    end(t2);
    try std.testing.expect(!slots[t2.index].used);
    end(t2); // a second end is harmless
}
