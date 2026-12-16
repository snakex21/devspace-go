//! Path primitives shared by the workspace registry, the access policy and
//! the tools. Semantics and error texts follow devspace-go
//! (internal/workspace/roots.go, canonical_windows.go, access.go).
//!
//! All functions take an arena allocator: results live as long as the request.
//! Errors that the user sees carry a message in `Diag`.

const std = @import("std");
const builtin = @import("builtin");

pub const is_windows = builtin.os.tag == .windows;
pub const sep: u8 = if (is_windows) '\\' else '/';

/// Error with a user-facing message (the text Go returns).
pub const Diag = struct {
    msg: []const u8 = "",
    /// True when the message ends in Go's ErrOutsideRoot ("outside workspace root").
    outside_root: bool = false,

    pub fn set(d: *Diag, a: std.mem.Allocator, comptime fmt: []const u8, args: anytype) error{ Denied, OutOfMemory } {
        d.msg = try std.fmt.allocPrint(a, fmt, args);
        return error.Denied;
    }
};

pub const Error = error{ Denied, OutOfMemory };

pub fn isSep(c: u8) bool {
    return c == '/' or (is_windows and c == '\\');
}

/// Go's filepath.IsAbs: on Windows a drive letter plus a separator, or a UNC
/// path (`\\host\share`).
pub fn isAbs(p: []const u8) bool {
    if (!is_windows) return p.len > 0 and p[0] == '/';
    if (p.len >= 3 and std.ascii.isAlphabetic(p[0]) and p[1] == ':' and isSep(p[2])) return true;
    return p.len >= 2 and isSep(p[0]) and isSep(p[1]);
}

/// Go's filepath.VolumeName (only the parts that matter here): "C:" for a
/// drive path, the `\\host\share` / `\\?\...` prefix for others, "" if none.
pub fn volumeName(p: []const u8) []const u8 {
    if (!is_windows) return "";
    if (p.len >= 2 and std.ascii.isAlphabetic(p[0]) and p[1] == ':') return p[0..2];
    if (p.len >= 2 and isSep(p[0]) and isSep(p[1])) {
        // \\host\share or \\?\X or \\.\X: up to the end of the second component.
        var i: usize = 2;
        var comps: usize = 0;
        while (i < p.len) : (i += 1) {
            if (isSep(p[i])) {
                comps += 1;
                if (comps == 2) return p[0..i];
            }
        }
        return p;
    }
    return "";
}

/// Lexical clean (Go filepath.Clean) of an absolute path.
pub fn clean(a: std.mem.Allocator, p: []const u8) ![]const u8 {
    if (p.len == 0) return ".";
    if (is_windows) {
        if (!isAbs(p)) {
            // Relative: collapse via resolve relative to a fake root, then strip it.
            const r = try std.fs.path.resolveWindows(a, &.{ "Z:\\", p });
            return r[3..];
        }
        return std.fs.path.resolveWindows(a, &.{p});
    }
    return std.fs.path.resolvePosix(a, &.{p});
}

pub fn join(a: std.mem.Allocator, base: []const u8, rest: []const u8) ![]const u8 {
    return clean(a, try std.fs.path.join(a, &.{ base, rest }));
}

/// Lowercases for case-insensitive comparison (Windows: full Unicode via
/// CharLowerBuffW, like Go's strings.ToLower for the scripts that matter).
pub fn foldCase(a: std.mem.Allocator, s: []const u8) ![]const u8 {
    if (!is_windows) return s;
    var ascii = true;
    for (s) |c| if (c >= 0x80) {
        ascii = false;
        break;
    };
    if (ascii) return std.ascii.allocLowerString(a, s);
    const w = std.unicode.utf8ToUtf16LeAlloc(a, s) catch return std.ascii.allocLowerString(a, s);
    _ = CharLowerBuffW(w.ptr, @intCast(w.len));
    return std.unicode.utf16LeToUtf8Alloc(a, w) catch std.ascii.allocLowerString(a, s);
}
extern "user32" fn CharLowerBuffW([*]u16, u32) callconv(.winapi) u32;

pub fn eqlFold(a: std.mem.Allocator, x: []const u8, y: []const u8) bool {
    if (!is_windows) return std.mem.eql(u8, x, y);
    if (std.ascii.eqlIgnoreCase(x, y)) return true;
    const fx = foldCase(a, x) catch return false;
    const fy = foldCase(a, y) catch return false;
    return std.mem.eql(u8, fx, fy);
}

