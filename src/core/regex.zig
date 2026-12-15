//! A small RE2-compatible regular expression engine (subset), used by the
//! `grep` tool so it accepts the same patterns as the Go implementation.
//!
//! Design:
//!   pattern --parse--> AST (Node) --compile--> program (Inst) --Pike VM--> match
//!
//! The Pike VM simulates the NFA over UTF-8 code points in a single pass, so
//! matching is O(len(input) * len(program)) with no backtracking. Threads are
//! kept in priority order, which yields RE2/Perl leftmost-first semantics.
//!
//! Supported: literals, escapes (\t \n \x41 \x{1F600} \123 punctuation),
//! `.`, classes `[...]` incl. ranges, negation, POSIX `[:alpha:]` and Perl
//! classes, `\d \D \w \W \s \S \b \B \A \z ^ $`, groups `( )`, `(?: )`,
//! `(?P<n> )`, `(?<n> )`, alternation, `* + ? {n} {n,} {n,m}` and their lazy
//! forms, flags `i m s U` (both `(?i)` and `(?i:...)`, with `-` negation),
//! `\Q...\E`.
//!
//! Unsupported (compile error): backreferences, lookaround, Unicode classes
//! `\p{..}`/`\pL`, `\C`. Case folding covers ASCII, Latin-1, Latin
//! Extended-A, basic Greek and Cyrillic (not full Unicode).

const std = @import("std");
const Allocator = std.mem.Allocator;

/// Maximum number of compiled instructions (like RE2's program size limit).
pub const max_program_size: usize = 10_000;
/// Maximum n/m in counted repetition `{n,m}` (same as RE2).
pub const max_repeat: u32 = 1000;
/// Maximum group nesting depth (same as Go).
pub const max_nesting: u32 = 1000;

pub const CompileError = error{ InvalidPattern, OutOfMemory };

pub const Match = struct { start: usize, end: usize };

/// Receives a Go-style message for a failed compile, e.g.
/// "error parsing regexp: missing closing ): `(abc`".
pub const Diagnostic = struct {
    buf: [512]u8 = undefined,
    len: usize = 0,

    pub fn message(d: *const Diagnostic) []const u8 {
        return d.buf[0..d.len];
    }

    fn set(d: *Diagnostic, code: []const u8, expr: []const u8) void {
        const e = expr[0..@min(expr.len, 400)];
        const s = std.fmt.bufPrint(&d.buf, "error parsing regexp: {s}: `{s}`", .{ code, e }) catch "error parsing regexp";
        d.len = s.len;
    }
};

const max_rune: u21 = 0x10FFFF;

const Range = struct { lo: u21, hi: u21 };
const Span = struct { start: u32, len: u32 };
const Assert = enum { begin_text, end_text, begin_line, end_line, word_boundary, not_word_boundary };

/// One VM instruction. Consuming instructions advance by one code point.
const Inst = union(enum) {
    char: u21,
    class: Span, // sorted, non-overlapping ranges in Regex.ranges
    any_nl, // any code point including '\n'
    any_not_nl,
    split: struct { x: u32, y: u32 }, // try x first (higher priority), then y
    jmp: u32,
    assert: Assert,
    match,
};

/// Parsed syntax tree node. Case folding is resolved at parse time, so a
/// `literal` is always an exact code point.
const Node = union(enum) {
    empty,
    literal: u21,
    class: Span, // into Parser.ranges
    any: bool, // true: also matches '\n'
    assert: Assert,
    concat: Span, // into Parser.kids
    alt: Span,
    repeat: struct { sub: u32, min: u32, max: ?u32, greedy: bool },
};

const Flags = struct { fold: bool = false, multiline: bool = false, dot_nl: bool = false, ungreedy: bool = false };

// ---------------------------------------------------------------------------
// Character tables

fn rg(lo: u21, hi: u21) Range {
    return .{ .lo = lo, .hi = hi };
}

const digit_cls = [_]Range{rg('0', '9')};
const space_cls = [_]Range{ rg('\t', '\n'), rg(0x0C, '\r'), rg(' ', ' ') };
const word_cls = [_]Range{ rg('0', '9'), rg('A', 'Z'), rg('_', '_'), rg('a', 'z') };

const posix_classes = [_]struct { name: []const u8, ranges: []const Range }{
    .{ .name = "alnum", .ranges = &.{ rg('0', '9'), rg('A', 'Z'), rg('a', 'z') } },
    .{ .name = "alpha", .ranges = &.{ rg('A', 'Z'), rg('a', 'z') } },
    .{ .name = "ascii", .ranges = &.{rg(0, 0x7F)} },
    .{ .name = "blank", .ranges = &.{ rg('\t', '\t'), rg(' ', ' ') } },
    .{ .name = "cntrl", .ranges = &.{ rg(0, 0x1F), rg(0x7F, 0x7F) } },
    .{ .name = "digit", .ranges = &digit_cls },
    .{ .name = "graph", .ranges = &.{rg('!', '~')} },
    .{ .name = "lower", .ranges = &.{rg('a', 'z')} },
    .{ .name = "print", .ranges = &.{rg(' ', '~')} },
    .{ .name = "punct", .ranges = &.{ rg('!', '/'), rg(':', '@'), rg('[', '`'), rg('{', '~') } },
    .{ .name = "space", .ranges = &.{ rg('\t', '\r'), rg(' ', ' ') } },
    .{ .name = "upper", .ranges = &.{rg('A', 'Z')} },
    .{ .name = "word", .ranges = &word_cls },
    .{ .name = "xdigit", .ranges = &.{ rg('0', '9'), rg('A', 'F'), rg('a', 'f') } },
};

const ClassRef = struct { ranges: []const Range, negate: bool };

fn perlClass(c: u8) ?ClassRef {
    return switch (c) {
        'd' => .{ .ranges = &digit_cls, .negate = false },
        'D' => .{ .ranges = &digit_cls, .negate = true },
        's' => .{ .ranges = &space_cls, .negate = false },
        'S' => .{ .ranges = &space_cls, .negate = true },
        'w' => .{ .ranges = &word_cls, .negate = false },
        'W' => .{ .ranges = &word_cls, .negate = true },
        else => null,
    };
}

fn posixClass(name: []const u8) ?[]const Range {
    for (posix_classes) |pc| if (std.mem.eql(u8, pc.name, name)) return pc.ranges;
    return null;
}

// ---------------------------------------------------------------------------
// Simple case folding (subset of Unicode SimpleFold)

/// Highest code point for which range folding scans individual characters;
/// above this only the explicitly listed specials fold.
const fold_scan_limit: u21 = 0x45F;
const fold_specials = [_]u21{ 0x1E9E, 0x212A };

