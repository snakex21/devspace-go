//! Updates from the GitHub releases of the DevSpace repository.
//!
//! * `latest` asks the GitHub API for the newest release (tag, notes, the
//!   asset links). Nothing is downloaded or installed without a click.
//! * `download` fetches SHA256SUMS, devspace-gui.exe and devspace.exe into
//!   `<state>\update\<tag>\` and checks every file against SHA256SUMS; a
//!   mismatch deletes the files and changes nothing.
//! * The swap is done by the downloaded devspace-gui.exe itself, started
//!   with `--apply-update` (gui/main.zig): it waits for the running window
//!   to exit, renames the current exes to *.old, copies the new ones in and
//!   starts the new window. `--rollback-update` swaps the *.old ones back.
//!
//! Asset names (every release from 3.1): the bare `devspace-gui.exe` and
//! `devspace.exe` (what the 3.0.0 updater and this Windows one download),
//! `devspace-windows-x64.zip`, and `devspace-<os>-<arch>.tar.gz` for Linux
//! and macOS (`packageName`), all listed in SHA256SUMS. The Linux and macOS
//! console program does not update itself: a new version is a new download.
//!
//! There is no signature scheme (the releases carry none); the trust is
//! HTTPS to github.com plus the SHA256 sums published with the release.
//! Tests point everything at a local mock server with
//! DEVSPACE_TEST_UPDATE_URL (plain http to 127.0.0.1 only).

const std = @import("std");

/// The repository whose releases are used.
pub const repo = "snakex21/devspace-go";
pub const api_base = "https://api.github.com";
pub const assets = [_][]const u8{ "devspace-gui.exe", "devspace.exe" };
pub const sums_name = "SHA256SUMS";

/// The release package for this build: "devspace-linux-x64.tar.gz",
/// "devspace-macos-arm64.tar.gz", "devspace-windows-x64.zip", ...
pub fn packageName() []const u8 {
    return packageNameFor(@import("builtin").os.tag, @import("builtin").cpu.arch) orelse "";
}

pub fn packageNameFor(os: std.Target.Os.Tag, arch: std.Target.Cpu.Arch) ?[]const u8 {
    const x64 = arch == .x86_64;
    if (!x64 and arch != .aarch64) return null;
    return switch (os) {
        .windows => if (x64) "devspace-windows-x64.zip" else null,
        .linux => if (x64) "devspace-linux-x64.tar.gz" else "devspace-linux-arm64.tar.gz",
        .macos => if (x64) "devspace-macos-x64.tar.gz" else "devspace-macos-arm64.tar.gz",
        else => null,
    };
}

test "package names per OS and CPU, all found in one SHA256SUMS" {
    try std.testing.expectEqualStrings("devspace-linux-x64.tar.gz", packageNameFor(.linux, .x86_64).?);
    try std.testing.expectEqualStrings("devspace-linux-arm64.tar.gz", packageNameFor(.linux, .aarch64).?);
    try std.testing.expectEqualStrings("devspace-macos-arm64.tar.gz", packageNameFor(.macos, .aarch64).?);
    try std.testing.expectEqualStrings("devspace-macos-x64.tar.gz", packageNameFor(.macos, .x86_64).?);
    try std.testing.expectEqualStrings("devspace-windows-x64.zip", packageNameFor(.windows, .x86_64).?);
    try std.testing.expect(packageNameFor(.freebsd, .x86_64) == null);
    const sums = "1111111111111111111111111111111111111111111111111111111111111111  SHA256SUMS-not-listed\n" ++
        "2222222222222222222222222222222222222222222222222222222222222222  devspace-gui.exe\n" ++
        "3333333333333333333333333333333333333333333333333333333333333333  devspace-linux-x64.tar.gz\n" ++
        "4444444444444444444444444444444444444444444444444444444444444444  devspace.exe\n";
    try std.testing.expectEqualStrings("3333333333333333333333333333333333333333333333333333333333333333", sumFor(sums, "devspace-linux-x64.tar.gz").?);
    try std.testing.expectEqualStrings("4444444444444444444444444444444444444444444444444444444444444444", sumFor(sums, "devspace.exe").?);
    try std.testing.expectEqualStrings("2222222222222222222222222222222222222222222222222222222222222222", sumFor(sums, "devspace-gui.exe").?);
}

