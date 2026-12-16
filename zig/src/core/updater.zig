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

fn get(a: std.mem.Allocator, url: []const u8, limit: usize) ![]u8 {
    var client: std.http.Client = .{ .allocator = a };
    defer client.deinit();
    var out: std.Io.Writer.Allocating = .init(a);
    const res = try client.fetch(.{
        .location = .{ .url = url },
        .response_writer = &out.writer,
        .extra_headers = &.{
            .{ .name = "user-agent", .value = "devspace-updater" },
            .{ .name = "accept", .value = "application/vnd.github+json" },
        },
        .keep_alive = false,
    });
    if (res.status != .ok) return error.HttpStatus;
    if (out.written().len > limit) return error.TooLarge;
    return out.written();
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

/// Renames `dir\X` to `dir\X.old` and copies `stage\X` in, for every asset.
/// Done by the helper after the old window has exited.
pub fn install(stage: []const u8, dir: []const u8) !void {
    var buf: [3][std.fs.max_path_bytes]u8 = undefined;
    for (assets) |name| {
        const cur = try std.fmt.bufPrint(&buf[0], "{s}\\{s}", .{ dir, name });
        const old = try std.fmt.bufPrint(&buf[1], "{s}\\{s}.old", .{ dir, name });
        const new = try std.fmt.bufPrint(&buf[2], "{s}\\{s}", .{ stage, name });
        std.fs.cwd().deleteFile(old) catch {};
        std.fs.cwd().rename(cur, old) catch |e| if (e != error.FileNotFound) return e;
        std.fs.cwd().copyFile(new, std.fs.cwd(), cur, .{}) catch |e| {
            std.fs.cwd().rename(old, cur) catch {}; // put the old one back
            return e;
        };
    }
}

/// Swaps `X` and `X.old` back (the previous version returns; the newer one
/// becomes `.old`, so the step can be repeated).
pub fn rollback(dir: []const u8) !void {
    var buf: [3][std.fs.max_path_bytes]u8 = undefined;
    for (assets) |name| {
        const cur = try std.fmt.bufPrint(&buf[0], "{s}\\{s}", .{ dir, name });
        const old = try std.fmt.bufPrint(&buf[1], "{s}\\{s}.old", .{ dir, name });
        const tmp = try std.fmt.bufPrint(&buf[2], "{s}\\{s}.swap", .{ dir, name });
        if (std.fs.cwd().access(old, .{})) |_| {} else |_| continue;
        std.fs.cwd().deleteFile(tmp) catch {};
        try std.fs.cwd().rename(cur, tmp);
        try std.fs.cwd().rename(old, cur);
        try std.fs.cwd().rename(tmp, old);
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