fn simpleLower(c: u21) u21 {
    return switch (c) {
        'A'...'Z', 0xC0...0xD6, 0xD8...0xDE => c + 32,
        0x100...0x12F, 0x132...0x137, 0x14A...0x177 => c | 1,
        0x139...0x148, 0x179...0x17E => if (c & 1 == 1) c + 1 else c,
        0x178 => 0xFF,
        0x17F => 's',
        0xB5 => 0x3BC,
        0x1E9E => 0xDF,
        0x212A => 'k',
        0x3C2 => 0x3C3,
        0x391...0x3A1, 0x3A3...0x3A9 => c + 32,
        0x400...0x40F => c + 0x50,
        0x410...0x42F => c + 32,
        else => c,
    };
}

/// Upper-case partner of a lower-case code point (identity otherwise).
fn simpleUpper(c: u21) u21 {
    return switch (c) {
        'a'...'z', 0xE0...0xF6, 0xF8...0xFE => c - 32,
        0xFF => 0x178,
        0x100...0x12F, 0x132...0x137, 0x14A...0x177 => c & ~@as(u21, 1),
        0x13A...0x148, 0x17A...0x17E => if (c & 1 == 0) c - 1 else c,
        0x3B1...0x3C1, 0x3C3...0x3C9 => c - 32,
        0x430...0x44F => c - 32,
        0x450...0x45F => c - 0x50,
        else => c,
    };
}

/// Third members of fold orbits, keyed by the lower-case form.
fn foldExtra(l: u21) ?u21 {
    return switch (l) {
        'k' => 0x212A, // KELVIN SIGN
        's' => 0x17F, // LATIN SMALL LETTER LONG S
        0xDF => 0x1E9E, // CAPITAL SHARP S
        0x3BC => 0xB5, // MICRO SIGN
        0x3C3 => 0x3C2, // FINAL SIGMA
        else => null,
    };
}

/// All code points that fold to the same value as `c` (including `c`).
fn foldOrbit(c: u21, buf: *[3]u21) []const u21 {
    const l = simpleLower(c);
    buf[0] = l;
    var n: usize = 1;
    const u = simpleUpper(l);
    if (u != l) {
        buf[n] = u;
        n += 1;
    }
    if (foldExtra(l)) |e| {
        buf[n] = e;
        n += 1;
    }
    return buf[0..n];
}

// ---------------------------------------------------------------------------
// Range set helpers

fn normalizeRanges(list: *std.ArrayList(Range)) void {
    const items = list.items;
    if (items.len == 0) return;
    std.mem.sort(Range, items, {}, struct {
        fn lt(_: void, a: Range, b: Range) bool {
            return a.lo < b.lo;
        }
    }.lt);
    var w: usize = 0;
    for (items[1..]) |r| {
        const cur = &items[w];
        if (@as(u32, r.lo) <= @as(u32, cur.hi) + 1) {
            if (r.hi > cur.hi) cur.hi = r.hi;
        } else {
            w += 1;
            items[w] = r;
        }
    }
    list.shrinkRetainingCapacity(w + 1);
}

/// Appends the complement of `src` (which must be sorted and disjoint).
fn appendNegated(gpa: Allocator, out: *std.ArrayList(Range), src: []const Range) !void {
    var next: u32 = 0;
    for (src) |r| {
        if (r.lo > next) try out.append(gpa, .{ .lo = @intCast(next), .hi = r.lo - 1 });
        next = @as(u32, r.hi) + 1;
    }
    if (next <= max_rune) try out.append(gpa, .{ .lo = @intCast(next), .hi = max_rune });
}

fn appendClassRef(gpa: Allocator, out: *std.ArrayList(Range), ref: ClassRef) !void {
    if (ref.negate) try appendNegated(gpa, out, ref.ranges) else try out.appendSlice(gpa, ref.ranges);
}

/// Adds the case-fold partners of every code point in `list`.
fn addFolded(gpa: Allocator, list: *std.ArrayList(Range)) !void {
    const n = list.items.len;
    var buf: [3]u21 = undefined;
    for (0..n) |i| {
        const r = list.items[i];
        var c: u32 = r.lo;
        while (c <= @min(r.hi, fold_scan_limit)) : (c += 1) {
            for (foldOrbit(@intCast(c), &buf)) |o| try list.append(gpa, rg(o, o));
        }
        for (fold_specials) |s| if (s >= r.lo and s <= r.hi) {
            for (foldOrbit(s, &buf)) |o| try list.append(gpa, rg(o, o));
        };
    }
}

fn classHas(ranges: []const Range, c: u21) bool {
    var lo: usize = 0;
    var hi: usize = ranges.len;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        const r = ranges[mid];
        if (c < r.lo) hi = mid else if (c > r.hi) lo = mid + 1 else return true;
    }
    return false;
}

fn parseHex(s: []const u8) ?u32 {
    if (s.len == 0 or s.len > 8) return null;
    var v: u32 = 0;
    for (s) |ch| v = v * 16 + (std.fmt.charToDigit(ch, 16) catch return null);
    return v;
}

// ---------------------------------------------------------------------------
// Parser

const Quant = struct { min: u32, max: ?u32, lazy: bool, start: usize, end: usize };

