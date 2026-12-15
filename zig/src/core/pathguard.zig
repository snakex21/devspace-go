//! Path containment: a user-supplied path must stay inside the workspace root,
//! both lexically (after resolving `.` and `..`) and physically (after
//! following symlinks and junctions). Proof scope: workspace-only mode
//! ("outsideAccess.mode = off"). Extra roots, the denied list and full-disk
//! mode are specified in docs/DESIGN.md.

const std = @import("std");
const builtin = @import("builtin");

pub const Error = error{ OutsideRoot, OutsideViaLink, InvalidPath, OutOfMemory };

const is_windows = builtin.os.tag == .windows;

/// Paths that are never accepted: UNC and device paths (`\\server\x`,
/// `\\?\C:\`, `\\.\pipe`), NTFS alternate data streams (`file:stream`) and
/// drive-relative paths (`C:foo`).
pub fn isRefusedSyntax(p: []const u8) bool {
    if (p.len == 0) return true;
    if (std.mem.indexOfScalar(u8, p, 0) != null) return true;
    if (!is_windows) return false;
    if (p.len >= 2 and isSep(p[0]) and isSep(p[1])) return true;
    // A colon is only allowed as the drive separator `X:` followed by a slash.
    if (std.mem.indexOfScalar(u8, p, ':')) |i| {
        if (i != 1 or !std.ascii.isAlphabetic(p[0])) return true;
        if (p.len == 2 or !isSep(p[2])) return true;
        if (std.mem.indexOfScalarPos(u8, p, 2, ':') != null) return true;
    }
    return false;
}

fn isSep(c: u8) bool {
    return c == '/' or (is_windows and c == '\\');
}

/// True when `child` equals `root` or lies below it (separator boundary).
/// Windows compares ASCII case-insensitively (the full design uses
/// CompareStringOrdinal with ignore-case for non-ASCII names).
pub fn isWithin(root: []const u8, child: []const u8) bool {
    var r = root;
    while (r.len > 1 and isSep(r[r.len - 1]) and !(is_windows and r.len == 3 and r[1] == ':')) r = r[0 .. r.len - 1];
    if (child.len < r.len) return false;
    const head = child[0..r.len];
    const same = if (is_windows) std.ascii.eqlIgnoreCase(head, r) else std.mem.eql(u8, head, r);
    if (!same) return false;
    if (child.len == r.len) return true;
    return isSep(r[r.len - 1]) or isSep(child[r.len]);
}

/// Strips the `\\?\` prefix that Windows APIs may return.
fn stripVerbatim(p: []const u8) []const u8 {
    if (std.mem.startsWith(u8, p, "\\\\?\\") and p.len > 6 and p[5] == ':') return p[4..];
    return p;
}

/// Resolves `user_path` (relative to `root_real` or absolute) and returns the
/// absolute path if it stays inside `root_real`. `root_real` must already be
/// canonical (realpath). A path that does not exist yet is checked lexically
/// and through its nearest existing parent.
pub fn resolveInside(arena: std.mem.Allocator, root_real: []const u8, user_path: []const u8) Error![]const u8 {
    if (isRefusedSyntax(user_path)) return error.InvalidPath;
    const joined = if (std.fs.path.isAbsolute(user_path))
        try arena.dupe(u8, user_path)
    else
        try std.fs.path.join(arena, &.{ root_real, user_path });
    const lexical = try std.fs.path.resolve(arena, &.{joined});
    if (!isWithin(root_real, lexical)) return error.OutsideRoot;

    // Physical check: follow links on the longest existing prefix.
    var probe: []const u8 = lexical;
    while (true) {
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        if (std.fs.cwd().realpath(probe, &buf)) |real| {
            if (!isWithin(root_real, stripVerbatim(real))) return error.OutsideViaLink;
            break;
        } else |_| {
            const parent = std.fs.path.dirname(probe) orelse break;
            if (parent.len >= probe.len) break;
            probe = parent;
        }
    }
    return lexical;
}

test "isWithin boundaries" {
    if (!is_windows) return error.SkipZigTest;
    try std.testing.expect(isWithin("C:\\a\\b", "C:\\a\\b"));
    try std.testing.expect(isWithin("C:\\a\\b", "c:\\A\\B\\x.txt"));
    try std.testing.expect(!isWithin("C:\\a\\b", "C:\\a\\bc"));
    try std.testing.expect(!isWithin("C:\\a\\b", "C:\\a"));
    try std.testing.expect(isWithin("C:\\", "C:\\x"));
}

test "refused syntax" {
    if (!is_windows) return error.SkipZigTest;
    try std.testing.expect(isRefusedSyntax("\\\\server\\share\\x"));
    try std.testing.expect(isRefusedSyntax("\\\\?\\C:\\x"));
    try std.testing.expect(isRefusedSyntax("a.txt:secret"));
    try std.testing.expect(isRefusedSyntax("C:foo"));
    try std.testing.expect(!isRefusedSyntax("C:\\foo"));
    try std.testing.expect(!isRefusedSyntax("sub/a.txt"));
}

test "resolveInside rejects escapes" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.makePath("root/sub");
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const root = try tmp.dir.realpath("root", &buf);
    _ = try resolveInside(arena, root, "sub/x.txt");
    _ = try resolveInside(arena, root, "sub/../y.txt");
    try std.testing.expectError(error.OutsideRoot, resolveInside(arena, root, "../x.txt"));
    try std.testing.expectError(error.OutsideRoot, resolveInside(arena, root, "sub/../../x.txt"));
}