/// Go IsPathInsideRoot: target equals root or lies below it.
pub fn isInsideRoot(a: std.mem.Allocator, target: []const u8, root: []const u8) bool {
    const t0 = clean(a, target) catch return false;
    const r0 = clean(a, root) catch return false;
    const t = foldCase(a, t0) catch return false;
    var r = foldCase(a, r0) catch return false;
    if (std.mem.eql(u8, t, r)) return true;
    if (r.len == 0 or r[r.len - 1] != sep) r = std.mem.concat(a, u8, &.{ r, &.{sep} }) catch return false;
    if (std.mem.startsWith(u8, t, r)) return true;
    return std.mem.eql(u8, t, r[0 .. r.len - 1]);
}

/// Like `isInsideRoot`, but on macOS also ignoring ASCII case: its usual
/// file system is case-insensitive, so `~/.SSH` is `~/.ssh`. Only for deny
/// checks, where folding too much can only block more.
pub fn isInsideFold(a: std.mem.Allocator, target: []const u8, root: []const u8) bool {
    if (builtin.os.tag.isDarwin()) {
        const t = std.ascii.allocLowerString(a, target) catch return true;
        const r = std.ascii.allocLowerString(a, root) catch return true;
        return isInsideRoot(a, t, r);
    }
    return isInsideRoot(a, target, root);
}

/// `foldCase` for deny checks: also ASCII-folds on macOS (see isInsideFold).
pub fn foldDeny(a: std.mem.Allocator, s: []const u8) ![]const u8 {
    if (builtin.os.tag.isDarwin()) return std.ascii.allocLowerString(a, s);
    return foldCase(a, s);
}

pub fn samePath(a: std.mem.Allocator, x: []const u8, y: []const u8) bool {
    return isInsideRoot(a, x, y) and isInsideRoot(a, y, x);
}

/// Go filepath.Rel restricted to "is `p` inside `base`": returns the relative
/// part, "." for the same path, null otherwise.
pub fn relInside(a: std.mem.Allocator, base: []const u8, p: []const u8) ?[]const u8 {
    const b = clean(a, base) catch return null;
    const t = clean(a, p) catch return null;
    if (!isInsideRoot(a, t, b)) return null;
    if (t.len == b.len) return ".";
    var rest = t[b.len..];
    while (rest.len > 0 and isSep(rest[0])) rest = rest[1..];
    return rest;
}

/// Go workspace.FormatPath: relative with forward slashes when inside the
/// root, otherwise the absolute path with forward slashes.
pub fn formatPath(a: std.mem.Allocator, p: []const u8, root: []const u8) ![]const u8 {
    const out = try a.dupe(u8, relInside(a, root, p) orelse p);
    if (is_windows) std.mem.replaceScalar(u8, out, '\\', '/');
    return out;
}

pub fn homeDir(a: std.mem.Allocator) ![]const u8 {
    return std.process.getEnvVarOwned(a, if (is_windows) "USERPROFILE" else "HOME") catch error.OutOfMemory;
}

/// Go lexicalCandidate.
pub fn lexicalCandidate(a: std.mem.Allocator, clean_root: []const u8, input: []const u8, d: *Diag) Error![]const u8 {
    if (std.mem.indexOfScalar(u8, input, 0) != null) return d.set(a, "path contains a NUL byte", .{});
    if (std.mem.trim(u8, input, " \t\r\n").len == 0) return clean_root;
    if (isAbs(input)) return try clean(a, input);
    if (input.len >= 2 and input[0] == '~' and (input[1] == '/' or (is_windows and input[1] == '\\'))) {
        const home = homeDir(a) catch return d.set(a, "cannot resolve home directory", .{});
        return try join(a, home, input[2..]);
    }
    if (volumeName(input).len != 0 or (is_windows and (input[0] == '\\' or input[0] == '/')))
        return d.set(a, "path {s} is outside workspace root (drive-relative or rooted paths are ambiguous; use an absolute path)", .{input});
    return try join(a, clean_root, input);
}

// ------------------------------------------------------------ Windows FS