const Parser = struct {
    gpa: Allocator,
    src: []const u8,
    diag: ?*Diagnostic,
    pos: usize = 0,
    depth: u32 = 0,
    nodes: std.ArrayList(Node) = .empty,
    kids: std.ArrayList(u32) = .empty,
    ranges: std.ArrayList(Range) = .empty,

    fn fail(p: *Parser, code: []const u8, expr: []const u8) CompileError {
        if (p.diag) |d| d.set(code, expr);
        return error.InvalidPattern;
    }

    fn addNode(p: *Parser, n: Node) CompileError!u32 {
        try p.nodes.append(p.gpa, n);
        return @intCast(p.nodes.items.len - 1);
    }

    fn addSpan(p: *Parser, comptime tag: std.meta.Tag(Node), list: []const u32) CompileError!u32 {
        const sp: Span = .{ .start = @intCast(p.kids.items.len), .len = @intCast(list.len) };
        try p.kids.appendSlice(p.gpa, list);
        return p.addNode(@unionInit(Node, @tagName(tag), sp));
    }

    fn nextRune(p: *Parser) CompileError!u21 {
        const b = p.src[p.pos];
        if (b < 0x80) {
            p.pos += 1;
            return b;
        }
        const n = std.unicode.utf8ByteSequenceLength(b) catch return p.fail("invalid UTF-8", p.src[p.pos..]);
        if (p.pos + n > p.src.len) return p.fail("invalid UTF-8", p.src[p.pos..]);
        const c = std.unicode.utf8Decode(p.src[p.pos..][0..n]) catch return p.fail("invalid UTF-8", p.src[p.pos..]);
        p.pos += n;
        return c;
    }

    /// Stores normalized `set` (optionally folded / negated) as a class node.
    fn finishClass(p: *Parser, set: *std.ArrayList(Range), fold: bool, negate: bool) CompileError!u32 {
        if (fold) try addFolded(p.gpa, set);
        normalizeRanges(set);
        const start: u32 = @intCast(p.ranges.items.len);
        if (negate) try appendNegated(p.gpa, &p.ranges, set.items) else try p.ranges.appendSlice(p.gpa, set.items);
        return p.addNode(.{ .class = .{ .start = start, .len = @as(u32, @intCast(p.ranges.items.len)) - start } });
    }

    fn literalNode(p: *Parser, c: u21, f: Flags) CompileError!u32 {
        var buf: [3]u21 = undefined;
        const orbit = foldOrbit(c, &buf);
        if (!f.fold or orbit.len < 2) return p.addNode(.{ .literal = c });
        var set: std.ArrayList(Range) = .empty;
        defer set.deinit(p.gpa);
        for (orbit) |o| try set.append(p.gpa, rg(o, o));
        try set.append(p.gpa, rg(c, c));
        return p.finishClass(&set, false, false);
    }

    fn parseAlt(p: *Parser, flags: Flags) CompileError!u32 {
        p.depth += 1;
        defer p.depth -= 1;
        if (p.depth > max_nesting) return p.fail("expression nests too deeply", p.src);
        var f = flags; // `(?i)` inside a group lasts until the group ends
        var branches: std.ArrayList(u32) = .empty;
        defer branches.deinit(p.gpa);
        while (true) {
            try branches.append(p.gpa, try p.parseConcat(&f));
            if (p.pos < p.src.len and p.src[p.pos] == '|') {
                p.pos += 1;
                continue;
            }
            break;
        }
        if (branches.items.len == 1) return branches.items[0];
        return p.addSpan(.alt, branches.items);
    }

    fn parseConcat(p: *Parser, f: *Flags) CompileError!u32 {
        var items: std.ArrayList(u32) = .empty;
        defer items.deinit(p.gpa);
        while (p.pos < p.src.len) {
            const c = p.src[p.pos];
            if (c == '|' or c == ')') break;
            const atom: ?u32 = if (std.mem.startsWith(u8, p.src[p.pos..], "\\Q"))
                try p.parseQuoted(f.*, &items)
            else
                try p.parseAtom(f);
            if (try p.scanQuantifier(p.pos)) |q| {
                const sub = atom orelse return p.fail("missing argument to repetition operator", p.src[q.start..q.end]);
                p.pos = q.end;
                if (try p.scanQuantifier(p.pos)) |q2|
                    return p.fail("invalid nested repetition operator", p.src[q.start..q2.end]);
                try items.append(p.gpa, try p.addNode(.{ .repeat = .{
                    .sub = sub,
                    .min = q.min,
                    .max = q.max,
                    .greedy = (!q.lazy) != f.ungreedy,
                } }));
            } else if (atom) |a| try items.append(p.gpa, a);
        }
        return switch (items.items.len) {
            0 => try p.addNode(.empty),
            1 => items.items[0],
            else => try p.addSpan(.concat, items.items),
        };
    }

    /// `\Q...\E`: all but the last literal go straight into `items`; the last
    /// one is returned so a following quantifier binds to it alone (as in Go).
    fn parseQuoted(p: *Parser, f: Flags, items: *std.ArrayList(u32)) CompileError!?u32 {
        p.pos += 2;
        var last: ?u32 = null;
        while (p.pos < p.src.len and !std.mem.startsWith(u8, p.src[p.pos..], "\\E")) {
            if (last) |l| try items.append(p.gpa, l);
            last = try p.literalNode(try p.nextRune(), f);
        }
        if (p.pos < p.src.len) p.pos += 2;
        return last;
    }

    /// Parses one atom. Returns null for a flag-only group like `(?i)`.
    fn parseAtom(p: *Parser, f: *Flags) CompileError!?u32 {
        switch (p.src[p.pos]) {
            '(' => return p.parseGroup(f),
            '[' => return try p.parseClass(f.*),
            '.' => {
                p.pos += 1;
                return try p.addNode(.{ .any = f.dot_nl });
            },
            '^' => {
                p.pos += 1;
                return try p.addNode(.{ .assert = if (f.multiline) .begin_line else .begin_text });
            },
            '$' => {
                p.pos += 1;
                return try p.addNode(.{ .assert = if (f.multiline) .end_line else .end_text });
            },
            '*', '+', '?' => return p.fail("missing argument to repetition operator", p.src[p.pos .. p.pos + 1]),
            '{' => if (try p.scanQuantifier(p.pos)) |q|
                return p.fail("missing argument to repetition operator", p.src[q.start..q.end]),
            '\\' => return try p.parseEscape(f.*),
            else => {},
        }
        return try p.literalNode(try p.nextRune(), f.*);
    }

    fn parseGroup(p: *Parser, f: *Flags) CompileError!?u32 {
        const start = p.pos;
        p.pos += 1;
        const rest = p.src[p.pos..];
        if (rest.len == 0 or rest[0] != '?') return try p.parseGroupBody(f.*);

        if (std.mem.startsWith(u8, rest, "?<=") or std.mem.startsWith(u8, rest, "?<!"))
            return p.fail("invalid or unsupported Perl syntax", p.src[start .. start + 4]);
        if (std.mem.startsWith(u8, rest, "?P<") or std.mem.startsWith(u8, rest, "?<")) {
            // Named group: validate the name, then treat as a plain group.
            const name_start = p.pos + (if (rest[1] == 'P') @as(usize, 3) else 2);
            const gt = std.mem.indexOfScalarPos(u8, p.src, name_start, '>') orelse
                return p.fail("invalid named capture", p.src[start..]);
            const name = p.src[name_start..gt];
            var ok = name.len > 0;
            for (name) |ch| ok = ok and (std.ascii.isAlphanumeric(ch) or ch == '_');
            if (!ok) return p.fail("invalid named capture", p.src[start .. gt + 1]);
            p.pos = gt + 1;
            return try p.parseGroupBody(f.*);
        }

        // Flags: (?flags) or (?flags:re), flags = [imsU]* optionally -[imsU]*
        p.pos += 1;
        var nf = f.*;
        var negated = false;
        var saw_flag = false;
        while (p.pos < p.src.len) : (p.pos += 1) {
            const ch = p.src[p.pos];
            switch (ch) {
                'i', 'm', 's', 'U' => {
                    const v = !negated;
                    switch (ch) {
                        'i' => nf.fold = v,
                        'm' => nf.multiline = v,
                        's' => nf.dot_nl = v,
                        else => nf.ungreedy = v,
                    }
                    saw_flag = true;
                },
                '-' => {
                    if (negated) break;
                    negated = true;
                    saw_flag = false;
                },
                ':', ')' => {
                    if (negated and !saw_flag) break;
                    if (ch == ')' and !saw_flag) break; // "(?)"
                    p.pos += 1;
                    if (ch == ':') return try p.parseGroupBody(nf);
                    f.* = nf;
                    return null;
                },
                else => break,
            }
        }
        if (p.pos >= p.src.len) return p.fail("missing closing )", p.src);
        return p.fail("invalid or unsupported Perl syntax", p.src[start .. p.pos + 1]);
    }

    fn parseGroupBody(p: *Parser, f: Flags) CompileError!u32 {
        const sub = try p.parseAlt(f);
        if (p.pos >= p.src.len or p.src[p.pos] != ')') return p.fail("missing closing )", p.src);
        p.pos += 1;
        return sub;
    }

    fn parseClass(p: *Parser, f: Flags) CompileError!u32 {
        const gpa = p.gpa;
        const start = p.pos;
        p.pos += 1;
        var set: std.ArrayList(Range) = .empty;
        defer set.deinit(gpa);
        var negate = false;
        if (p.pos < p.src.len and p.src[p.pos] == '^') {
            negate = true;
            p.pos += 1;
        }
        var first = true;
        while (true) : (first = false) {
            if (p.pos >= p.src.len) return p.fail("missing closing ]", p.src[start..]);
            const rest = p.src[p.pos..];
            if (rest[0] == ']' and !first) {
                p.pos += 1;
                break;
            }
            if (std.mem.startsWith(u8, rest, "[:")) {
                if (std.mem.indexOf(u8, rest[2..], ":]")) |e| {
                    const full = rest[0 .. e + 4];
                    var name = rest[2 .. e + 2];
                    const neg = name.len > 0 and name[0] == '^';
                    if (neg) name = name[1..];
                    const cls = posixClass(name) orelse return p.fail("invalid character class range", full);
                    try appendClassRef(gpa, &set, .{ .ranges = cls, .negate = neg });
                    p.pos += full.len;
                    continue;
                }
            }
            if (rest[0] == '\\' and rest.len > 1) {
                if (perlClass(rest[1])) |ref| {
                    try appendClassRef(gpa, &set, ref);
                    p.pos += 2;
                    continue;
                }
                if (rest[1] == 'p' or rest[1] == 'P') return p.failUnicodeClass();
            }
            const item_start = p.pos;
            const lo = try p.parseClassChar();
            var hi = lo;
            if (p.pos + 1 < p.src.len and p.src[p.pos] == '-' and p.src[p.pos + 1] != ']') {
                p.pos += 1;
                hi = try p.parseClassChar();
                if (hi < lo) return p.fail("invalid character class range", p.src[item_start..p.pos]);
            }
            try set.append(gpa, rg(lo, hi));
        }
        return p.finishClass(&set, f.fold, negate);
    }

    fn parseClassChar(p: *Parser) CompileError!u21 {
        if (p.src[p.pos] == '\\') return p.parseSimpleEscape();
        return p.nextRune();
    }

    fn failUnicodeClass(p: *Parser) CompileError {
        const rest = p.src[p.pos..];
        var end: usize = @min(rest.len, 3);
        if (rest.len > 2 and rest[2] == '{') {
            if (std.mem.indexOfScalar(u8, rest, '}')) |e| end = e + 1;
        }
        return p.fail("invalid character class range", rest[0..end]);
    }

    /// Escape outside a class: assertions, Perl classes, or a literal.
    fn parseEscape(p: *Parser, f: Flags) CompileError!u32 {
        if (p.pos + 1 >= p.src.len) return p.fail("trailing backslash at end of expression", "");
        const c = p.src[p.pos + 1];
        const assert: ?Assert = switch (c) {
            'A' => .begin_text,
            'z' => .end_text,
            'b' => .word_boundary,
            'B' => .not_word_boundary,
            else => null,
        };
        if (assert) |a| {
            p.pos += 2;
            return p.addNode(.{ .assert = a });
        }
        if (c == 'p' or c == 'P') return p.failUnicodeClass();
        if (perlClass(c)) |ref| {
            p.pos += 2;
            var set: std.ArrayList(Range) = .empty;
            defer set.deinit(p.gpa);
            try appendClassRef(p.gpa, &set, ref);
            return p.finishClass(&set, f.fold, false);
        }
        return p.literalNode(try p.parseSimpleEscape(), f);
    }

    /// Escape denoting a single code point; `p.pos` is at the backslash.
    fn parseSimpleEscape(p: *Parser) CompileError!u21 {
        const start = p.pos;
        p.pos += 1;
        if (p.pos >= p.src.len) return p.fail("trailing backslash at end of expression", "");
        const c = p.src[p.pos];
        switch (c) {
            '0'...'7' => {
                // \1..\7 alone would be a backreference: unsupported, as in RE2.
                if (c != '0' and (p.pos + 1 >= p.src.len or p.src[p.pos + 1] < '0' or p.src[p.pos + 1] > '7'))
                    return p.fail("invalid escape sequence", p.src[start .. p.pos + 1]);
                var v: u21 = 0;
                var n: usize = 0;
                while (n < 3 and p.pos < p.src.len and p.src[p.pos] >= '0' and p.src[p.pos] <= '7') : (n += 1) {
                    v = v * 8 + (p.src[p.pos] - '0');
                    p.pos += 1;
                }
                return v;
            },
            'x' => {
                p.pos += 1;
                if (p.pos < p.src.len and p.src[p.pos] == '{') {
                    const close = std.mem.indexOfScalarPos(u8, p.src, p.pos, '}') orelse
                        return p.fail("invalid escape sequence", p.src[start..]);
                    const v = parseHex(p.src[p.pos + 1 .. close]) orelse 0x110000;
                    if (v > max_rune) return p.fail("invalid escape sequence", p.src[start .. close + 1]);
                    p.pos = close + 1;
                    return @intCast(v);
                }
                if (p.pos + 2 > p.src.len) return p.fail("invalid escape sequence", p.src[start..]);
                const v = parseHex(p.src[p.pos..][0..2]) orelse
                    return p.fail("invalid escape sequence", p.src[start .. p.pos + 2]);
                p.pos += 2;
                return @intCast(v);
            },
            'a', 'f', 't', 'n', 'r', 'v' => {
                p.pos += 1;
                return switch (c) {
                    'a' => 7,
                    'f' => 0x0C,
                    't' => '\t',
                    'n' => '\n',
                    'r' => '\r',
                    else => 0x0B,
                };
            },
            else => {
                if (c < 0x80 and !std.ascii.isAlphanumeric(c)) {
                    p.pos += 1;
                    return c;
                }
                const len = std.unicode.utf8ByteSequenceLength(c) catch 1;
                return p.fail("invalid escape sequence", p.src[start..@min(p.src.len, p.pos + len)]);
            },
        }
    }

    /// Recognizes a quantifier at `at` without consuming it.
    fn scanQuantifier(p: *Parser, at: usize) CompileError!?Quant {
        if (at >= p.src.len) return null;
        var q: Quant = .{ .min = 0, .max = null, .lazy = false, .start = at, .end = at + 1 };
        switch (p.src[at]) {
            '*' => {},
            '+' => q.min = 1,
            '?' => q.max = 1,
            '{' => {
                var i = at + 1;
                const min = parseDecimal(p.src, &i) orelse return null;
                var max: ?u32 = min;
                if (i < p.src.len and p.src[i] == ',') {
                    i += 1;
                    max = if (i < p.src.len and p.src[i] == '}') null else parseDecimal(p.src, &i) orelse return null;
                }
                if (i >= p.src.len or p.src[i] != '}') return null; // not a repeat: literal '{'
                q.end = i + 1;
                if (min > max_repeat or (max != null and (max.? > max_repeat or max.? < min)))
                    return p.fail("invalid repeat count", p.src[at..q.end]);
                q.min = min;
                q.max = max;
            },
            else => return null,
        }
        if (q.end < p.src.len and p.src[q.end] == '?') {
            q.lazy = true;
            q.end += 1;
        }
        return q;
    }
};