pub const Release = struct {
    tag: []const u8,
    notes: []const u8,
    sums_url: []const u8 = "",
    urls: [assets.len][]const u8 = @splat(""),
};

/// "3.1.0" from "v3.1.0" or "3.1.0-zig".
pub fn versionOf(tag: []const u8) []const u8 {
    var v = std.mem.trimLeft(u8, tag, "vV");
    if (std.mem.indexOfAny(u8, v, "-+ ")) |i| v = v[0..i];
    return v;
}

/// a > b as dotted numbers (missing parts are 0).
pub fn newer(a: []const u8, b: []const u8) bool {
    var ia = std.mem.splitScalar(u8, versionOf(a), '.');
    var ib = std.mem.splitScalar(u8, versionOf(b), '.');
    var i: usize = 0;
    while (i < 4) : (i += 1) {
        const x = std.fmt.parseInt(u32, ia.next() orelse "0", 10) catch 0;
        const y = std.fmt.parseInt(u32, ib.next() orelse "0", 10) catch 0;
        if (x != y) return x > y;
    }
    return false;
}

fn base(a: std.mem.Allocator) []const u8 {
    if (std.process.getEnvVarOwned(a, "DEVSPACE_TEST_UPDATE_URL")) |u| {
        // Tests only: plain http, and only to this computer.
        if (std.mem.startsWith(u8, u, "http://127.0.0.1:")) return u;
    } else |_| {}
    return api_base;
}

pub fn releasesPage(a: std.mem.Allocator) []const u8 {
    return std.fmt.allocPrint(a, "github.com/{s}/releases", .{repo}) catch repo;
}

/// GET with the size limit enforced while reading: a larger body (or a
/// larger Content-Length) stops the download with error.TooLarge.
fn get(a: std.mem.Allocator, url: []const u8, limit: usize) ![]u8 {
    var client: std.http.Client = .{ .allocator = a };
    defer client.deinit();
    const uri = try std.Uri.parse(url);
    var req = try client.request(.GET, uri, .{
        .redirect_behavior = @enumFromInt(5),
        .keep_alive = false,
        .headers = .{ .accept_encoding = .{ .override = "identity" }, .user_agent = .{ .override = "devspace-updater" } },
        .extra_headers = &.{.{ .name = "accept", .value = "application/vnd.github+json, application/octet-stream" }},
    });
    defer req.deinit();
    try req.sendBodiless();
    var redirect_buf: [8 * 1024]u8 = undefined;
    var res = try req.receiveHead(&redirect_buf);
    if (res.head.status != .ok) return error.HttpStatus;
    if (res.head.content_length) |n| if (n > limit) return error.TooLarge;
    var tb: [4096]u8 = undefined;
    const rd = res.reader(&tb);
    return rd.allocRemaining(a, .limited(limit)) catch |e| switch (e) {
        error.StreamTooLong => error.TooLarge,
        error.ReadFailed => res.bodyErr() orelse error.ReadFailed,
        else => |x| x,
    };
}

/// Tags become folder names: letters, digits, '.', '-', '_' only, no "..".
pub fn validTag(tag: []const u8) bool {
    if (tag.len == 0 or tag.len > 64) return false;
    if (std.mem.indexOf(u8, tag, "..") != null or tag[0] == '.') return false;
    for (tag) |c| if (!(std.ascii.isAlphanumeric(c) or c == '.' or c == '-' or c == '_')) return false;
    return true;
}

/// The newest release (not drafts or pre-releases: GitHub's "latest").
pub fn latest(a: std.mem.Allocator) !Release {
    const url = try std.fmt.allocPrint(a, "{s}/repos/{s}/releases/latest", .{ base(a), repo });
    const body = try get(a, url, 4 << 20);
    const J = struct {
        tag_name: []const u8 = "",
        body: ?[]const u8 = null,
        assets: []const struct { name: []const u8 = "", browser_download_url: []const u8 = "" } = &.{},
    };
    const v = try std.json.parseFromSliceLeaky(J, a, body, .{ .ignore_unknown_fields = true });
    if (v.tag_name.len == 0) return error.NoRelease;
    if (!validTag(v.tag_name)) return error.BadTag;
    var r: Release = .{ .tag = v.tag_name, .notes = v.body orelse "" };
    for (v.assets) |as| {
        if (std.mem.eql(u8, as.name, sums_name)) r.sums_url = as.browser_download_url;
        for (assets, 0..) |n, i| if (std.ascii.eqlIgnoreCase(as.name, n)) {
            r.urls[i] = as.browser_download_url;
        };
    }
    return r;
}

