//! Search tools: grep (RE2 subset, per line) and glob (base-name match),
//! with Go's walk order, skip lists, limits and output texts.

const std = @import("std");
const paths = @import("paths.zig");
const common = @import("tool_common.zig");
const regex = @import("regex.zig");
const fs_tools = @import("tools_fs.zig");
const Ctx = common.Ctx;
const Result = common.Result;
const Args = std.json.ObjectMap;

const grep_time_limit_ns = 20 * std.time.ns_per_s;
const max_depth = 256;

const Walker = struct {
    c: *const Ctx,
    search_root: []const u8,
    hide: bool,
    timer: std.time.Timer,
    stop: bool = false,
    ctx: *anyopaque,
    onFile: *const fn (ctx: *anyopaque, w: *Walker, path: []const u8, name: []const u8) anyerror!void,
    /// Checked before each entry; true ends the walk (Go SkipAll).
    shouldStop: *const fn (ctx: *anyopaque, w: *Walker) bool,

    fn run(w: *Walker) !void {
        const st = paths.lstat(w.c.a, w.search_root);
        if (st.kind == .file) return w.onFile(w.ctx, w, w.search_root, std.fs.path.basename(w.search_root));
        if (st.kind == .dir) try w.walkDir(w.search_root, 0);
    }

    fn walkDir(w: *Walker, dir_path: []const u8, depth: usize) anyerror!void {
        if (depth > max_depth) return;
        var dir = std.fs.cwd().openDir(dir_path, .{ .iterate = true }) catch return;
        defer dir.close();
        const a = w.c.a;
        var entries: std.ArrayList(std.fs.Dir.Entry) = .empty;
        var it = dir.iterate();
        while (it.next() catch null) |e| try entries.append(a, .{ .name = try a.dupe(u8, e.name), .kind = e.kind });
        std.mem.sort(std.fs.Dir.Entry, entries.items, {}, struct {
            fn lt(_: void, x: std.fs.Dir.Entry, y: std.fs.Dir.Entry) bool {
                return std.mem.lessThan(u8, x.name, y.name);
            }
        }.lt);
        for (entries.items) |e| {
            if (w.stop or w.shouldStop(w.ctx, w) or isCancelled(w.c)) {
                w.stop = true;
                return;
            }
            const p = try std.fs.path.join(a, &.{ dir_path, e.name });
            if (w.c.guard().skipWhileWalking(a, p, w.hide)) continue;
            switch (e.kind) {
                .directory => {
                    if (common.isSkippedToolDir(e.name)) continue;
                    if (paths.lstat(a, p).link) continue; // links are not followed
                    try w.walkDir(p, depth + 1);
                },
                .file => try w.onFile(w.ctx, w, p, e.name),
                else => {},
            }
            if (w.stop) return;
        }
    }
};

fn isCancelled(c: *const Ctx) bool {
    const ev = c.cancel_event orelse return false;
    return WaitForSingleObject(ev, 0) == 0;
}
extern "kernel32" fn WaitForSingleObject(std.os.windows.HANDLE, u32) callconv(.winapi) u32;

fn resolveScope(c: *const Ctx, args: Args, failure: *?Result) !?struct { root: []const u8, path: []const u8, outside: bool } {
    var d: paths.Diag = .{};
    const ws = c.reg.get(c.a, fs_tools.str(args, "workspaceId"), c.origin, &d) catch |e| switch (e) {
        error.Denied => {
            failure.* = try common.failMsg(c, common.zero_result, d.msg);
            return null;
        },
        else => return e,
    };
    d = .{};
    const r = c.guard().resolve(c.a, ws.root, fs_tools.str(args, "path"), .read, &d) catch |e| switch (e) {
        error.Denied => {
            failure.* = try common.failMsg(c, common.zero_result, d.msg);
            return null;
        },
        else => return e,
    };
    return .{ .root = ws.root, .path = r.path, .outside = r.outside };
}

// -------------------------------------------------------------------- grep