/// Parses 1+ decimal digits at `i.*`, saturating large values.
fn parseDecimal(s: []const u8, i: *usize) ?u32 {
    const begin = i.*;
    var v: u32 = 0;
    while (i.* < s.len and std.ascii.isDigit(s[i.*])) : (i.* += 1) v = @min(v * 10 + (s[i.*] - '0'), 1_000_000);
    return if (i.* == begin) null else v;
}

// ---------------------------------------------------------------------------
// Compiler: AST -> instructions

const Compiler = struct {
    p: *Parser,
    insts: std.ArrayList(Inst) = .empty,

    fn pc(c: *Compiler) u32 {
        return @intCast(c.insts.items.len);
    }

    fn emit(c: *Compiler, inst: Inst) CompileError!u32 {
        if (c.insts.items.len >= max_program_size) return c.p.fail("expression too large", c.p.src);
        try c.insts.append(c.p.gpa, inst);
        return c.pc() - 1;
    }

    fn branch(body: u32, out: u32, greedy: bool) Inst {
        return .{ .split = if (greedy) .{ .x = body, .y = out } else .{ .x = out, .y = body } };
    }

    fn comp(c: *Compiler, idx: u32) CompileError!void {
        switch (c.p.nodes.items[idx]) {
            .empty => {},
            .literal => |ch| _ = try c.emit(.{ .char = ch }),
            .class => |sp| _ = try c.emit(.{ .class = sp }),
            .any => |nl| _ = try c.emit(if (nl) .any_nl else .any_not_nl),
            .assert => |a| _ = try c.emit(.{ .assert = a }),
            .concat => |sp| for (c.p.kids.items[sp.start..][0..sp.len]) |k| try c.comp(k),
            .alt => |sp| {
                const kids = c.p.kids.items[sp.start..][0..sp.len];
                var jumps: std.ArrayList(u32) = .empty;
                defer jumps.deinit(c.p.gpa);
                for (kids, 0..) |k, i| {
                    if (i + 1 == kids.len) {
                        try c.comp(k);
                        break;
                    }
                    const s = try c.emit(.{ .split = .{ .x = 0, .y = 0 } });
                    try c.comp(k);
                    try jumps.append(c.p.gpa, try c.emit(.{ .jmp = 0 }));
                    c.insts.items[s] = .{ .split = .{ .x = s + 1, .y = c.pc() } };
                }
                for (jumps.items) |j| c.insts.items[j] = .{ .jmp = c.pc() };
            },
            .repeat => |r| {
                if (r.max) |max| {
                    // x{n,m} = n copies of x, then (m-n) nested optional copies.
                    for (0..r.min) |_| try c.comp(r.sub);
                    var holes: std.ArrayList(u32) = .empty;
                    defer holes.deinit(c.p.gpa);
                    for (r.min..max) |_| {
                        try holes.append(c.p.gpa, try c.emit(.{ .split = .{ .x = 0, .y = 0 } }));
                        try c.comp(r.sub);
                    }
                    const end = c.pc();
                    for (holes.items) |h| c.insts.items[h] = branch(h + 1, end, r.greedy);
                } else if (r.min == 0) {
                    // x*:  L: split(L+1, out); x; jmp L; out:
                    const l = try c.emit(.{ .split = .{ .x = 0, .y = 0 } });
                    try c.comp(r.sub);
                    _ = try c.emit(.{ .jmp = l });
                    c.insts.items[l] = branch(l + 1, c.pc(), r.greedy);
                } else {
                    // x{n,}: n-1 copies, then x+ (L: x; split(L, out))
                    for (1..r.min) |_| try c.comp(r.sub);
                    const l = c.pc();
                    try c.comp(r.sub);
                    const s = try c.emit(.{ .split = .{ .x = 0, .y = 0 } });
                    c.insts.items[s] = branch(l, s + 1, r.greedy);
                }
            },
        }
    }
};