pub fn stageDir(a: std.mem.Allocator, state_dir: []const u8, tag: []const u8) ![]const u8 {
    if (!validTag(tag)) return error.BadTag;
    return std.fs.path.join(a, &.{ state_dir, "update", tag });
}

/// The expected hex sum of `name` in a SHA256SUMS text ("<hex>  <name>").
pub fn sumFor(sums: []const u8, name: []const u8) ?[]const u8 {
    var it = std.mem.splitScalar(u8, sums, '\n');
    while (it.next()) |line0| {
        const line = std.mem.trim(u8, line0, " \r\t");
        if (line.len < 66) continue;
        const hex = line[0..64];
        const rest = std.mem.trim(u8, line[64..], " *\t");
        if (std.ascii.eqlIgnoreCase(rest, name)) return hex;
    }
    return null;
}

pub fn sha256Hex(data: []const u8) [64]u8 {
    var d: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(data, &d, .{});
    return std.fmt.bytesToHex(d, .lower);
}

pub const DownloadError = error{ BadHash, MissingAsset } || anyerror;

/// Downloads and checks every asset into the stage folder; on any problem
/// the folder is removed and nothing else changes.
pub fn download(a: std.mem.Allocator, rel: Release, stage: []const u8) DownloadError!void {
    if (rel.sums_url.len == 0) return error.MissingAsset;
    for (rel.urls) |u| if (u.len == 0) return error.MissingAsset;
    std.fs.cwd().deleteTree(stage) catch {};
    try std.fs.cwd().makePath(stage);
    errdefer std.fs.cwd().deleteTree(stage) catch {};
    const sums = try get(a, rel.sums_url, 64 * 1024);
    for (assets, rel.urls) |name, url| {
        const want = sumFor(sums, name) orelse return error.MissingAsset;
        const data = try get(a, url, 256 << 20);
        const got = sha256Hex(data);
        if (!std.ascii.eqlIgnoreCase(&got, want)) return error.BadHash;
        const p = try std.fs.path.join(a, &.{ stage, name });
        try std.fs.cwd().writeFile(.{ .sub_path = p, .data = data });
    }
    const notes = try std.fs.path.join(a, &.{ stage, "notes.md" });
    std.fs.cwd().writeFile(.{ .sub_path = notes, .data = rel.notes }) catch {};
}

// ------------------------------------------------------------ the swap

/// Puts the staged exes in place, both or neither:
///   1. copy every new file next to its target as `X.new` (nothing live changes);
///   2. rename every `X` to `X.old` (an older `.old` is removed first);
///   3. rename every `X.new` to `X`.
/// A failure in any step undoes the steps done so far, so the folder keeps
/// the version it had. Done by the helper after the old window has exited.
pub fn install(stage: []const u8, dir: []const u8) !void {
    return swapIn(stage, dir, .{});
}

pub const Fail = struct { at: ?usize = null, step: u8 = 0 }; // tests: fail at asset `at`, step `step`

fn names(buf: *[4][std.fs.max_path_bytes]u8, stage: []const u8, dir: []const u8, name: []const u8) ![4][]const u8 {
    return .{
        try std.fmt.bufPrint(&buf[0], "{s}\\{s}", .{ dir, name }),
        try std.fmt.bufPrint(&buf[1], "{s}\\{s}.old", .{ dir, name }),
        try std.fmt.bufPrint(&buf[2], "{s}\\{s}.new", .{ dir, name }),
        try std.fmt.bufPrint(&buf[3], "{s}\\{s}", .{ stage, name }),
    };
}

