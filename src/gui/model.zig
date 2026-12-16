//! What the window's log view shows: a fixed ring of the most recent lines,
//! filled from any thread by the log sink and read by the window, plus the
//! pieces of an activity line (tool, subject, outcome, duration) for colour,
//! and the filters (all / tools / connection / errors, details, search).
//! No Win32 here, so it is unit-tested.

const std = @import("std");

pub const capacity = 5000;
pub const max_text = 480;

pub const Kind = enum(u8) {
    /// A tool call that worked (or a command that exited with 0).
    tool_ok,
    /// A command that exited with a non-zero code.
    tool_warn,
    /// A tool call that failed or timed out.
    tool_fail,
    /// A state line (start, tunnel, ...).
    status,
    /// An error line.
    err,
    /// Detail or raw provider output (hidden unless "Details" is on).
    detail,

    pub fn isTool(k: Kind) bool {
        return k == .tool_ok or k == .tool_warn or k == .tool_fail;
    }
};

pub const Level = enum { status, err, detail, raw, activity };

pub const Entry = struct {
    time: [8]u8,
    kind: Kind,
    len: u16,
    text: [max_text]u8,

    pub fn slice(e: *const Entry) []const u8 {
        return e.text[0..e.len];
    }
};

/// The words activity lines use for outcomes (from the active language).
pub const Labels = struct {
    ok: []const u8,
    err: []const u8,
    /// "kod %s" -> "kod "
    exit_prefix: []const u8,
    timeout: []const u8,
};

pub const Parts = struct {
    tool: []const u8,
    subject: []const u8,
    outcome: []const u8,
    duration: []const u8,
};

const sep = "  ";

/// Splits "tool  subject  outcome  duration" (subject optional). The
/// outcome is found from the right, so an error reason may contain double
/// spaces. Null when the line does not look like an activity line.
pub fn split(line: []const u8, labels: Labels) ?Parts {
    var seps: [64]usize = undefined;
    var n: usize = 0;
    var i: usize = 0;
    while (std.mem.indexOfPos(u8, line, i, sep)) |p| {
        if (n == seps.len) break;
        seps[n] = p;
        n += 1;
        i = p + sep.len;
        while (i < line.len and line[i] == ' ') i += 1;
    }
    if (n < 2) return null;
    const last = seps[n - 1];
    const duration = std.mem.trimLeft(u8, line[last..], " ");
    var j: usize = n - 1;
    while (j > 0) {
        j -= 1;
        const start = seps[j];
        const seg = std.mem.trim(u8, line[start..last], " ");
        if (!isOutcome(seg, labels)) continue;
        const tool = line[0..seps[0]];
        const subject = if (j == 0) "" else std.mem.trim(u8, line[seps[0]..start], " ");
        return .{ .tool = tool, .subject = subject, .outcome = seg, .duration = duration };
    }
    return null;
}

fn isOutcome(seg: []const u8, l: Labels) bool {
    if (std.mem.eql(u8, seg, l.ok) or std.mem.eql(u8, seg, l.timeout)) return true;
    if (std.mem.startsWith(u8, seg, l.err) and seg.len > l.err.len and seg[l.err.len] == ':') return true;
    if (l.exit_prefix.len > 0 and std.mem.startsWith(u8, seg, l.exit_prefix)) {
        const code = seg[l.exit_prefix.len..];
        if (code.len == 0) return false;
        for (code) |c| if (!std.ascii.isDigit(c)) return false;
        return true;
    }
    return false;
}

pub fn outcomeKind(outcome: []const u8, l: Labels) Kind {
    if (std.mem.eql(u8, outcome, l.ok)) return .tool_ok;
    if (l.exit_prefix.len > 0 and std.mem.startsWith(u8, outcome, l.exit_prefix)) {
        return if (std.mem.eql(u8, outcome[l.exit_prefix.len..], "0")) .tool_ok else .tool_warn;
    }
    return .tool_fail;
}

pub fn classify(level: Level, line: []const u8, l: Labels) Kind {
    return switch (level) {
        .status => .status,
        .err => .err,
        .detail, .raw => .detail,
        .activity => if (split(line, l)) |p| outcomeKind(p.outcome, l) else .tool_ok,
    };
}

pub const Filter = enum { all, tools, connection, errors };

pub fn visible(e: *const Entry, f: Filter, details: bool, query: []const u8) bool {
    if (e.kind == .detail and !details) return false;
    const ok = switch (f) {
        .all => true,
        .tools => e.kind.isTool(),
        .connection => !e.kind.isTool(),
        .errors => e.kind == .err or e.kind == .tool_fail or e.kind == .tool_warn,
    };
    if (!ok) return false;
    if (query.len == 0) return true;
    return containsFolded(e.slice(), query);
}

/// Lower case for ASCII and Polish letters (enough for a search box).
fn fold(out: []u8, s: []const u8) []const u8 {
    var n: usize = 0;
    var i: usize = 0;
    while (i < s.len and n < out.len) : (i += 1) {
        const c = s[i];
        if (i + 1 < s.len and (c == 0xC3 or c == 0xC4 or c == 0xC5)) {
            var d = s[i + 1];
            switch (c) {
                0xC3 => if (d == 0x93) {
                    d = 0xB3; // Ó
                },
                0xC4 => if (d == 0x84 or d == 0x86 or d == 0x98) {
                    d += 1; // Ą Ć Ę
                },
                0xC5 => if (d == 0x81 or d == 0x83 or d == 0x9A or d == 0xB9 or d == 0xBB) {
                    d += 1; // Ł Ń Ś Ź Ż
                },
                else => {},
            }
            if (n + 2 > out.len) break;
            out[n] = c;
            out[n + 1] = d;
            n += 2;
            i += 1;
            continue;
        }
        out[n] = std.ascii.toLower(c);
        n += 1;
    }
    return out[0..n];
}