// ---------------------------------------------------------------------------
// Literal analysis for prefiltering

fn literalBytes(n: Node, buf: *[4]u8) ?[]const u8 {
    if (n != .literal or n.literal == 0xFFFD) return null; // U+FFFD also matches invalid bytes
    const len = std.unicode.utf8Encode(n.literal, buf) catch return null;
    return buf[0..len];
}

fn keepLonger(gpa: Allocator, best: *std.ArrayList(u8), cand: []const u8) !void {
    if (cand.len <= best.items.len) return;
    best.clearRetainingCapacity();
    try best.appendSlice(gpa, cand);
}

/// Finds the longest literal string that every match must contain.
fn requiredLiteral(p: *const Parser, idx: u32, best: *std.ArrayList(u8)) !void {
    var buf: [4]u8 = undefined;
    switch (p.nodes.items[idx]) {
        .literal => if (literalBytes(p.nodes.items[idx], &buf)) |b| try keepLonger(p.gpa, best, b),
        .concat => |sp| {
            var run: std.ArrayList(u8) = .empty;
            defer run.deinit(p.gpa);
            for (p.kids.items[sp.start..][0..sp.len]) |k| {
                if (literalBytes(p.nodes.items[k], &buf)) |b| {
                    try run.appendSlice(p.gpa, b);
                    continue;
                }
                try keepLonger(p.gpa, best, run.items);
                run.clearRetainingCapacity();
                try requiredLiteral(p, k, best);
            }
            try keepLonger(p.gpa, best, run.items);
        },
        .repeat => |r| if (r.min >= 1) try requiredLiteral(p, r.sub, best),
        else => {},
    }
}

/// Appends the literal prefix of the pattern; returns true if the whole
/// pattern is that literal.
fn leadingLiteral(p: *const Parser, idx: u32, out: *std.ArrayList(u8)) !bool {
    var buf: [4]u8 = undefined;
    const n = p.nodes.items[idx];
    if (n == .literal) {
        const b = literalBytes(n, &buf) orelse return false;
        try out.appendSlice(p.gpa, b);
        return true;
    }
    if (n != .concat) return false;
    for (p.kids.items[n.concat.start..][0..n.concat.len]) |k| {
        const b = literalBytes(p.nodes.items[k], &buf) orelse return false;
        try out.appendSlice(p.gpa, b);
    }
    return true;
}

// ---------------------------------------------------------------------------
// Pike VM

/// Sparse set of program counters, each with the start offset of its thread.
const ThreadList = struct {
    pcs: []u32,
    sparse: []u32,
    starts: []usize,
    len: usize = 0,

    fn contains(l: *const ThreadList, pc: u32) bool {
        const i = l.sparse[pc];
        return i < l.len and l.pcs[i] == pc;
    }

    fn insert(l: *ThreadList, pc: u32, start: usize) void {
        l.sparse[pc] = @intCast(l.len);
        l.pcs[l.len] = pc;
        l.starts[l.len] = start;
        l.len += 1;
    }
};