const GrepState = struct {
    re: *const regex.Regex,
    include: []const u8,
    root: []const u8,
    out: std.ArrayList(u8) = .empty,
    matches: usize = 0,
    skipped: usize = 0,
    buf: []u8,

    fn stopCheck(ctx: *anyopaque, w: *Walker) bool {
        const s: *GrepState = @ptrCast(@alignCast(ctx));
        return w.timer.read() > grep_time_limit_ns or s.matches >= common.max_search_matches;
    }

    fn onFile(ctx: *anyopaque, w: *Walker, path: []const u8, name: []const u8) anyerror!void {
        const s: *GrepState = @ptrCast(@alignCast(ctx));
        const a = w.c.a;
        if (s.include.len > 0 and !(globMatch(s.include, name) catch false)) return;
        if (common.looksBinaryPath(path)) {
            s.skipped += 1;
            return;
        }
        var file = std.fs.cwd().openFile(path, .{}) catch return;
        defer file.close();
        const st = file.stat() catch return;
        if (st.size > common.max_search_file_bytes) {
            s.skipped += 1;
            return;
        }
        var fr = file.reader(s.buf);
        var line_no: usize = 0;
        var rel: ?[]const u8 = null;
        while (true) {
            const line = fr.interface.takeDelimiter('\n') catch break orelse break;
            line_no += 1;
            const text = if (line.len > 0 and line[line.len - 1] == '\r') line[0 .. line.len - 1] else line;
            if (!s.re.isMatch(text)) continue;
            if (rel == null) rel = try paths.formatPath(a, path, s.root);
            if (s.out.items.len > 0) try s.out.append(a, '\n');
            // Go keeps the CR in the printed line (bufio.ScanLines drops it,
            // so it is never there); print the scanned text.
            try s.out.print(a, "{s}:{d}:{s}", .{ rel.?, line_no, text });
            s.matches += 1;
            if (s.matches >= common.max_search_matches) break;
        }
    }
};

pub fn grep(c: *const Ctx, args: Args) !Result {
    const z = common.zero_result;
    var failure: ?Result = null;
    const scope = (try resolveScope(c, args, &failure)) orelse return failure.?;
    const pattern = fs_tools.str(args, "pattern");
    var diag: regex.Diagnostic = .{};
    var re = regex.Regex.compileDiag(c.a, pattern, &diag) catch |e| switch (e) {
        error.InvalidPattern => return common.fail(c, z, "invalid regex pattern: {s}", .{diag.message()}),
        else => return e,
    };
    defer re.deinit(c.a);
    var state: GrepState = .{ .re = &re, .include = fs_tools.str(args, "include"), .root = scope.root, .buf = try c.a.alloc(u8, 1024 * 1024 + 1) };
    var w: Walker = .{
        .c = c,
        .search_root = scope.path,
        .hide = c.guard().hidesWhileWalking(scope.outside),
        .timer = try std.time.Timer.start(),
        .ctx = &state,
        .onFile = GrepState.onFile,
        .shouldStop = GrepState.stopCheck,
    };
    try w.run();
    var out = state.out;
    if (out.items.len == 0) {
        try out.print(c.a, "No matches found for pattern: {s}", .{pattern});
    } else if (state.matches >= common.max_search_matches) {
        try out.print(c.a, "\n\n[truncated after {d} matches]", .{common.max_search_matches});
    }
    if (state.skipped > 0) try out.print(c.a, "\n[skipped {d} large/binary files]", .{state.skipped});
    return common.ok(c, try common.truncateOutput(c.a, try common.validUtf8(c.a, out.items)));
}

// -------------------------------------------------------------------- glob

const GlobState = struct {
    pattern: []const u8,
    root: []const u8,
    matches: std.ArrayList([]const u8) = .empty,

    fn stopCheck(ctx: *anyopaque, _: *Walker) bool {
        const s: *GlobState = @ptrCast(@alignCast(ctx));
        return s.matches.items.len >= common.max_search_matches;
    }

    fn onFile(ctx: *anyopaque, w: *Walker, path: []const u8, name: []const u8) anyerror!void {
        const s: *GlobState = @ptrCast(@alignCast(ctx));
        const hit = if (std.mem.indexOfAny(u8, s.pattern, "/\\") != null)
            globPathMatch(s.pattern, relativeTo(w.search_root, path)) catch false
        else
            globMatch(s.pattern, name) catch false;
        if (!hit or common.looksBinaryPath(path)) return;
        const st = std.fs.cwd().statFile(path) catch return;
        if (st.size > common.max_search_file_bytes) return;
        try s.matches.append(w.c.a, try paths.formatPath(w.c.a, path, s.root));
    }
};

