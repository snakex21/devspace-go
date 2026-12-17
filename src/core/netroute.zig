//! N4: which network changes matter to the tunnel. Windows reports every
//! IP interface change (NotifyIpInterfaceChange): virtual adapters (WSL,
//! Hyper-V, VPN clients) coming and going, DHCP renewals, IPv6 privacy
//! addresses rotating every few hours. Most of them do not touch the route
//! the tunnel uses, and its connection keeps working. This compares the
//! route to the internet before and after: only a change there (another
//! interface or gateway, a new IPv4 source address, a route lost or gained)
//! is passed on to the tunnel supervisor.

const std = @import("std");
const builtin = @import("builtin");

/// The best route towards the internet for one address family.
pub const Route = struct {
    ok: bool = false,
    if_index: u32 = 0,
    next_hop: [16]u8 = @splat(0),
    source: [16]u8 = @splat(0),
};

pub const Snapshot = struct {
    v4: Route = .{},
    v6: Route = .{},
};

/// True when the tunnel's connection may be affected. IPv6 source
/// addresses are ignored: a rotated temporary (privacy) address leaves the
/// old one usable until its connections end.
pub fn relevant(old: Snapshot, new: Snapshot) bool {
    return routeMoved(old.v4, new.v4, true) or routeMoved(old.v6, new.v6, false);
}

fn routeMoved(a: Route, b: Route, with_source: bool) bool {
    if (a.ok != b.ok) return true;
    if (!a.ok) return false;
    if (a.if_index != b.if_index or !std.mem.eql(u8, &a.next_hop, &b.next_hop)) return true;
    return with_source and !std.mem.eql(u8, &a.source, &b.source);
}

/// The current routes (Windows: GetBestRoute2 to public addresses; no
/// packet is sent). Elsewhere: empty (no change notifications there).
pub fn current() Snapshot {
    return if (builtin.os.tag == .windows) .{
        .v4 = best(.{ .v4 = .{ .port = 0, .addr = @bitCast([4]u8{ 1, 1, 1, 1 }) } }),
        .v6 = best(.{ .v6 = .{ .port = 0, .flowinfo = 0, .addr = .{ 0x26, 0x06, 0x47, 0, 0x47, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x11, 0x11 }, .scope_id = 0 } }),
    } else .{};
}

const ws2 = std.os.windows.ws2_32;

/// SOCKADDR_INET.
const SockaddrInet = extern union {
    v4: ws2.sockaddr.in,
    v6: ws2.sockaddr.in6,
    family: u16,
};

/// MIB_IPFORWARD_ROW2.
const ForwardRow = extern struct {
    luid: u64,
    if_index: u32,
    prefix: extern struct { addr: SockaddrInet, len: u8 },
    next_hop: SockaddrInet,
    site_prefix_len: u8,
    valid_lifetime: u32,
    preferred_lifetime: u32,
    metric: u32,
    protocol: u32,
    loopback: u8,
    autoconfigure: u8,
    publish: u8,
    immortal: u8,
    age: u32,
    origin: u32,
};

comptime {
    if (builtin.os.tag == .windows) {
        std.debug.assert(@sizeOf(SockaddrInet) == 28);
        std.debug.assert(@sizeOf(ForwardRow) == 104);
    }
}

extern "iphlpapi" fn GetBestRoute2(luid: ?*const u64, index: u32, src: ?*const SockaddrInet, dst: *const SockaddrInet, options: u32, route: *ForwardRow, best_src: *SockaddrInet) callconv(.winapi) u32;

const Dest = union(enum) {
    v4: struct { port: u16, addr: u32 },
    v6: struct { port: u16, flowinfo: u32, addr: [16]u8, scope_id: u32 },
};

fn best(d: Dest) Route {
    var dst: SockaddrInet = undefined;
    @memset(std.mem.asBytes(&dst), 0);
    switch (d) {
        .v4 => |v| dst.v4 = .{ .port = v.port, .addr = v.addr },
        .v6 => |v| dst.v6 = .{ .port = v.port, .flowinfo = v.flowinfo, .addr = v.addr, .scope_id = v.scope_id },
    }
    var row: ForwardRow = undefined;
    var src: SockaddrInet = undefined;
    @memset(std.mem.asBytes(&row), 0);
    @memset(std.mem.asBytes(&src), 0);
    if (GetBestRoute2(null, 0, null, &dst, 0, &row, &src) != 0) return .{};
    var r: Route = .{ .ok = true, .if_index = row.if_index };
    switch (d) {
        .v4 => {
            @memcpy(r.next_hop[0..4], std.mem.asBytes(&row.next_hop.v4.addr));
            @memcpy(r.source[0..4], std.mem.asBytes(&src.v4.addr));
        },
        .v6 => {
            r.next_hop = row.next_hop.v6.addr;
            r.source = src.v6.addr;
        },
    }
    return r;
}