const Scratch = struct {
    busy: std.atomic.Value(bool) = .init(false),
    u32_buf: []u32,
    usize_buf: []usize,
    lists: [2]ThreadList,
    stack: []u32,

    fn create(gpa: Allocator, n: usize) !*Scratch {
        const s = try gpa.create(Scratch);
        errdefer gpa.destroy(s);
        const u = try gpa.alloc(u32, 6 * n + 2);
        errdefer gpa.free(u);
        const st = try gpa.alloc(usize, 2 * n);
        @memset(u, 0);
        s.* = .{
            .u32_buf = u,
            .usize_buf = st,
            .lists = .{
                .{ .pcs = u[0..n], .sparse = u[n .. 2 * n], .starts = st[0..n] },
                .{ .pcs = u[2 * n .. 3 * n], .sparse = u[3 * n .. 4 * n], .starts = st[n .. 2 * n] },
            },
            .stack = u[4 * n ..],
        };
        return s;
    }

    fn destroy(s: *Scratch, gpa: Allocator) void {
        gpa.free(s.u32_buf);
        gpa.free(s.usize_buf);
        gpa.destroy(s);
    }
};

const Decoded = struct { c: u21, w: usize };

/// Decodes one code point; invalid UTF-8 yields U+FFFD of width 1 (like Go).
inline fn decodeAt(input: []const u8, pos: usize) Decoded {
    const b = input[pos];
    if (b < 0x80) return .{ .c = b, .w = 1 };
    const n = std.unicode.utf8ByteSequenceLength(b) catch return .{ .c = 0xFFFD, .w = 1 };
    if (pos + n > input.len) return .{ .c = 0xFFFD, .w = 1 };
    const c = std.unicode.utf8Decode(input[pos..][0..n]) catch return .{ .c = 0xFFFD, .w = 1 };
    return .{ .c = c, .w = n };
}

fn isWordByte(b: u8) bool {
    return std.ascii.isAlphanumeric(b) or b == '_';
}

fn checkAssert(a: Assert, input: []const u8, pos: usize) bool {
    return switch (a) {
        .begin_text => pos == 0,
        .end_text => pos == input.len,
        .begin_line => pos == 0 or input[pos - 1] == '\n',
        .end_line => pos == input.len or input[pos] == '\n',
        .word_boundary, .not_word_boundary => {
            const before = pos > 0 and isWordByte(input[pos - 1]);
            const after = pos < input.len and isWordByte(input[pos]);
            return (before != after) == (a == .word_boundary);
        },
    };
}

// ---------------------------------------------------------------------------
// Public API

pub const Regex = struct {
    gpa: Allocator,
    insts: []Inst,
    ranges: []Range,
    /// Pattern starts with `^`/`\A` (non-multiline): only try offset 0.
    anchored: bool,
    /// Pattern is exactly `prefix`: matching is a plain substring search.
    pure_literal: bool,
    /// Literal every match begins with (may be empty).
    prefix: []u8,
    /// Longest literal every match contains (may be empty).
    required: []u8,
    /// Reused VM buffers; a concurrent caller allocates its own instead.
    scratch: *Scratch,

    pub fn compile(gpa: Allocator, pattern: []const u8) CompileError!Regex {
        return compileImpl(gpa, pattern, null);
    }

    /// Like `compile`, but on error.InvalidPattern fills `diag` with a
    /// Go-style message.
    pub fn compileDiag(gpa: Allocator, pattern: []const u8, diag: *Diagnostic) CompileError!Regex {
        return compileImpl(gpa, pattern, diag);
    }

    fn compileImpl(gpa: Allocator, pattern: []const u8, diag: ?*Diagnostic) CompileError!Regex {
        if (diag) |d| d.len = 0;
        var p: Parser = .{ .gpa = gpa, .src = pattern, .diag = diag };
        defer p.nodes.deinit(gpa);
        defer p.kids.deinit(gpa);
        defer p.ranges.deinit(gpa);
        const root = try p.parseAlt(.{});
        if (p.pos < pattern.len) return p.fail("unexpected )", pattern);

        var c: Compiler = .{ .p = &p };
        defer c.insts.deinit(gpa);
        try c.comp(root);
        _ = try c.emit(.match);

        var prefix: std.ArrayList(u8) = .empty;
        defer prefix.deinit(gpa);
        const all_literal = try leadingLiteral(&p, root, &prefix);
        var required: std.ArrayList(u8) = .empty;
        defer required.deinit(gpa);
        try requiredLiteral(&p, root, &required);

        const root_node = p.nodes.items[root];
        const first = if (root_node == .concat) p.nodes.items[p.kids.items[root_node.concat.start]] else root_node;
        const anchored = first == .assert and first.assert == .begin_text;

        const insts = try gpa.dupe(Inst, c.insts.items);
        errdefer gpa.free(insts);
        const ranges = try gpa.dupe(Range, p.ranges.items);
        errdefer gpa.free(ranges);
        const prefix_s = try gpa.dupe(u8, prefix.items);
        errdefer gpa.free(prefix_s);
        const required_s = try gpa.dupe(u8, required.items);
        errdefer gpa.free(required_s);
        return .{
            .gpa = gpa,
            .insts = insts,
            .ranges = ranges,
            .anchored = anchored,
            .pure_literal = all_literal and prefix.items.len > 0,
            .prefix = prefix_s,
            .required = required_s,
            .scratch = try Scratch.create(gpa, insts.len),
        };
    }

    pub fn deinit(self: *Regex, gpa: Allocator) void {
        self.scratch.destroy(gpa);
        gpa.free(self.insts);
        gpa.free(self.ranges);
        gpa.free(self.prefix);
        gpa.free(self.required);
        self.* = undefined;
    }

    pub fn isMatch(self: *const Regex, input: []const u8) bool {
        return self.run(input, true) != null;
    }

    /// Leftmost-first match (same span Go's FindIndex would return).
    /// Returns null if there is no match (or, rarely, if a concurrent call
    /// could not allocate VM buffers).
    pub fn find(self: *const Regex, input: []const u8) ?Match {
        return self.run(input, false);
    }

    fn run(self: *const Regex, input: []const u8, first: bool) ?Match {
        if (self.pure_literal) {
            const i = std.mem.indexOf(u8, input, self.prefix) orelse return null;
            return .{ .start = i, .end = i + self.prefix.len };
        }
        if (self.required.len > self.prefix.len and std.mem.indexOf(u8, input, self.required) == null) return null;
        const s = self.scratch;
        if (s.busy.cmpxchgStrong(false, true, .acquire, .monotonic) == null) {
            defer s.busy.store(false, .release);
            return self.pike(s, input, first);
        }
        const tmp = Scratch.create(self.gpa, self.insts.len) catch return null;
        defer tmp.destroy(self.gpa);
        return self.pike(tmp, input, first);
    }

    /// Follows empty-width instructions from `pc0`, adding every reachable
    /// pc to `list` in priority order (iterative DFS; stack <= 2n+1).
    fn addThread(self: *const Regex, list: *ThreadList, stack: []u32, pc0: u32, start: usize, input: []const u8, pos: usize) void {
        stack[0] = pc0;
        var sp: usize = 1;
        while (sp > 0) {
            sp -= 1;
            const pc = stack[sp];
            if (list.contains(pc)) continue;
            list.insert(pc, start);
            switch (self.insts[pc]) {
                .jmp => |t| {
                    stack[sp] = t;
                    sp += 1;
                },
                .split => |b| {
                    stack[sp] = b.y;
                    stack[sp + 1] = b.x;
                    sp += 2;
                },
                .assert => |a| if (checkAssert(a, input, pos)) {
                    stack[sp] = pc + 1;
                    sp += 1;
                },
                else => {},
            }
        }
    }

    fn pike(self: *const Regex, s: *Scratch, input: []const u8, first: bool) ?Match {
        var clist = &s.lists[0];
        var nlist = &s.lists[1];
        clist.len = 0;
        var matched: ?Match = null;
        var pos: usize = 0;
        while (true) {
            // Seed a new thread (lowest priority) until a match is found.
            if (matched == null and (!self.anchored or pos == 0)) {
                if (clist.len == 0 and self.prefix.len > 0)
                    pos = std.mem.indexOfPos(u8, input, pos, self.prefix) orelse break;
                self.addThread(clist, s.stack, 0, pos, input, pos);
            }
            if (clist.len == 0) break;
            const d: Decoded = if (pos < input.len) decodeAt(input, pos) else .{ .c = 0, .w = 0 };
            nlist.len = 0;
            var i: usize = 0;
            step: while (i < clist.len) : (i += 1) {
                const pc = clist.pcs[i];
                const start = clist.starts[i];
                const ok = switch (self.insts[pc]) {
                    .match => {
                        if (first) return .{ .start = start, .end = pos };
                        matched = .{ .start = start, .end = pos };
                        break :step; // cut lower-priority threads
                    },
                    .char => |ch| d.w > 0 and d.c == ch,
                    .any_nl => d.w > 0,
                    .any_not_nl => d.w > 0 and d.c != '\n',
                    .class => |sp| d.w > 0 and classHas(self.ranges[sp.start..][0..sp.len], d.c),
                    else => false,
                };
                if (ok) self.addThread(nlist, s.stack, pc + 1, start, input, pos + d.w);
            }
            std.mem.swap(*ThreadList, &clist, &nlist);
            if (pos >= input.len) break;
            pos += d.w;
        }
        return matched;
    }
};