pub fn glob(c: *const Ctx, args: Args) !Result {
    var failure: ?Result = null;
    const scope = (try resolveScope(c, args, &failure)) orelse return failure.?;
    const pattern = fs_tools.str(args, "pattern");
    var state: GlobState = .{ .pattern = pattern, .root = scope.root };
    var w: Walker = .{
        .c = c,
        .search_root = scope.path,
        .hide = c.guard().hidesWhileWalking(scope.outside),
        .timer = try std.time.Timer.start(),
        .ctx = &state,
        .onFile = GlobState.onFile,
        .shouldStop = GlobState.stopCheck,
    };
    try w.run();
    var out: std.ArrayList(u8) = .empty;
    for (state.matches.items, 0..) |m, i| {
        if (i > 0) try out.append(c.a, '\n');
        try out.appendSlice(c.a, m);
    }
    if (out.items.len == 0) {
        try out.print(c.a, "No files found matching: {s}", .{pattern});
    } else if (state.matches.items.len >= common.max_search_matches) {
        try out.print(c.a, "\n\n[truncated after {d} files]", .{common.max_search_matches});
    }
    return common.ok(c, try common.truncateOutput(c.a, try common.validUtf8(c.a, out.items)));
}

// --------------------------------------------------------- filepath.Match

fn relativeTo(root: []const u8, path: []const u8) []const u8 {
    if (path.len > root.len and std.ascii.startsWithIgnoreCase(path, root)) {
        const rest = path[root.len..];
        return std.mem.trimLeft(u8, rest, "/\\");
    }
    return std.fs.path.basename(path);
}

/// A pattern with separators matches the path below the search folder,
/// part by part; a `**` part matches any number of folders (also none):
/// `**/*.txt`, `src/**/test_*.zig`, `docs/*.md`.
pub fn globPathMatch(pattern: []const u8, rel: []const u8) error{BadPattern}!bool {
    var pp: [64][]const u8 = undefined;
    var rp: [300][]const u8 = undefined;
    const np = split(pattern, &pp) orelse return error.BadPattern;
    const nr = split(rel, &rp) orelse return false;
    for (pp[0..np]) |part| if (!std.mem.eql(u8, part, "**")) try validatePattern(part);
    return partsMatch(pp[0..np], rp[0..nr]);
}

fn split(s: []const u8, out: [][]const u8) ?usize {
    var n: usize = 0;
    var it = std.mem.tokenizeAny(u8, s, "/\\");
    while (it.next()) |part| {
        if (std.mem.eql(u8, part, ".")) continue;
        if (n == out.len) return null;
        out[n] = part;
        n += 1;
    }
    return n;
}

fn partsMatch(pat: []const []const u8, rel: []const []const u8) bool {
    if (pat.len == 0) return rel.len == 0;
    if (std.mem.eql(u8, pat[0], "**")) {
        var k: usize = 0;
        while (k <= rel.len) : (k += 1) if (partsMatch(pat[1..], rel[k..])) return true;
        return false;
    }
    if (rel.len == 0) return false;
    if (!(matchAt(pat[0], rel[0]))) return false;
    return partsMatch(pat[1..], rel[1..]);
}

test "glob with folders" {
    try std.testing.expect(try globPathMatch("**/*.txt", "a.txt"));
    try std.testing.expect(try globPathMatch("**/*.txt", "x\\y\\a.txt"));
    try std.testing.expect(!try globPathMatch("**/*.txt", "x\\a.md"));
    try std.testing.expect(try globPathMatch("src/**/t_*.zig", "src\\a\\b\\t_1.zig"));
    try std.testing.expect(!try globPathMatch("src/*.zig", "src\\a\\t.zig"));
    try std.testing.expect(try globPathMatch("docs/*.md", "docs\\x.md"));
}

/// Go filepath.Match on Windows (no backslash escapes; `*` and `?` do not
/// match a separator). Works on code points.
pub fn globMatch(pattern: []const u8, name: []const u8) error{BadPattern}!bool {
    try validatePattern(pattern);
    return matchAt(pattern, name);
}