pub fn swapIn(stage: []const u8, dir: []const u8, fail: Fail) !void {
    const cwd = std.fs.cwd();
    var b: [4][std.fs.max_path_bytes]u8 = undefined;
    // 1. Copies next to the targets.
    var copied: usize = 0;
    errdefer for (assets[0..copied]) |name| {
        const n = names(&b, stage, dir, name) catch continue;
        cwd.deleteFile(n[2]) catch {};
    };
    for (assets, 0..) |name, i| {
        const n = try names(&b, stage, dir, name);
        if (fail.at == i and fail.step == 1) return error.TestFailure;
        try cwd.copyFile(n[3], cwd, n[2], .{});
        copied += 1;
    }
    // 2. Current -> .old. Remember which ones moved, to move them back.
    var moved: [assets.len]bool = @splat(false);
    var had_old: [assets.len]bool = @splat(false);
    errdefer for (assets, 0..) |name, i| if (moved[i]) {
        const n = names(&b, stage, dir, name) catch continue;
        cwd.deleteFile(n[0]) catch {}; // a .new already renamed in
        cwd.rename(n[1], n[0]) catch {};
    };
    for (assets, 0..) |name, i| {
        const n = try names(&b, stage, dir, name);
        if (fail.at == i and fail.step == 2) return error.TestFailure;
        if (cwd.access(n[0], .{})) |_| {
            cwd.deleteFile(n[1]) catch {};
            had_old[i] = true;
            try cwd.rename(n[0], n[1]);
            moved[i] = true;
        } else |_| {}
    }
    // 3. .new -> current.
    for (assets, 0..) |name, i| {
        const n = try names(&b, stage, dir, name);
        if (fail.at == i and fail.step == 3) return error.TestFailure;
        try cwd.rename(n[2], n[0]);
    }
}

/// Swaps `X` and `X.old` back (the previous version returns; the newer one
/// becomes `.old`, so the step can be repeated).
pub fn rollback(dir: []const u8) !void {
    const cwd = std.fs.cwd();
    var b: [3][std.fs.max_path_bytes]u8 = undefined;
    const N = struct {
        fn of(buf: *[3][std.fs.max_path_bytes]u8, d: []const u8, name: []const u8) ![3][]const u8 {
            return .{
                try std.fmt.bufPrint(&buf[0], "{s}\\{s}", .{ d, name }),
                try std.fmt.bufPrint(&buf[1], "{s}\\{s}.old", .{ d, name }),
                try std.fmt.bufPrint(&buf[2], "{s}\\{s}.swap", .{ d, name }),
            };
        }
    };
    // Both previous files must be there, or nothing changes.
    for (assets) |name| {
        const n = try N.of(&b, dir, name);
        try cwd.access(n[1], .{});
    }
    // 1. current -> .swap
    var parked: usize = 0;
    errdefer for (assets[0..parked]) |name| {
        const n = N.of(&b, dir, name) catch continue;
        cwd.rename(n[2], n[0]) catch {};
    };
    for (assets) |name| {
        const n = try N.of(&b, dir, name);
        cwd.deleteFile(n[2]) catch {};
        try cwd.rename(n[0], n[2]);
        parked += 1;
    }
    // 2. .old -> current
    var restored: usize = 0;
    errdefer for (assets[0..restored]) |name| {
        const n = N.of(&b, dir, name) catch continue;
        cwd.rename(n[0], n[1]) catch {};
    };
    for (assets) |name| {
        const n = try N.of(&b, dir, name);
        try cwd.rename(n[1], n[0]);
        restored += 1;
    }
    // 3. .swap -> .old (the newer version becomes the one to go back to)
    for (assets) |name| {
        const n = try N.of(&b, dir, name);
        cwd.rename(n[2], n[1]) catch {};
    }
}

pub fn hasPrevious(dir: []const u8) bool {
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const p = std.fmt.bufPrint(&buf, "{s}\\{s}.old", .{ dir, assets[0] }) catch return false;
    std.fs.cwd().access(p, .{}) catch return false;
    return true;
}

// ------------------------------------------------------- daily check