const windows = std.os.windows;
extern "kernel32" fn GetFileAttributesW([*:0]const u16) callconv(.winapi) u32;
extern "kernel32" fn CreateFileW([*:0]const u16, u32, u32, ?*anyopaque, u32, u32, ?windows.HANDLE) callconv(.winapi) windows.HANDLE;
extern "kernel32" fn GetFinalPathNameByHandleW(windows.HANDLE, [*]u16, u32, u32) callconv(.winapi) u32;
const INVALID_FILE_ATTRIBUTES: u32 = 0xFFFFFFFF;
const FILE_ATTRIBUTE_DIRECTORY: u32 = 0x10;
const FILE_ATTRIBUTE_REPARSE_POINT: u32 = 0x400;

/// UTF-16 for Win32 calls. Accepts WTF-8 (names with unpaired surrogates).
/// Long absolute paths get the `\\?\` prefix, which Win32 needs past
/// MAX_PATH; the path is cleaned first because the prefix turns off
/// normalisation.
pub fn toW(a: std.mem.Allocator, p: []const u8) ![:0]u16 {
    var path = p;
    if (p.len >= 240 and isAbs(p) and !std.mem.startsWith(u8, p, "\\\\?\\")) {
        const c = try clean(a, p);
        path = if (std.mem.startsWith(u8, c, "\\\\"))
            try std.mem.concat(a, u8, &.{ "\\\\?\\UNC\\", c[2..] })
        else
            try std.mem.concat(a, u8, &.{ "\\\\?\\", c });
    }
    return std.unicode.wtf8ToWtf16LeAllocZ(a, path) catch error.OutOfMemory;
}

pub const Kind = enum { missing, file, dir };

/// Lstat-like: kind plus whether the entry is a reparse point (symlink,
/// junction, mount point). Missing or inaccessible gives `.missing`.
pub fn lstat(a: std.mem.Allocator, p: []const u8) struct { kind: Kind, link: bool } {
    if (!is_windows) {
        const st = std.posix.fstatat(std.posix.AT.FDCWD, p, std.posix.AT.SYMLINK_NOFOLLOW) catch return .{ .kind = .missing, .link = false };
        const S = std.posix.S;
        return .{ .kind = if (S.ISDIR(st.mode)) .dir else .file, .link = S.ISLNK(st.mode) };
    }
    const w = toW(a, p) catch return .{ .kind = .missing, .link = false };
    const attr = GetFileAttributesW(w.ptr);
    if (attr == INVALID_FILE_ATTRIBUTES) return .{ .kind = .missing, .link = false };
    return .{
        .kind = if (attr & FILE_ATTRIBUTE_DIRECTORY != 0) .dir else .file,
        .link = attr & FILE_ATTRIBUTE_REPARSE_POINT != 0,
    };
}

/// Go realPath: the final path of an existing entry (links, junctions, 8.3
/// names and case resolved), without the `\\?\` prefix.
pub fn realPath(a: std.mem.Allocator, p: []const u8) ![]const u8 {
    if (!is_windows) {
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        if (std.fs.cwd().realpath(p, &buf)) |r| return a.dupe(u8, r) else |e| {
            // macOS resolves a path by opening it, so a file we may not read
            // (mode 000) cannot be resolved itself. If it is not a link, its
            // real path is its folder's real path plus its name; the tool
            // then reports the real problem ("Access is denied.").
            if (e != error.AccessDenied) return e;
            const st = lstat(a, p);
            if (st.link or st.kind != .file) return e;
            const parent = std.fs.path.dirname(p) orelse return e;
            const real_parent = try std.fs.cwd().realpath(parent, &buf);
            return std.fs.path.join(a, &.{ real_parent, std.fs.path.basename(p) });
        }
    }
    const w = try toW(a, p);
    const h = CreateFileW(w.ptr, 0, 7, null, 3, 0x02000000, null); // share RWD, OPEN_EXISTING, BACKUP_SEMANTICS
    if (h == windows.INVALID_HANDLE_VALUE) return error.FileNotFound;
    defer windows.CloseHandle(h);
    var buf = try a.alloc(u16, 1024);
    while (true) {
        const n = GetFinalPathNameByHandleW(h, buf.ptr, @intCast(buf.len), 0);
        if (n == 0) return error.Unexpected;
        if (n < buf.len) {
            const s = std.unicode.utf16LeToUtf8Alloc(a, buf[0..n]) catch return error.Unexpected;
            if (std.mem.startsWith(u8, s, "\\\\?\\UNC\\")) return std.mem.concat(a, u8, &.{ "\\\\", s[8..] });
            if (std.mem.startsWith(u8, s, "\\\\?\\")) {
                if (s.len >= 6 and s[5] == ':') return s[4..];
                return error.NoDriveLetter;
            }
            return s;
        }
        buf = try a.alloc(u16, n + 1);
    }
}