fn isSepCp(cp: u21) bool {
    return cp == '\\' or cp == '/';
}

fn decode(s: []const u8, i: usize) struct { cp: u21, len: usize } {
    const n = std.unicode.utf8ByteSequenceLength(s[i]) catch return .{ .cp = 0xFFFD, .len = 1 };
    if (i + n > s.len) return .{ .cp = 0xFFFD, .len = 1 };
    const cp = std.unicode.utf8Decode(s[i .. i + n]) catch return .{ .cp = 0xFFFD, .len = 1 };
    return .{ .cp = cp, .len = n };
}

fn validatePattern(p: []const u8) error{BadPattern}!void {
    var i: usize = 0;
    while (i < p.len) {
        if (p[i] == '[') {
            const end = classEnd(p, i) orelse return error.BadPattern;
            i = end;
        } else i += 1;
    }
}

/// Index just past the closing `]` of the class starting at `start`.
fn classEnd(p: []const u8, start: usize) ?usize {
    var i = start + 1;
    if (i < p.len and p[i] == '^') i += 1;
    if (i < p.len and p[i] == ']') return null; // Go: empty class is a bad pattern
    while (i < p.len) : (i += 1) {
        if (p[i] == ']') return i + 1;
    }
    return null;
}

fn classMatches(p: []const u8, start: usize, end: usize, cp: u21) bool {
    var i = start + 1;
    var negate = false;
    if (p[i] == '^') {
        negate = true;
        i += 1;
    }
    var matched = false;
    while (i < end - 1) {
        const lo = decode(p, i);
        i += lo.len;
        var hi = lo.cp;
        if (i + 1 < end - 1 and p[i] == '-') {
            const h = decode(p, i + 1);
            hi = h.cp;
            i += 1 + h.len;
        }
        if (lo.cp <= cp and cp <= hi) matched = true;
    }
    return matched != negate;
}

fn matchAt(p: []const u8, s: []const u8) bool {
    var pi: usize = 0;
    var si: usize = 0;
    var star_p: ?usize = null;
    var star_s: usize = 0;
    while (si < s.len) {
        if (pi < p.len) {
            switch (p[pi]) {
                '*' => {
                    star_p = pi;
                    star_s = si;
                    pi += 1;
                    continue;
                },
                '?' => {
                    const d = decode(s, si);
                    if (!isSepCp(d.cp)) {
                        pi += 1;
                        si += d.len;
                        continue;
                    }
                },
                '[' => {
                    const end = classEnd(p, pi).?;
                    const d = decode(s, si);
                    if (!isSepCp(d.cp) and classMatches(p, pi, end, d.cp)) {
                        pi = end;
                        si += d.len;
                        continue;
                    }
                },
                else => {
                    const pd = decode(p, pi);
                    const sd = decode(s, si);
                    if (pd.cp == sd.cp) {
                        pi += pd.len;
                        si += sd.len;
                        continue;
                    }
                },
            }
        }
        // Backtrack: let the last star absorb one more code point (not a separator).
        if (star_p) |sp| {
            const d = decode(s, star_s);
            if (isSepCp(d.cp)) return false;
            star_s += d.len;
            si = star_s;
            pi = sp + 1;
            continue;
        }
        return false;
    }
    while (pi < p.len and p[pi] == '*') pi += 1;
    return pi == p.len;
}

test "globMatch like filepath.Match" {
    try std.testing.expect(try globMatch("*.go", "main.go"));
    try std.testing.expect(!try globMatch("*.go", "main.zig"));
    try std.testing.expect(try globMatch("a?c", "abc"));
    try std.testing.expect(try globMatch("[a-c]x", "bx"));
    try std.testing.expect(!try globMatch("[^a-c]x", "bx"));
    try std.testing.expect(try globMatch("*", "zażółć.txt"));
    try std.testing.expect(try globMatch("?ółć", "żółć"));
    try std.testing.expect(!try globMatch("*.md", "src/x.md"[4..] ++ "/"));
    try std.testing.expectError(error.BadPattern, globMatch("[abc", "a"));
    try std.testing.expect(try globMatch("AGENTS.md", "AGENTS.md"));
    try std.testing.expect(!try globMatch("agents.md", "AGENTS.md"));
}

test {
    std.testing.refAllDecls(@This());
}
