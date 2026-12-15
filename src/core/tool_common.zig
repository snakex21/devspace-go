//! Shared tool types: request context, results, limits, text helpers.

const std = @import("std");
const access = @import("access.zig");
const paths = @import("paths.zig");
const workspaces = @import("workspaces.zig");

pub const max_tool_output_bytes = 256 * 1024;
pub const max_search_file_bytes = 2 * 1024 * 1024;
pub const max_search_matches = 500;

/// Per-call context. `a` is the request arena.
pub const Ctx = struct {
    a: std.mem.Allocator,
    reg: *workspaces.Registry,
    policy: *const access.Policy,
    origin: access.Origin,
    tool: []const u8,
    /// Signalled when the client disconnects (Windows event handle).
    cancel_event: ?std.os.windows.HANDLE = null,
    /// Extra state owned by the app (shell settings, background jobs).
    app: *anyopaque,

    pub fn guard(c: *const Ctx) access.Guard {
        return .{ .policy = c.policy, .origin = c.origin, .tool = c.tool };
    }
};

pub const Result = struct {
    text: []const u8,
    /// Serialized structuredContent, or null to omit it.
    structured: ?[]const u8 = null,
    is_error: bool = false,
};

pub const zero_result = "{\"result\":\"\"}";

/// Tool error with the zero value of the output struct (Go SDK behaviour).
pub fn fail(c: *const Ctx, zero: []const u8, comptime fmt: []const u8, args: anytype) !Result {
    return .{ .text = try validUtf8(c.a, try std.fmt.allocPrint(c.a, fmt, args)), .structured = zero, .is_error = true };
}

pub fn failMsg(c: *const Ctx, zero: []const u8, msg: []const u8) !Result {
    return .{ .text = try validUtf8(c.a, msg), .structured = zero, .is_error = true };
}

/// Success with `{"result": text}`.
pub fn ok(c: *const Ctx, text0: []const u8) !Result {
    const text = try validUtf8(c.a, text0);
    return .{ .text = text, .structured = try std.fmt.allocPrint(c.a, "{{\"result\":{f}}}", .{std.json.fmt(text, .{})}) };
}

/// Replaces invalid UTF-8 (and WTF-8 surrogates from Windows names) with U+FFFD.
pub fn validUtf8(a: std.mem.Allocator, s: []const u8) ![]const u8 {
    if (std.unicode.utf8ValidateSlice(s)) return s;
    var out: std.ArrayList(u8) = .empty;
    try out.ensureTotalCapacity(a, s.len + 16);
    var i: usize = 0;
    while (i < s.len) {
        const n = std.unicode.utf8ByteSequenceLength(s[i]) catch {
            try out.appendSlice(a, "\u{FFFD}");
            i += 1;
            continue;
        };
        if (i + n <= s.len) {
            if (std.unicode.utf8Decode(s[i .. i + n])) |_| {
                try out.appendSlice(a, s[i .. i + n]);
                i += n;
                continue;
            } else |_| {}
        }
        try out.appendSlice(a, "\u{FFFD}");
        i += 1;
    }
    return out.items;
}

/// Go truncateOutput.
pub fn truncateOutput(a: std.mem.Allocator, s: []const u8) ![]const u8 {
    if (s.len <= max_tool_output_bytes) return s;
    var cut: usize = max_tool_output_bytes;
    while (cut > 0 and (s[cut] & 0xC0) == 0x80) cut -= 1; // keep UTF-8 whole
    return std.fmt.allocPrint(a, "{s}\n\n[output truncated after {d} bytes]", .{ s[0..cut], max_tool_output_bytes });
}

/// Go looksBinaryPath.
pub fn looksBinaryPath(p: []const u8) bool {
    const ext = std.fs.path.extension(p);
    const list = [_][]const u8{ ".exe", ".dll", ".so", ".dylib", ".bin", ".obj", ".o", ".a", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".ico", ".pdf", ".zip", ".tar", ".gz", ".7z", ".rar", ".db", ".sqlite", ".sqlite3", ".wasm" };
    for (list) |e| if (std.ascii.eqlIgnoreCase(ext, e)) return true;
    return false;
}

pub const skipped_tool_dirs = [_][]const u8{
    ".git", ".hg", ".svn", "node_modules", "dist", "build", ".next", ".turbo", ".cache",
    ".devspace", ".devspace-state", ".webcoder", ".webcoder-state", "tools",
};

pub fn isSkippedToolDir(name: []const u8) bool {
    for (skipped_tool_dirs) |d| if (std.mem.eql(u8, d, name)) return true;
    return false;
}

/// Go's formatting of a time.Duration given in whole seconds ("30s", "5m0s").
pub fn goDuration(a: std.mem.Allocator, secs: u64) ![]const u8 {
    if (secs < 60) return std.fmt.allocPrint(a, "{d}s", .{secs});
    if (secs < 3600) return std.fmt.allocPrint(a, "{d}m{d}s", .{ secs / 60, secs % 60 });
    return std.fmt.allocPrint(a, "{d}h{d}m{d}s", .{ secs / 3600, (secs % 3600) / 60, secs % 60 });
}

/// Short text for an OS error, in the style of Go's error strings.
pub fn osError(e: anyerror) []const u8 {
    return switch (e) {
        error.AccessDenied, error.PermissionDenied => "Access is denied.",
        error.FileNotFound => "The system cannot find the file specified.",
        error.SharingViolation, error.FileBusy => "The process cannot access the file because it is being used by another process.",
        error.NoSpaceLeft => "There is not enough space on the disk.",
        error.NameTooLong => "The filename or extension is too long.",
        error.BadPathName, error.InvalidUtf8, error.InvalidWtf8 => "The filename, directory name, or volume label syntax is incorrect.",
        error.NotDir => "The directory name is invalid.",
        error.IsDir => "is a directory",
        error.PathAlreadyExists => "Cannot create a file when that file already exists.",
        error.DirNotEmpty => "The directory is not empty.",
        error.RenameAcrossMountPoints, error.NotSameFileSystem => "The system cannot move the file to a different disk drive.",
        else => @errorName(e),
    };
}

test "validUtf8 and goDuration" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("a\u{FFFD}b", try validUtf8(a, "a\xffb"));
    try std.testing.expectEqualStrings("zażółć", try validUtf8(a, "zażółć"));
    try std.testing.expectEqualStrings("\u{FFFD}\u{FFFD}\u{FFFD}", try validUtf8(a, "\xed\xa0\x80")); // WTF-8 surrogate
    try std.testing.expectEqualStrings("30s", try goDuration(a, 30));
    try std.testing.expectEqualStrings("5m0s", try goDuration(a, 300));
    try std.testing.expectEqualStrings("1m30s", try goDuration(a, 90));
}