// ---------------------------------------------------------------------------
// Tests

const testing = std.testing;

fn expectFind(pattern: []const u8, input: []const u8, want: ?[2]usize) !void {
    var re = try Regex.compile(testing.allocator, pattern);
    defer re.deinit(testing.allocator);
    const got = re.find(input);
    if (want) |w| {
        const m = got orelse {
            std.debug.print("pattern `{s}` on \"{s}\": expected {any}, got no match\n", .{ pattern, input, w });
            return error.TestExpectedMatch;
        };
        if (m.start != w[0] or m.end != w[1]) {
            std.debug.print("pattern `{s}` on \"{s}\": expected {any}, got {d}..{d}\n", .{ pattern, input, w, m.start, m.end });
            return error.TestWrongSpan;
        }
        try testing.expect(re.isMatch(input));
    } else {
        if (got) |m| {
            std.debug.print("pattern `{s}` on \"{s}\": expected no match, got {d}..{d}\n", .{ pattern, input, m.start, m.end });
            return error.TestUnexpectedMatch;
        }
        try testing.expect(!re.isMatch(input));
    }
}

fn expectError(pattern: []const u8, want_msg: []const u8) !void {
    var diag: Diagnostic = .{};
    try testing.expectError(error.InvalidPattern, Regex.compileDiag(testing.allocator, pattern, &diag));
    try testing.expectEqualStrings(want_msg, diag.message());
}

test "literals and escapes" {
    try expectFind("abc", "xxabcx", .{ 2, 5 });
    try expectFind("a\\.b", "a.b", .{ 0, 3 });
    try expectFind("a\\.b", "axb", null);
    try expectFind("\\\\", "a\\b", .{ 1, 2 });
    try expectFind("\\t\\n", "x\t\n", .{ 1, 3 });
    try expectFind("\\x41\\x{42}", "zAB", .{ 1, 3 });
    try expectFind("\\x{1F600}", "hi 😀", .{ 3, 7 });
    try expectFind("\\101", "A", .{ 0, 1 });
    try expectFind("\\Qa.b*\\E+", "a.b**", .{ 0, 5 });
    try expectFind("a{", "a{", .{ 0, 2 });
    try expectFind("a{,2}", "a{,2}", .{ 0, 5 });
    try expectFind("", "abc", .{ 0, 0 });
    try expectFind("zażółć", "Zażółć zażółć", .{ 11, 21 });
}

test "dot and UTF-8" {
    try expectFind("^.$", "ż", .{ 0, 2 });
    try expectFind("^.$", "😀", .{ 0, 4 });
    try expectFind("^..$", "ż", null);
    try expectFind("a.c", "a\nc", null);
    try expectFind("(?s)a.c", "a\nc", .{ 0, 3 });
    try expectFind("a.c", "a\xffc", .{ 0, 3 }); // invalid byte counts as one char
}

test "character classes" {
    try expectFind("[abc]+", "xxbcay", .{ 2, 5 });
    try expectFind("[^a-z]+", "abc123def", .{ 3, 6 });
    try expectFind("[\\d\\s]+", "ab1 2c", .{ 2, 5 });
    try expectFind("[[:alpha:]]+", "12ab34", .{ 2, 4 });
    try expectFind("[[:^digit:]]+", "12ab34", .{ 2, 4 });
    try expectFind("[ąę]", "zęby", .{ 1, 3 });
    try expectFind("[^ą]", "ą", null);
    try expectFind("[ą-ż]+", "abżź", .{ 2, 6 });
    try expectFind("[a-]+", "x-a-", .{ 1, 4 });
    try expectFind("[]a]+", "x]a]", .{ 1, 4 });
    try expectFind("[\\]\\-]+", "a]-", .{ 1, 3 });
    try expectFind("\\d+", "abc123", .{ 3, 6 });
    try expectFind("\\D+", "12ab3", .{ 2, 4 });
    try expectFind("\\w+", "  foo_1 ", .{ 2, 7 });
    try expectFind("\\W+", "ab, cd", .{ 2, 4 });
    try expectFind("\\S+", "  xy ", .{ 2, 4 });
}

