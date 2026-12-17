//! Fake ngrok for tests: `fake-ngrok http <addr> --log stdout --log-format
//! logfmt [--url https://<domain>]`. Never touches the network beyond a
//! loopback API. FAKE_NGROK_MODE selects the behaviour:
//!   ok      (default) start the local API, report a tunnel, run until killed
//!   limit   print ERR_NGROK_108 (another agent online) and exit 1
//!   auth    print ERR_NGROK_4018 (no authtoken) and exit 1
//!   domain  print ERR_NGROK_320 (domain not yours) and exit 1
//!   die     like ok, then exit 1 after FAKE_NGROK_DIE_MS (default 2000)
//!   flap    like ok; after FAKE_NGROK_DIE_MS its session to the edge drops
//!           and it reconnects by itself 1.5 s later (same address), as
//!           real ngrok does after a network change
//!   silent  print nothing and never start the API (connect timeout)
//! A line with a fake authtoken is printed to check that logs mask it.

const std = @import("std");
const hit = @import("hit.zig");

pub fn main() !void {
    const gpa = std.heap.smp_allocator;
    const args = try std.process.argsAlloc(gpa);
    if (args.len == 2 and std.mem.eql(u8, args[1], "--version")) {
        std.fs.File.stdout().writeAll("ngrok version 3.99.0-test\n") catch {};
        return;
    }
    var origin: []const u8 = "127.0.0.1:0";
    var domain: []const u8 = "fake-0001.ngrok-free.app";
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "http") and i + 1 < args.len) {
            origin = args[i + 1];
            i += 1;
        } else if (std.mem.eql(u8, args[i], "--url") and i + 1 < args.len) {
            domain = std.mem.trimLeft(u8, args[i + 1], "htps:/");
            i += 1;
        }
    }
    const mode = std.process.getEnvVarOwned(gpa, "FAKE_NGROK_MODE") catch try gpa.dupe(u8, "ok");
    var out_buf: [4096]u8 = undefined;
    var w = std.fs.File.stdout().writer(&out_buf);
    const out = &w.interface;
    try out.print("t=2026-01-01T00:00:00+0000 lvl=info msg=\"open config file\" path=C:\\\\fake\\\\ngrok.yml err=nil\n", .{});
    try out.print("t=2026-01-01T00:00:00+0000 lvl=info msg=\"using config\" authtoken=2fakeSECRETtoken0123456789abc\n", .{});
    try out.flush();

    if (std.mem.eql(u8, mode, "silent")) {
        std.Thread.sleep(120 * std.time.ns_per_s);
        return;
    }
    const errors = .{
        .{ "limit", "t=2026 lvl=eror msg=\"failed to reconnect session\" err=\"authentication failed: Your account is limited to 1 simultaneous ngrok agent sessions.\\nERR_NGROK_108\"" },
        .{ "auth", "t=2026 lvl=eror msg=\"failed to auth\" err=\"authentication failed: The authtoken you specified is invalid. ERR_NGROK_4018\"" },
        .{ "domain", "t=2026 lvl=eror msg=\"failed to start tunnel\" err=\"failed to bind the domain. ERR_NGROK_320\"" },
    };
    inline for (errors) |e| if (std.mem.eql(u8, mode, e[0])) {
        try out.print("{s}\n", .{e[1]});
        try out.flush();
        std.process.exit(1);
    };

    const addr = try std.net.Address.parseIp("127.0.0.1", 0);
    var server = try addr.listen(.{});
    try out.print("t=2026-01-01T00:00:01+0000 lvl=info msg=\"starting web service\" obj=web addr=127.0.0.1:{d} allow_hosts=[]\n", .{server.listen_address.getPort()});
    try out.print("t=2026-01-01T00:00:01+0000 lvl=info msg=\"started tunnel\" obj=tunnels name=command_line addr=http://{s} url=https://{s}\n", .{ origin, domain });
    try out.flush();

    // Traffic "from the internet" to where ngrok forwards (FAKE_TUNNEL_HIT_FILE).
    _ = std.Thread.spawn(.{}, hit.run, .{ gpa, origin }) catch {};

    if (std.mem.eql(u8, mode, "die")) {
        const ms_s = std.process.getEnvVarOwned(gpa, "FAKE_NGROK_DIE_MS") catch try gpa.dupe(u8, "2000");
        const ms = std.fmt.parseInt(u64, ms_s, 10) catch 2000;
        _ = try std.Thread.spawn(.{}, struct {
            fn run(d: u64) void {
                std.Thread.sleep(d * std.time.ns_per_ms);
                std.debug.print("t=2026 lvl=eror msg=\"session closed\" err=\"fake death\"\n", .{});
                std.process.exit(1);
            }
        }.run, .{ms});
    }

    if (std.mem.eql(u8, mode, "flap")) {
        const ms_s = std.process.getEnvVarOwned(gpa, "FAKE_NGROK_DIE_MS") catch try gpa.dupe(u8, "2000");
        const ms = std.fmt.parseInt(u64, ms_s, 10) catch 2000;
        _ = try std.Thread.spawn(.{}, struct {
            fn run(d: u64) void {
                std.Thread.sleep(d * std.time.ns_per_ms);
                std.debug.print("t=2026 lvl=eror msg=\"heartbeat timeout, terminating session\" obj=tunnels.session\n", .{});
                std.debug.print("t=2026 lvl=eror msg=\"session closed, starting reconnect loop\" obj=tunnels.session err=\"EOF\"\n", .{});
                std.Thread.sleep(1500 * std.time.ns_per_ms);
                std.debug.print("t=2026 lvl=info msg=\"client session established\" obj=tunnels.session\n", .{});
                std.debug.print("t=2026 lvl=info msg=\"tunnel session started\" obj=tunnels.session\n", .{});
            }
        }.run, .{ms});
    }

    while (true) {
        const conn = server.accept() catch continue;
        defer conn.stream.close();
        var req: [2048]u8 = undefined;
        // recv/send: std.net.Stream.read uses ReadFile, which fails on sockets here.
        _ = hit.recv(conn.stream.handle, &req);
        const body = try std.fmt.allocPrint(gpa,
            \\{{"tunnels":[{{"name":"command_line","public_url":"https://{s}","proto":"https","config":{{"addr":"http://{s}","inspect":true}}}}],"uri":"/api/tunnels"}}
        , .{ domain, origin });
        defer gpa.free(body);
        const head = try std.fmt.allocPrint(gpa, "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n", .{body.len});
        defer gpa.free(head);
        hit.send(conn.stream.handle, head);
        hit.send(conn.stream.handle, body);
    }
}