fn containsFolded(hay: []const u8, needle: []const u8) bool {
    var hb: [max_text]u8 = undefined;
    var nb: [256]u8 = undefined;
    return std.mem.indexOf(u8, fold(&hb, hay), fold(&nb, needle)) != null;
}

/// The ring. `push` from any thread; readers lock around `get`.
pub const Ring = struct {
    mutex: std.Thread.Mutex = .{},
    entries: []Entry,
    /// Lines ever pushed; line number `s` lives in entries[s % len] while
    /// s >= oldest().
    total: u64 = 0,

    pub fn init(a: std.mem.Allocator, cap: usize) !Ring {
        return .{ .entries = try a.alloc(Entry, cap) };
    }

    pub fn deinit(r: *Ring, a: std.mem.Allocator) void {
        a.free(r.entries);
    }

    pub fn push(r: *Ring, time: [8]u8, kind: Kind, text: []const u8) void {
        r.mutex.lock();
        defer r.mutex.unlock();
        const e = &r.entries[@intCast(r.total % r.entries.len)];
        e.time = time;
        e.kind = kind;
        var n = @min(text.len, max_text);
        // Cut on a character boundary.
        while (n > 0 and n < text.len and (text[n] & 0xC0) == 0x80) n -= 1;
        @memcpy(e.text[0..n], text[0..n]);
        e.len = @intCast(n);
        r.total += 1;
    }

    /// Caller holds the mutex.
    pub fn oldest(r: *const Ring) u64 {
        return if (r.total > r.entries.len) r.total - r.entries.len else 0;
    }

    /// Caller holds the mutex.
    pub fn get(r: *const Ring, seq: u64) ?*const Entry {
        if (seq < r.oldest() or seq >= r.total) return null;
        return &r.entries[@intCast(seq % r.entries.len)];
    }

    pub fn clear(r: *Ring) void {
        r.mutex.lock();
        defer r.mutex.unlock();
        r.total = 0;
    }
};

const pl: Labels = .{ .ok = "ok", .err = "błąd", .exit_prefix = "kod ", .timeout = "przekroczony czas" };

test "split activity lines" {
    const p = split("read  L:\\Projekty\\app\\src\\main.zig  ok  12 ms", pl).?;
    try std.testing.expectEqualStrings("read", p.tool);
    try std.testing.expectEqualStrings("L:\\Projekty\\app\\src\\main.zig", p.subject);
    try std.testing.expectEqualStrings("ok", p.outcome);
    try std.testing.expectEqualStrings("12 ms", p.duration);

    const g = split("grep  \"fn x\"  L:\\a  ok  1 ms", pl).?;
    try std.testing.expectEqualStrings("\"fn x\"  L:\\a", g.subject);

    const e = split("edit  L:\\a.zig  błąd: edit 1: oldText  not found  0 ms", pl).?;
    try std.testing.expectEqualStrings("błąd: edit 1: oldText  not found", e.outcome);
    try std.testing.expectEqual(Kind.tool_fail, outcomeKind(e.outcome, pl));

    const b = split("bash  zig build test  kod 1  3.2 s", pl).?;
    try std.testing.expectEqual(Kind.tool_warn, outcomeKind(b.outcome, pl));
    try std.testing.expectEqual(Kind.tool_ok, outcomeKind("kod 0", pl));

    const s = split("bash_jobs  ok  1 ms", pl).?;
    try std.testing.expectEqualStrings("", s.subject);
    try std.testing.expectEqualStrings("ok", s.outcome);

    try std.testing.expect(split("just a status line", pl) == null);
}

test "ring keeps the newest lines and filters" {
    var r = try Ring.init(std.testing.allocator, 3);
    defer r.deinit(std.testing.allocator);
    const t: [8]u8 = "12:00:00".*;
    r.push(t, .status, "Gotowy");
    r.push(t, .tool_ok, "read  a  ok  1 ms");
    r.push(t, .err, "Port zajęty");
    r.push(t, .detail, "ŻÓŁTY szczegół");
    try std.testing.expectEqual(@as(u64, 1), r.oldest());
    try std.testing.expect(r.get(0) == null);
    try std.testing.expectEqualStrings("ŻÓŁTY szczegół", r.get(3).?.slice());
    try std.testing.expect(!visible(r.get(3).?, .all, false, ""));
    try std.testing.expect(visible(r.get(3).?, .all, true, "żółty"));
    try std.testing.expect(visible(r.get(2).?, .errors, false, ""));
    try std.testing.expect(!visible(r.get(1).?, .connection, false, ""));
    try std.testing.expect(visible(r.get(1).?, .tools, false, "READ"));
}

test "push cuts long text on a character boundary" {
    var r = try Ring.init(std.testing.allocator, 2);
    defer r.deinit(std.testing.allocator);
    var long: [max_text + 1]u8 = undefined;
    @memset(&long, 'a');
    long[max_text - 1] = 0xC5;
    long[max_text] = 0x82; // "ł" across the limit
    r.push("00:00:00".*, .status, &long);
    try std.testing.expectEqual(@as(usize, max_text - 1), r.get(0).?.slice().len);
}