/// True when the last automatic check is a day old (and records now).
pub fn dueToday(state_dir: []const u8) bool {
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const p = std.fmt.bufPrint(&buf, "{s}\\update-check.txt", .{state_dir}) catch return false;
    const now = std.time.timestamp();
    var tb: [32]u8 = undefined;
    if (std.fs.cwd().readFile(p, &tb)) |t| {
        const last = std.fmt.parseInt(i64, std.mem.trim(u8, t, " \r\n"), 10) catch 0;
        if (now - last < 24 * 3600 and now >= last) return false;
    } else |_| {}
    const s = std.fmt.bufPrint(&tb, "{d}\n", .{now}) catch return true;
    std.fs.cwd().writeFile(.{ .sub_path = p, .data = s }) catch {};
    return true;
}

test "versions and sums" {
    try std.testing.expect(newer("v3.0.1", "3.0.0-zig"));
    try std.testing.expect(!newer("v3.0.0", "3.0.0"));
    try std.testing.expect(newer("3.10.0", "3.9.9"));
    try std.testing.expect(!newer("2.4.0", "3.0.0"));
    const sums = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  devspace.exe\r\n" ++
        "fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210 *devspace-gui.exe\n";
    try std.testing.expectEqualStrings("fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210", sumFor(sums, "devspace-gui.exe").?);
    try std.testing.expect(sumFor(sums, "other.exe") == null);
}

test "tags" {
    try std.testing.expect(validTag("v3.0.0"));
    try std.testing.expect(validTag("v3.1.0-rc_1"));
    try std.testing.expect(!validTag("..\\..\\x"));
    try std.testing.expect(!validTag("v3/../x"));
    try std.testing.expect(!validTag("a:b"));
    try std.testing.expect(!validTag(""));
}

test "install is all or nothing" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try tmp.dir.realpathAlloc(a, ".");
    try tmp.dir.makePath("app");
    try tmp.dir.makePath("stage");
    for (assets) |n| {
        try tmp.dir.writeFile(.{ .sub_path = try std.fmt.allocPrint(a, "app/{s}", .{n}), .data = "old" });
        try tmp.dir.writeFile(.{ .sub_path = try std.fmt.allocPrint(a, "stage/{s}", .{n}), .data = "new" });
    }
    const app = try std.fs.path.join(a, &.{ root, "app" });
    const stage = try std.fs.path.join(a, &.{ root, "stage" });
    var b: [8]u8 = undefined;
    for ([_]u8{ 1, 2, 3 }) |step| for (0..assets.len) |at| {
        try std.testing.expectError(error.TestFailure, swapIn(stage, app, .{ .at = at, .step = step }));
        for (assets) |n| {
            try std.testing.expectEqualStrings("old", try tmp.dir.readFile(try std.fmt.allocPrint(a, "app/{s}", .{n}), &b));
            try std.testing.expectError(error.FileNotFound, tmp.dir.access(try std.fmt.allocPrint(a, "app/{s}.new", .{n}), .{}));
            try std.testing.expectError(error.FileNotFound, tmp.dir.access(try std.fmt.allocPrint(a, "app/{s}.old", .{n}), .{}));
        }
    };
}

test "install keeps .old and rollback swaps back" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try tmp.dir.realpathAlloc(a, ".");
    try tmp.dir.makePath("app");
    try tmp.dir.makePath("stage");
    for (assets) |n| {
        try tmp.dir.writeFile(.{ .sub_path = try std.fmt.allocPrint(a, "app/{s}", .{n}), .data = "old" });
        try tmp.dir.writeFile(.{ .sub_path = try std.fmt.allocPrint(a, "stage/{s}", .{n}), .data = "new" });
    }
    const app = try std.fs.path.join(a, &.{ root, "app" });
    try install(try std.fs.path.join(a, &.{ root, "stage" }), app);
    var b: [8]u8 = undefined;
    try std.testing.expectEqualStrings("new", try tmp.dir.readFile("app/devspace.exe", &b));
    try std.testing.expectEqualStrings("old", try tmp.dir.readFile("app/devspace.exe.old", &b));
    try std.testing.expect(hasPrevious(app));
    try rollback(app);
    try std.testing.expectEqualStrings("old", try tmp.dir.readFile("app/devspace-gui.exe", &b));
    try std.testing.expectEqualStrings("new", try tmp.dir.readFile("app/devspace-gui.exe.old", &b));
}