/// Go Canonicalize: realPath of the longest existing prefix plus the
/// missing tail.
pub fn canonicalize(a: std.mem.Allocator, p: []const u8) ![]const u8 {
    var probe = try clean(a, p);
    var tail: []const u8 = "";
    while (true) {
        if (lstat(a, probe).kind != .missing) {
            const real = try realPath(a, probe);
            if (tail.len == 0) return real;
            return join(a, real, tail);
        }
        const parent = std.fs.path.dirname(probe) orelse return clean(a, p);
        if (parent.len >= probe.len) return clean(a, p);
        const name = std.fs.path.basename(probe);
        tail = if (tail.len == 0) name else try std.fs.path.join(a, &.{ name, tail });
        probe = parent;
    }
}

/// Go hasLinkBelowRoot.
fn hasLinkBelowRoot(a: std.mem.Allocator, root: []const u8, candidate: []const u8) bool {
    const rel = relInside(a, root, candidate) orelse return true;
    if (std.mem.eql(u8, rel, ".")) return false;
    var current: []const u8 = root;
    var it = std.mem.tokenizeAny(u8, rel, if (is_windows) "\\/" else "/");
    while (it.next()) |part| {
        current = std.fs.path.join(a, &.{ current, part }) catch return true;
        const st = lstat(a, current);
        if (st.kind == .missing) return false;
        if (st.link) return true;
    }
    return false;
}

/// Go ResolveInRoot: confine `input` to `root` lexically, and physically
/// when a link is involved.
pub fn resolveInRoot(a: std.mem.Allocator, root: []const u8, input: []const u8, d: *Diag) Error![]const u8 {
    const clean_root = try clean(a, root);
    const candidate = try lexicalCandidate(a, clean_root, input, d);
    if (!isInsideRoot(a, candidate, clean_root)) {
        d.outside_root = true;
        return d.set(a, "path {s} is outside workspace root: outside workspace root", .{input});
    }
    if (!hasLinkBelowRoot(a, clean_root, candidate)) return candidate;
    const real_root = canonicalize(a, clean_root) catch |e| return d.set(a, "resolve workspace root: {s}", .{@errorName(e)});
    const real_cand = canonicalize(a, candidate) catch |e| return d.set(a, "resolve path {s}: {s}", .{ input, @errorName(e) });
    if (!isInsideRoot(a, real_cand, real_root)) {
        d.outside_root = true;
        return d.set(a, "path {s} resolves outside workspace root through a link: outside workspace root", .{input});
    }
    return candidate;
}

/// Go isReservedWindowsName.
pub fn isReservedName(name: []const u8) bool {
    var base = name;
    if (std.mem.indexOfScalar(u8, base, '.')) |i| base = base[0..i];
    base = std.mem.trimRight(u8, base, " ");
    var up: [8]u8 = undefined;
    if (base.len > up.len) return false;
    const u = std.ascii.upperString(&up, base);
    for ([_][]const u8{ "CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$" }) |r| if (std.mem.eql(u8, u, r)) return true;
    if (u.len == 4 and (std.mem.startsWith(u8, u, "COM") or std.mem.startsWith(u8, u, "LPT"))) return u[3] >= '0' and u[3] <= '9';
    return false;
}

/// Go checkPlainAbsolute (Windows: drive paths only; no streams, devices,
/// trailing dots or spaces).
pub fn checkPlainAbsolute(a: std.mem.Allocator, p: []const u8, d: *Diag) Error!void {
    if (!isAbs(p)) return d.set(a, "path {s} is not absolute", .{p});
    if (!is_windows) return;
    const vol = volumeName(p);
    if (vol.len != 2 or vol[1] != ':') return d.set(a, "UNC, device and \\\\?\\ paths are not allowed outside the workspace", .{});
    const rest = p[2..];
    if (std.mem.indexOfAny(u8, rest, ":*?\"<>|") != null) return d.set(a, "path {s} contains characters that name streams or devices", .{p});
    var it = std.mem.tokenizeAny(u8, rest, "\\/");
    while (it.next()) |part| {
        const trimmed = std.mem.trimRight(u8, part, ". ");
        if (trimmed.len != part.len and !std.mem.eql(u8, part, ".") and !std.mem.eql(u8, part, ".."))
            return d.set(a, "path component \"{s}\" ends with a dot or space, which Windows ignores", .{part});
        if (isReservedName(part)) return d.set(a, "path component \"{s}\" is a reserved device name", .{part});
    }
}

