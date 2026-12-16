//! Fake cloudflared / ssh (pinggy) for the tunnel tests. Never opens a
//! tunnel: it only prints what the real programs print.
//!
//! cloudflared: `tunnel --no-autoupdate --url <origin>` (quick) or
//! `tunnel --no-autoupdate run` (named, token in TUNNEL_TOKEN).
//! ssh: `... -R 0:<origin> a.pinggy.io`.
//!
//! FAKE_TUNNEL_MODE (cloudflared): ok (default), refused (quick tunnel API
//! error), offline, silent (no URL), die (exits after FAKE_TUNNEL_DIE_MS),
//! noconn (URL but never connected), badtoken (named), drop (after
//! FAKE_TUNNEL_DIE_MS the edge connection drops, then comes back 1.5 s later).
//! FAKE_SSH_MODE (pinggy): ok (default), refused, silent, die.

const std = @import("std");
const hit = @import("hit.zig");

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    const gpa = gpa_state.allocator();
    const args = try std.process.argsAlloc(gpa);
    if (args.len == 2 and std.mem.eql(u8, args[1], "--version")) {
        std.fs.File.stdout().writeAll("cloudflared version 2099.1.0-test (built 2099-01-01)\n") catch {};
        return;
    }
    var env = try std.process.getEnvMap(gpa);
    const mode = env.get("FAKE_TUNNEL_MODE") orelse "ok";
    const die_ms = std.fmt.parseInt(u64, env.get("FAKE_TUNNEL_DIE_MS") orelse "4000", 10) catch 4000;

    var pinggy = false;
    var named = false;
    var origin: []const u8 = "";
    for (args, 0..) |a, i| {
        if (std.mem.eql(u8, a, "--url") and i + 1 < args.len) origin = args[i + 1];
        if (std.mem.startsWith(u8, a, "0:")) origin = a[2..];
        if (std.mem.eql(u8, a, "a.pinggy.io")) pinggy = true;
        if (std.mem.eql(u8, a, "run")) named = true;
    }
    var out = std.fs.File.stderr().writer(&.{});
    const w = &out.interface;

    if (pinggy) {
        const ssh_mode = env.get("FAKE_SSH_MODE") orelse "ok";
        if (std.mem.eql(u8, ssh_mode, "refused")) {
            try w.writeAll("kex_exchange_identification: read: Connection reset by peer\r\n");
            std.process.exit(255);
        }
        if (std.mem.eql(u8, ssh_mode, "silent")) return sleepForever();
        try w.writeAll("You are not authenticated.\r\nhttp://rnfake-1-2-3-4.a.free.pinggy.invalid\r\nhttps://rnfake-1-2-3-4.a.free.pinggy.link\r\n");
        hit.run(gpa, origin);
        return finish(ssh_mode, die_ms);
    }

    try w.writeAll("2026-12-15T10:00:00Z INF Thank you for trying Cloudflare Tunnel. See https://www.cloudflare.com/website-terms/\n");
    if (std.mem.eql(u8, mode, "offline")) {
        try w.writeAll("2026-12-15T10:00:01Z ERR Error unmarshaling QuickTunnel response: dial tcp: lookup api.trycloudflare.com: no such host\n");
        std.process.exit(1);
    }
    if (std.mem.eql(u8, mode, "refused")) {
        try w.writeAll("2026-12-15T10:00:01Z ERR failed to unmarshal quick Tunnel: invalid character 'e' looking for beginning of value\n");
        std.process.exit(1);
    }
    if (std.mem.eql(u8, mode, "silent")) return sleepForever();
    if (named) {
        const token = env.get("TUNNEL_TOKEN") orelse "";
        try w.print("2026-12-15T10:00:01Z INF Starting tunnel tunnelID=fake token={s}\n", .{token});
        if (std.mem.eql(u8, mode, "badtoken")) {
            try w.writeAll("2026-12-15T10:00:02Z ERR Provided Tunnel token is not valid.\n");
            std.process.exit(1);
        }
    } else {
        try w.writeAll("2026-12-15T10:00:01Z INF Requesting new quick Tunnel on trycloudflare.com...\n");
        try w.writeAll("2026-12-15T10:00:02Z INF |  https://fake-quick-tunnel-test.trycloudflare.com                    |\n");
    }
    if (std.mem.eql(u8, mode, "noconn")) return sleepForever();
    try w.writeAll("2026-12-15T10:00:03Z INF Registered tunnel connection connIndex=0 connection=fake event=0 ip=198.51.100.1 location=waw01 protocol=quic\n");
    hit.run(gpa, origin);
    return finish(mode, die_ms);
}

fn finish(mode: []const u8, die_ms: u64) void {
    if (std.mem.eql(u8, mode, "drop")) {
        std.Thread.sleep(die_ms * std.time.ns_per_ms);
        std.fs.File.stderr().writeAll("2026-12-15T10:01:00Z ERR Connection terminated error=\"timeout: no recent network activity\" connIndex=0\n2026-12-15T10:01:00Z INF Unregistered tunnel connection connIndex=0 event=0 ip=198.51.100.1\n") catch {};
        std.Thread.sleep(1500 * std.time.ns_per_ms);
        std.fs.File.stderr().writeAll("2026-12-15T10:01:02Z INF Registered tunnel connection connIndex=0 connection=fake event=0 ip=198.51.100.1 location=waw01 protocol=quic\n") catch {};
    }
    if (std.mem.eql(u8, mode, "die")) {
        std.Thread.sleep(die_ms * std.time.ns_per_ms);
        std.process.exit(1);
    }
    sleepForever();
}

fn sleepForever() void {
    while (true) std.Thread.sleep(std.time.ns_per_s);
}
