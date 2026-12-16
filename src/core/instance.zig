//! Another DevSpace on the same port (RESILIENCE.md C4): who it is and how
//! to talk to it.
//!
//! A running DevSpace writes `<state>\instance.json` with its PID, kind
//! (console or window), port and a random control token. Only programs that
//! can read the state folder (the same user, the same devspace.toml) know the
//! token. With it, `/control/status` (address, tunnel, recent log lines) and
//! `/control/shutdown` (a clean stop, as Ctrl+C) answer; only for local
//! requests that did not come through a tunnel. `/healthz` tells PID and kind
//! to anyone (no secrets), so a DevSpace with another settings file is at
//! least named.

const std = @import("std");
const netproc = @import("netproc.zig");
const netutil = @import("netutil.zig");

pub const Kind = enum { console, window };

pub const file_name = "instance.json";
pub const token_header = "X-DevSpace-Token";

pub const Info = struct {
    pid: u32 = 0,
    kind: Kind = .console,
    port: u16 = 0,
    token: []const u8 = "",
};

pub fn newToken(buf: *[32]u8) []const u8 {
    var raw: [16]u8 = undefined;
    std.crypto.random.bytes(&raw);
    const hex = std.fmt.bytesToHex(raw, .lower);
    buf.* = hex;
    return buf;
}

pub fn write(a: std.mem.Allocator, state_dir: []const u8, info: Info) !void {
    const path = try std.fs.path.join(a, &.{ state_dir, file_name });
    const text = try std.fmt.allocPrint(a, "{{\"pid\":{d},\"kind\":\"{s}\",\"port\":{d},\"token\":\"{s}\"}}\n", .{ info.pid, @tagName(info.kind), info.port, info.token });
    try std.fs.cwd().writeFile(.{ .sub_path = path, .data = text, .flags = @import("os.zig").private_file }); // holds the control token
}

/// Removes the file if it is ours (another instance may have taken over).
pub fn remove(a: std.mem.Allocator, state_dir: []const u8, pid: u32) void {
    const info = read(a, state_dir) orelse return;
    if (info.pid != pid) return;
    const path = std.fs.path.join(a, &.{ state_dir, file_name }) catch return;
    std.fs.cwd().deleteFile(path) catch {};
}

pub fn read(a: std.mem.Allocator, state_dir: []const u8) ?Info {
    const path = std.fs.path.join(a, &.{ state_dir, file_name }) catch return null;
    const text = std.fs.cwd().readFileAlloc(a, path, 4096) catch return null;
    const v = std.json.parseFromSliceLeaky(std.json.Value, a, text, .{}) catch return null;
    if (v != .object) return null;
    var info: Info = .{};
    if (v.object.get("pid")) |p| if (p == .integer) {
        info.pid = std.math.cast(u32, p.integer) orelse 0;
    };
    if (v.object.get("port")) |p| if (p == .integer) {
        info.port = std.math.cast(u16, p.integer) orelse 0;
    };
    if (v.object.get("kind")) |k| if (k == .string) {
        info.kind = std.meta.stringToEnum(Kind, k.string) orelse .console;
    };
    if (v.object.get("token")) |t| if (t == .string) {
        info.token = t.string;
    };
    return info;
}

/// What `/healthz` says about the DevSpace on host:port (null: not DevSpace).
pub fn probe(a: std.mem.Allocator, host: []const u8, port: u16) ?Info {
    const addr = address(host, port) orelse return null;
    const body = netutil.get(a, addr, "/healthz", 4096) orelse return null;
    if (std.mem.indexOf(u8, body, "\"name\":\"devspace") == null) return null;
    var info: Info = .{ .port = port };
    const v = std.json.parseFromSliceLeaky(std.json.Value, a, body, .{}) catch return info;
    if (v == .object) {
        if (v.object.get("pid")) |p| if (p == .integer) {
            info.pid = std.math.cast(u32, p.integer) orelse 0;
        };
        if (v.object.get("kind")) |k| if (k == .string) {
            info.kind = std.meta.stringToEnum(Kind, k.string) orelse .console;
        };
    }
    return info;
}

pub fn address(host: []const u8, port: u16) ?std.net.Address {
    const h = if (std.mem.eql(u8, host, "0.0.0.0") or std.mem.eql(u8, host, "::") or host.len == 0) "127.0.0.1" else host;
    return std.net.Address.parseIp(h, port) catch null;
}

pub const Status = struct {
    public_url: []const u8 = "",
    tunnel: []const u8 = "",
    tunnel_tone: []const u8 = "",
    local_url: []const u8 = "",
    tunnel_off: bool = false,
    lines: []const Line = &.{},
    next: u64 = 0,
};
pub const Line = struct { seq: u64, level: []const u8, text: []const u8 };

/// `/control/status?after=N` of the other instance.
pub fn status(a: std.mem.Allocator, host: []const u8, port: u16, token: []const u8, after: u64) ?Status {
    const addr = address(host, port) orelse return null;
    const path = std.fmt.allocPrint(a, "/control/status?after={d}", .{after}) catch return null;
    const hdr = std.fmt.allocPrint(a, "{s}: {s}", .{ token_header, token }) catch return null;
    const body = netutil.request(a, addr, "GET", path, hdr, 1 << 20) orelse return null;
    return std.json.parseFromSliceLeaky(Status, a, body, .{ .ignore_unknown_fields = true }) catch null;
}

/// Asks the other instance to stop cleanly; true when it accepted.
pub fn shutdown(a: std.mem.Allocator, host: []const u8, port: u16, token: []const u8) bool {
    const addr = address(host, port) orelse return false;
    const hdr = std.fmt.allocPrint(a, "{s}: {s}", .{ token_header, token }) catch return false;
    return netutil.request(a, addr, "POST", "/control/shutdown", hdr, 4096) != null;
}

// ------------------------------------------------------------ port owner

/// The program that listens on a TCP port (for "port used by node.exe").
pub const Owner = struct { pid: u32, name: []const u8 };

pub fn portOwner(a: std.mem.Allocator, port: u16) ?Owner {
    const pid = netproc.tcpOwnerPid(.listener, 0, port) orelse return null;
    return .{ .pid = pid, .name = processName(a, pid) orelse "?" };
}

pub fn processName(a: std.mem.Allocator, pid: u32) ?[]const u8 {
    var buf: [256]u8 = undefined;
    const n = netproc.processName(&buf, pid) orelse return null;
    return a.dupe(u8, n) catch null;
}

test "instance file round trip and port owner of a listening socket" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const dir = try tmp.dir.realpathAlloc(a, ".");
    var tb: [32]u8 = undefined;
    const tok = newToken(&tb);
    try write(a, dir, .{ .pid = 4242, .kind = .window, .port = 1234, .token = tok });
    const got = read(a, dir).?;
    try std.testing.expectEqual(@as(u32, 4242), got.pid);
    try std.testing.expectEqual(Kind.window, got.kind);
    try std.testing.expectEqualStrings(tok, got.token);
    remove(a, dir, 1); // not ours: stays
    try std.testing.expect(read(a, dir) != null);
    remove(a, dir, 4242);
    try std.testing.expect(read(a, dir) == null);

    const addr = try std.net.Address.parseIp("127.0.0.1", 0);
    var srv = try addr.listen(.{});
    defer srv.deinit();
    const owner = portOwner(a, srv.listen_address.getPort()).?;
    try std.testing.expectEqual(@import("os.zig").pid(), owner.pid);
}