test "anchors and word boundaries" {
    try expectFind("^abc$", "abc", .{ 0, 3 });
    try expectFind("^abc$", "abcd", null);
    try expectFind("^b", "ab", null);
    try expectFind("\\Aab\\z", "ab", .{ 0, 2 });
    try expectFind("a$", "a\n", null);
    try expectFind("(?m)^b$", "a\nb\nc", .{ 2, 3 });
    try expectFind("\\bfoo\\b", "a foo b", .{ 2, 5 });
    try expectFind("\\bfoo\\b", "afoo", null);
    try expectFind("\\Boo", "foo", .{ 1, 3 });
}

test "groups and alternation" {
    try expectFind("(?:ab)+", "ababx", .{ 0, 4 });
    try expectFind("(?P<x>a|b)c", "zbc", .{ 1, 3 });
    try expectFind("(?<name>x)y", "xy", .{ 0, 2 });
    try expectFind("cat|dog", "hotdog", .{ 3, 6 });
    try expectFind("a(|b)c", "ac", .{ 0, 2 });
    try expectFind("()", "x", .{ 0, 0 });
}

test "leftmost-first semantics" {
    try expectFind("a|ab", "ab", .{ 0, 1 });
    try expectFind("ab|a", "ab", .{ 0, 2 });
    try expectFind("ab|b", "xab", .{ 1, 3 });
    try expectFind("(a|ab)(c|bcd)", "abcd", .{ 0, 4 });
    try expectFind("a*", "baa", .{ 0, 0 });
    try expectFind("x*y", "aaxxy", .{ 2, 5 });
}

test "greedy, lazy and counted repetition" {
    try expectFind("a+", "aaa", .{ 0, 3 });
    try expectFind("a+?", "aaa", .{ 0, 1 });
    try expectFind("a*?b", "aab", .{ 0, 3 });
    try expectFind("<.*>", "<a><b>", .{ 0, 6 });
    try expectFind("<.*?>", "<a><b>", .{ 0, 3 });
    try expectFind("a??b", "ab", .{ 0, 2 });
    try expectFind("a{3}", "aa", null);
    try expectFind("a{2,3}", "aaaa", .{ 0, 3 });
    try expectFind("a{2,3}?", "aaaa", .{ 0, 2 });
    try expectFind("^a{2,}$", "aaaaa", .{ 0, 5 });
    try expectFind("^a{0,2}$", "aaa", null);
    try expectFind("(?U)a+", "aaa", .{ 0, 1 });
    try expectFind("(?U)a+?", "aaa", .{ 0, 3 });
}

test "case-insensitive" {
    try expectFind("(?i)hello", "Say HeLLo", .{ 4, 9 });
    try expectFind("(?i)zażółć gęślą jaźń", "ZAŻÓŁĆ GĘŚLĄ JAŹŃ", .{ 0, 26 });
    try expectFind("(?i)Ł", "ł", .{ 0, 2 });
    try expectFind("(?i)[ą-ć]", "Ć", .{ 0, 2 });
    try expectFind("(?i)[^ą]", "Ą", null);
    try expectFind("(?i)k", "\u{212A}", .{ 0, 3 });
    try expectFind("(?i:ab)c", "ABc", .{ 0, 3 });
    try expectFind("(?i:ab)c", "ABC", null);
    try expectFind("(?i)a(?-i)b", "Ab", .{ 0, 2 });
    try expectFind("(?i)a(?-i)b", "AB", null);
    try expectFind("ą", "Ą", null);
}

test "pathological patterns run in linear time" {
    const n = 30_000;
    const as = try testing.allocator.alloc(u8, n + 1);
    defer testing.allocator.free(as);
    @memset(as, 'a');
    as[n] = 'x';
    try expectFind("(a*)*[bc]", as, null);
    try expectFind("(a|aa)*[cd]", as, null);
    try expectFind("(x+x+)+y", as, null);
    try expectFind("(a*)*b", as[0..n], null);
    as[n] = 'c';
    try expectFind("(a|aa)*c", as, .{ 0, n + 1 });
    try expectFind("^(a+)+$", as[0..n], .{ 0, n });
}

test "prefilters and concurrent fallback" {
    var re = try Regex.compile(testing.allocator, "foo\\d+barbaz");
    defer re.deinit(testing.allocator);
    try testing.expectEqualStrings("foo", re.prefix);
    try testing.expectEqualStrings("barbaz", re.required);
    try testing.expect(re.find("xx foo12barbaz") != null);
    try testing.expect(!re.isMatch("foobarbaz"));
    re.scratch.busy.store(true, .monotonic); // simulate another thread using it
    try testing.expectEqual(@as(usize, 3), re.find("xx foo12barbaz").?.start);
    re.scratch.busy.store(false, .monotonic);

    var lit = try Regex.compile(testing.allocator, "needle");
    defer lit.deinit(testing.allocator);
    try testing.expect(lit.pure_literal);
    try testing.expectEqual(@as(usize, 4), lit.find("hay needle").?.start);
}

test "compile errors" {
    try expectError("(abc", "error parsing regexp: missing closing ): `(abc`");
    try expectError("abc)", "error parsing regexp: unexpected ): `abc)`");
    try expectError("a\\1", "error parsing regexp: invalid escape sequence: `\\1`");
    try expectError("(?=a)", "error parsing regexp: invalid or unsupported Perl syntax: `(?=`");
    try expectError("(?!a)", "error parsing regexp: invalid or unsupported Perl syntax: `(?!`");
    try expectError("(?<=a)b", "error parsing regexp: invalid or unsupported Perl syntax: `(?<=`");
    try expectError("[a", "error parsing regexp: missing closing ]: `[a`");
    try expectError("a**", "error parsing regexp: invalid nested repetition operator: `**`");
    try expectError("*a", "error parsing regexp: missing argument to repetition operator: `*`");
    try expectError("a{1001}", "error parsing regexp: invalid repeat count: `{1001}`");
    try expectError("a{3,2}", "error parsing regexp: invalid repeat count: `{3,2}`");
    try expectError("[z-a]", "error parsing regexp: invalid character class range: `z-a`");
    try expectError("[[:foo:]]", "error parsing regexp: invalid character class range: `[:foo:]`");
    try expectError("\\pL", "error parsing regexp: invalid character class range: `\\pL`");
    try expectError("a\\", "error parsing regexp: trailing backslash at end of expression: ``");
    try expectError("(?P<1-x>a)", "error parsing regexp: invalid named capture: `(?P<1-x>`");
    try expectError("(?x)a", "error parsing regexp: invalid or unsupported Perl syntax: `(?x`");
    try expectError("(?:a{1000}){1000}", "error parsing regexp: expression too large: `(?:a{1000}){1000}`");

    const deep = "(" ** 1001 ++ ")" ** 1001;
    var diag: Diagnostic = .{};
    try testing.expectError(error.InvalidPattern, Regex.compileDiag(testing.allocator, deep, &diag));
    try testing.expect(std.mem.startsWith(u8, diag.message(), "error parsing regexp: expression nests too deeply"));
    try testing.expectError(error.InvalidPattern, Regex.compile(testing.allocator, "a(?i"));
}