// ------------------------------------------------------------------ tests

const testing = std.testing;

test "isInsideRoot and relInside" {
    if (!is_windows) return error.SkipZigTest;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expect(isInsideRoot(a, "C:\\a\\b\\c", "C:\\a\\b"));
    try testing.expect(isInsideRoot(a, "c:\\A\\B", "C:\\a\\b\\"));
    try testing.expect(isInsideRoot(a, "C:\\Zażółć\\x", "C:\\ZAŻÓŁĆ"));
    try testing.expect(!isInsideRoot(a, "C:\\a\\bc", "C:\\a\\b"));
    try testing.expectEqualStrings("c/d.txt", try formatPath(a, "C:\\a\\b\\c\\d.txt", "C:\\a\\b"));
    try testing.expectEqualStrings("D:/x", try formatPath(a, "D:\\x", "C:\\a"));
}

test "lexicalCandidate refuses drive-relative and rooted paths" {
    if (!is_windows) return error.SkipZigTest;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var d: Diag = .{};
    try testing.expectError(error.Denied, lexicalCandidate(a, "C:\\r", "C:x", &d));
    try testing.expectError(error.Denied, lexicalCandidate(a, "C:\\r", "\\x", &d));
    try testing.expectEqualStrings("C:\\r\\x", try lexicalCandidate(a, "C:\\r", "sub\\..\\x", &d));
    try testing.expectEqualStrings("C:\\r", try lexicalCandidate(a, "C:\\r", "", &d));
}

test "checkPlainAbsolute" {
    if (!is_windows) return error.SkipZigTest;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var d: Diag = .{};
    try checkPlainAbsolute(a, "C:\\Users\\x\\file.txt", &d);
    try testing.expectError(error.Denied, checkPlainAbsolute(a, "\\\\server\\share\\x", &d));
    try testing.expectError(error.Denied, checkPlainAbsolute(a, "C:\\x\\a.txt:stream", &d));
    try testing.expectError(error.Denied, checkPlainAbsolute(a, "C:\\x\\NUL.txt", &d));
    try testing.expectError(error.Denied, checkPlainAbsolute(a, "C:\\x\\dir.\\a", &d));
}

test "resolveInRoot follows junctions" {
    if (!is_windows) return error.SkipZigTest;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.makePath("root/sub");
    try tmp.dir.makePath("outside");
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const base = try tmp.dir.realpath(".", &buf);
    const root = try std.fs.path.join(a, &.{ base, "root" });
    var d: Diag = .{};
    _ = try resolveInRoot(a, root, "sub/new.txt", &d);
    try testing.expectError(error.Denied, resolveInRoot(a, root, "../outside", &d));
    try testing.expect(d.outside_root);
    // Junction root\link -> outside (mklink /J needs no admin rights).
    const link = try std.fs.path.join(a, &.{ root, "link" });
    const target = try std.fs.path.join(a, &.{ base, "outside" });
    var child = std.process.Child.init(&.{ "cmd.exe", "/d", "/c", "mklink", "/J", link, target }, a);
    child.stdout_behavior = .Ignore;
    child.stderr_behavior = .Ignore;
    _ = try child.spawnAndWait();
    d = .{};
    try testing.expectError(error.Denied, resolveInRoot(a, root, "link/x.txt", &d));
    try testing.expect(std.mem.indexOf(u8, d.msg, "through a link") != null);
    try std.fs.cwd().deleteDir(link); // removes the junction only
}

test "paths: an unreadable file still has a real path" {
    if (is_windows) return error.SkipZigTest;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(.{ .sub_path = "denied.txt", .data = "x" });
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const dir = try tmp.dir.realpath(".", &buf);
    const p = try std.fs.path.join(a, &.{ dir, "denied.txt" });
    const f = try tmp.dir.openFile("denied.txt", .{});
    try f.chmod(0);
    f.close();
    try testing.expectEqualStrings(p, try realPath(a, p));
}