/// Remembers the last snapshot; `changed` is called from the notification
/// callback (any thread).
pub const Watcher = struct {
    mutex: std.Thread.Mutex = .{},
    last: Snapshot = .{},
    read: *const fn () Snapshot = current,

    pub fn init(w: *Watcher) void {
        w.last = w.read();
    }

    /// True when the route to the internet differs from the last call.
    pub fn changed(w: *Watcher) bool {
        const now = w.read();
        w.mutex.lock();
        defer w.mutex.unlock();
        const moved = relevant(w.last, now);
        w.last = now;
        return moved;
    }
};

fn route4(if_index: u32, hop: [4]u8, src: [4]u8) Route {
    var r: Route = .{ .ok = true, .if_index = if_index };
    @memcpy(r.next_hop[0..4], &hop);
    @memcpy(r.source[0..4], &src);
    return r;
}

fn route6(if_index: u32, hop_last: u8, src_last: u8) Route {
    var r: Route = .{ .ok = true, .if_index = if_index };
    r.next_hop = .{ 0xfe, 0x80, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, hop_last };
    r.source = .{ 0x20, 0x01, 0x0d, 0xb8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, src_last };
    return r;
}

test "network changes: only a moved route to the internet counts" {
    const home: Snapshot = .{ .v4 = route4(7, .{ 192, 168, 1, 1 }, .{ 192, 168, 1, 20 }), .v6 = route6(7, 1, 0x10) };
    // A virtual adapter came or went, a DHCP renewal kept the address: same routes.
    try std.testing.expect(!relevant(home, home));
    // IPv6 privacy address rotated (every few hours on Windows).
    var rotated = home;
    rotated.v6 = route6(7, 1, 0x99);
    try std.testing.expect(!relevant(home, rotated));
    // A new IPv4 address (DHCP gave another one): connections break.
    var new_ip = home;
    new_ip.v4 = route4(7, .{ 192, 168, 1, 1 }, .{ 192, 168, 1, 21 });
    try std.testing.expect(relevant(home, new_ip));
    // Wi-Fi to cable: another interface.
    var cable = home;
    cable.v4.if_index = 12;
    try std.testing.expect(relevant(home, cable));
    // Another gateway (a VPN takes the default route).
    var vpn = home;
    vpn.v4 = route4(7, .{ 10, 8, 0, 1 }, .{ 192, 168, 1, 20 });
    try std.testing.expect(relevant(home, vpn));
    // Lost the network, then it came back.
    const offline: Snapshot = .{};
    try std.testing.expect(relevant(home, offline));
    try std.testing.expect(relevant(offline, home));
    try std.testing.expect(!relevant(offline, offline));
    // IPv6 gained or lost.
    var v4_only = home;
    v4_only.v6 = .{};
    try std.testing.expect(relevant(home, v4_only));
}

var fake_snapshots: [3]Snapshot = undefined;
var fake_at: usize = 0;
fn fakeRead() Snapshot {
    defer fake_at = @min(fake_at + 1, fake_snapshots.len - 1);
    return fake_snapshots[fake_at];
}

test "watcher: passes on the first real change only" {
    const a: Snapshot = .{ .v4 = route4(7, .{ 192, 168, 1, 1 }, .{ 192, 168, 1, 20 }), .v6 = route6(7, 1, 0x10) };
    var b = a;
    b.v6 = route6(7, 1, 0x55); // privacy rotation
    var c = a;
    c.v4.if_index = 9; // another interface
    fake_snapshots = .{ a, b, c };
    fake_at = 0;
    var w: Watcher = .{ .read = fakeRead };
    w.init();
    try std.testing.expect(!w.changed()); // a -> b: ignored
    try std.testing.expect(w.changed()); // b -> c: passed on
    try std.testing.expect(!w.changed()); // c -> c
}

test "current routes can be read" {
    // No assertion on the machine's network; it must not crash or hang.
    _ = current();
}
