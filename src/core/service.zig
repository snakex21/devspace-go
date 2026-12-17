//! The running DevSpace: config -> access policy, workspaces, shell, MCP app,
//! HTTP server (and, from M2, the tunnel supervisor). Used by both front-ends;
//! the GUI never shells out to the CLI.

const std = @import("std");
const config = @import("config.zig");
const access = @import("access.zig");
const workspaces = @import("workspaces.zig");
const shell_tools = @import("tools_shell.zig");
const watchdog = @import("watchdog.zig");
const mcp = @import("mcp.zig");
const http_server = @import("http_server.zig");
const log = @import("log.zig");
const i18n = @import("i18n.zig");
const tunnel = @import("tunnel.zig");
const netutil = @import("netutil.zig");
const netroute = @import("netroute.zig");
const instance = @import("instance.zig");

/// Which front-end runs this process (in /healthz and instance.json).
pub var process_kind: instance.Kind = .console;
/// Called (from a server thread) when another DevSpace asks this one to stop
/// through /control/shutdown ("Przejmij"). Set by the front-end.
pub var on_shutdown: ?*const fn () void = null;

// ------------------------------------------------- recent lines (/control/status)

const recent_cap = 300;
const RecentLine = struct { seq: u64 = 0, level: log.Level = .status, len: u16 = 0, text: [400]u8 = undefined };
var recent: [recent_cap]RecentLine = @splat(.{});
var recent_next: u64 = 1;
var recent_mutex: std.Thread.Mutex = .{};
var recent_ctx: u8 = 0;

fn recentSink(_: *anyopaque, level: log.Level, line: []const u8) void {
    switch (level) {
        .status, .err, .activity => {},
        .detail, .raw => return,
    }
    recent_mutex.lock();
    defer recent_mutex.unlock();
    const e = &recent[recent_next % recent_cap];
    e.seq = recent_next;
    e.level = level;
    const n = @min(line.len, e.text.len);
    @memcpy(e.text[0..n], line[0..n]);
    e.len = @intCast(n);
    recent_next += 1;
}
const windows = std.os.windows;
const os = @import("os.zig");

pub const StartProblem = struct {
    message: []const u8 = "",
    buf: [512]u8 = undefined,
    /// The port belongs to another DevSpace (PID and kind from /healthz; the
    /// token when it uses the same state folder, so it can be taken over).
    other: ?instance.Info = null,
    other_token_buf: [64]u8 = undefined,
    /// The port belongs to another program.
    owner_pid: u32 = 0,
    owner_name: []const u8 = "",
    owner_buf: [260]u8 = undefined,

    fn set(p: *StartProblem, comptime fmt: []const u8, args: anytype) error{StartFailed} {
        p.message = std.fmt.bufPrint(&p.buf, fmt, args) catch "DevSpace could not start";
        return error.StartFailed;
    }
};

pub const Service = struct {
    gpa: std.mem.Allocator,
    cfg: config.Config,
    policy: *access.Policy,
    reg: *workspaces.Registry,
    shell: *shell_tools.Shell,
    app: *mcp.App,
    server: *http_server.Server,
    instance_lock: os.Lock,
    tunnel: ?*tunnel.Supervisor = null,
    /// Why there is no tunnel (when `tunnel` is null), for the front-end.
    tunnel_note: []const u8 = "",
    /// /control token (instance.json).
    token_buf: [32]u8 = undefined,
    token: []const u8 = "",
    /// Tunnel state for /control/status (set by the tunnel handler).
    status_mutex: std.Thread.Mutex = .{},
    public_url_buf: [512]u8 = undefined,
    public_url_len: usize = 0,
    tunnel_text_buf: [512]u8 = undefined,
    tunnel_text_len: usize = 0,
    tunnel_tone: []const u8 = "muted",
    front_handler: TunnelHandler = .{},
    /// NotifyIpInterfaceChange registration (N4).
    net_notify: if (os.is_windows) ?windows.HANDLE else ?void = null,
    /// N4: the route to the internet when last seen; changes elsewhere
    /// (virtual adapters, IPv6 privacy addresses) are not passed on.
    net_route: netroute.Watcher = .{},

    pub const TunnelHandler = struct {
        ctx: ?*anyopaque = null,
        func: ?*const fn (ctx: ?*anyopaque, ev: tunnel.Event) void = null,
    };

    /// Starts the tunnel chain configured in devspace.toml (Go order: the
    /// permanent Cloudflare address, ngrok, a quick Cloudflare tunnel,
    /// pinggy), unless provider = "off".
    pub fn startTunnel(s: *Service, handler: TunnelHandler) !void {
        s.front_handler = handler;
        var order_buf: [config.default_order.len]tunnel.Kind = undefined;
        var order: ?[]const tunnel.Kind = null;
        if (s.cfg.tunnel_order) |o| {
            for (o, 0..) |n, i| order_buf[i] = switch (n) {
                .cloudflare => .named,
                .ngrok => .ngrok,
                .@"cloudflare-quick" => .quick,
                .pinggy => .pinggy,
            };
            order = order_buf[0..o.len];
        }
        const mode: tunnel.Mode = if (order != null) .auto else switch (s.cfg.tunnel) {
            .off => {
                s.tunnel_note = i18n.get("tunnel.off");
                return;
            },
            .auto => .auto,
            .ngrok => .ngrok,
            .cloudflare => .cloudflare,
            .quick => .quick,
            .pinggy => .pinggy,
        };
        const a = s.cfg.arena.allocator();
        var exe_buf: [std.fs.max_path_bytes]u8 = undefined;
        const exe_dir = std.fs.selfExeDirPath(&exe_buf) catch s.cfg.base_dir;
        s.tunnel = try tunnel.Supervisor.start(s.gpa, .{
            .mode = mode,
            .order = order,
            .ngrok_exe = s.cfg.ngrok_path,
            .ngrok_domain = s.cfg.ngrok_domain,
            .base_dir = s.cfg.base_dir,
            .exe_dir = exe_dir,
            // The tunnel listener: everything that comes through it is remote.
            .origin = try std.fmt.allocPrint(a, "127.0.0.1:{d}", .{s.server.tunnelPort()}),
            .public_path = try s.publicPath(a),
            .on_event = onTunnelEvent,
            .ctx = s,
        });
        // N4: IP address changes (Wi-Fi switch, cable, VPN, wake-up).
        // POSIX: no change notification; the tunnel's own health checks
        // notice a dead connection (a little later).
        if (os.is_windows) {
            s.net_route.init();
            var h: ?windows.HANDLE = null;
            if (NotifyIpInterfaceChange(0, onIpChange, s, 0, &h) == 0) s.net_notify = h;
        }
    }

    /// Takes ownership of `cfg` (also on failure).
    pub fn start(gpa: std.mem.Allocator, cfg0: config.Config, prob: *StartProblem) !*Service {
        var cfg = cfg0;
        errdefer cfg.deinit();
        // The secret path never appears in a log line or log sink.
        if (cfg.secret_path.len > 0) log.addSecret(cfg.secret_path);
        watchdog.start(); // stall reports (R0.1)
        os.makePrivateDir(cfg.state_dir) catch |e|
            return prob.set("cannot create the state folder {s}: {s}", .{ cfg.state_dir, @errorName(e) });
        os.setStateDir(cfg.state_dir);

        // C4: one DevSpace per port.
        var lock: os.Lock = .{};
        if (!instanceLock(&lock, cfg.state_dir, cfg.port)) return portProblem(cfg.host, cfg.port, cfg.state_dir, prob, true);
        errdefer lock.release();

        const policy = try access.Policy.init(gpa, try cfg.accessSettings());
        errdefer policy.deinit(gpa);
        const reg = try workspaces.Registry.init(gpa, cfg.roots, policy, cfg.state_dir, cfg.agent_dir);
        errdefer reg.deinit();
        const shell = try shell_tools.Shell.init(gpa, cfg.shell, cfg.state_dir);
        errdefer shell.deinit();
        const app = try mcp.App.init(gpa, reg, policy, shell);
        errdefer app.deinit();
        const s = try gpa.create(Service);
        errdefer gpa.destroy(s);
        s.* = undefined;
        s.token_buf = undefined;
        const token = instance.newToken(&s.token_buf);
        const server = http_server.Server.listen(gpa, app, .{
            .host = cfg.host,
            .port = cfg.port,
            .secret = cfg.secret_path,
            .kind = @tagName(process_kind),
            .token = token,
            .control = .{ .ctx = s, .func = control },
            .tunnel_strict = cfg.tunnelCanStart(),
        }) catch |e| switch (e) {
            error.TunnelPortInUse => return tunnelPortProblem(cfg.port, prob),
            error.TunnelPortUnavailable => return prob.set("{s}", .{i18n.get("service.tunnel_port_max")}),
            error.AddressInUse => return portProblem(cfg.host, cfg.port, cfg.state_dir, prob, false),
            error.AddressUnavailable => return prob.set("{s}", .{i18n.t(cfg.arena.allocator(), "service.bad_host", &.{cfg.host})}),
            error.ListenFailed => return prob.set("cannot listen on {s}:{d}", .{ cfg.host, cfg.port }),
            error.OutOfMemory => return error.OutOfMemory,
        };
        errdefer server.stopAndDestroy();
        try server.start();

        const tb = s.token_buf;
        s.* = .{ .gpa = gpa, .cfg = cfg, .policy = policy, .reg = reg, .shell = shell, .app = app, .server = server, .instance_lock = lock };
        s.token_buf = tb;
        s.token = &s.token_buf;
        {
            var ia = std.heap.ArenaAllocator.init(gpa);
            defer ia.deinit();
            instance.write(ia.allocator(), cfg.state_dir, .{ .pid = os.pid(), .kind = process_kind, .port = server.port(), .token = s.token }) catch |e|
                log.detail("instance.json not written: {s}", .{@errorName(e)});
        }
        log.addSink(.{ .ctx = &recent_ctx, .func = recentSink });
        log.detail("server listening on {s}:{d}", .{ cfg.host, server.port() });
        return s;
    }

    /// N4: the computer woke up or the network changed; the tunnel is
    /// checked at once (and restarted if it no longer answers).
    pub fn networkChanged(s: *Service) void {
        if (s.tunnel) |t| t.networkChanged();
    }

    /// Stops everything; background jobs stop too unless marked to survive.
    pub fn stop(s: *Service) void {
        if (os.is_windows) {
            if (s.net_notify) |h| _ = CancelMibChangeNotify2(h);
        } // waits for a callback in progress (bounded: it only sets a flag)
        if (s.tunnel) |t| t.stop();
        s.server.stopAndDestroy();
        log.removeSink(&recent_ctx);
        {
            var ia = std.heap.ArenaAllocator.init(s.gpa);
            defer ia.deinit();
            instance.remove(ia.allocator(), s.cfg.state_dir, os.pid());
        }
        s.shell.deinit();
        s.app.deinit();
        s.reg.deinit();
        s.policy.deinit(s.gpa);
        s.instance_lock.release();
        s.cfg.deinit();
        s.gpa.destroy(s);
    }

    pub fn localUrl(s: *const Service, a: std.mem.Allocator) ![]const u8 {
        const host = if (std.mem.eql(u8, s.cfg.host, "0.0.0.0") or std.mem.eql(u8, s.cfg.host, "::")) "127.0.0.1" else s.cfg.host;
        return std.fmt.allocPrint(a, "http://{s}:{d}/mcp", .{ host, s.server.port() });
    }

    /// The path a public (tunnel) client must use.
    pub fn publicPath(s: *const Service, a: std.mem.Allocator) ![]const u8 {
        if (s.cfg.secret_path.len == 0) return "/mcp";
        return std.fmt.allocPrint(a, "/mcp/{s}", .{s.cfg.secret_path});
    }

    pub fn accessSummary(s: *const Service) []const u8 {
        return switch (s.cfg.access_mode) {
            .full => i18n.get(if (s.cfg.access_remote) "access.full" else "access.full_local"),
            .roots => i18n.get("access.roots"),
            .off => i18n.get("access.off"),
        };
    }
};

extern "iphlpapi" fn NotifyIpInterfaceChange(family: u16, cb: *const fn (?*anyopaque, ?*anyopaque, u32) callconv(.winapi) void, ctx: ?*anyopaque, initial: u8, handle: *?windows.HANDLE) callconv(.winapi) u32;
extern "iphlpapi" fn CancelMibChangeNotify2(windows.HANDLE) callconv(.winapi) u32;

fn onIpChange(ctx: ?*anyopaque, _: ?*anyopaque, _: u32) callconv(.winapi) void {
    const s: *Service = @ptrCast(@alignCast(ctx orelse return));
    // Only when the route to the internet moved: Windows reports every
    // adapter change, most of them every few minutes and harmless.
    if (s.net_route.changed()) s.networkChanged();
}

/// False when another DevSpace already holds the lock for this port.
/// Windows: a named mutex; POSIX: a lock file in the temp folder (if it
/// cannot be created, the port bind still refuses a second server).
/// Windows: a per-session named mutex. POSIX: an flock on a file in the
/// private (0700) state folder, so no other user can hold or replace it; a
/// second DevSpace with another state folder still finds the port taken.
fn instanceLock(l: *os.Lock, state_dir: []const u8, port: u16) bool {
    var nb: [64]u8 = undefined;
    const name = std.fmt.bufPrint(&nb, "Local\\DevSpace-{d}", .{port}) catch return true;
    var fb: [64]u8 = undefined;
    const file = std.fmt.bufPrint(&fb, "devspace-{d}.lock", .{port}) catch return true;
    if (os.tryLock(l, name, state_dir, file) != .taken) return true;
    l.release();
    return false;
}

/// C3: says whether the port belongs to another DevSpace or another program.
fn tunnelPortProblem(port: u16, prob: *StartProblem) error{StartFailed} {
    var mem: [16 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&mem);
    const a = fba.allocator();
    var pb: [8]u8 = undefined;
    const ps = std.fmt.bufPrint(&pb, "{d}", .{port + 1}) catch "?";
    var ob: [300]u8 = undefined;
    const owner = if (instance.portOwner(a, port + 1)) |ow|
        std.fmt.bufPrint(&ob, "{s} (PID {d})", .{ ow.name, ow.pid }) catch "?"
    else
        "?";
    return prob.set("{s}", .{i18n.t(a, "service.tunnel_port_busy", &.{ ps, owner, ps })});
}

fn portProblem(host: []const u8, port: u16, state_dir: []const u8, prob: *StartProblem, by_mutex: bool) error{StartFailed} {
    var buf: [8]u8 = undefined;
    const ps = std.fmt.bufPrint(&buf, "{d}", .{port}) catch "";
    var mem: [64 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&mem);
    const a = fba.allocator();
    var other = instance.probe(a, host, port);
    if (other == null and by_mutex) other = .{ .port = port };
    if (other) |*o| {
        // Same settings (same state folder): the token allows taking over.
        if (instance.read(a, state_dir)) |mine| if (mine.port == port and (o.pid == 0 or mine.pid == o.pid)) {
            o.pid = mine.pid;
            o.kind = mine.kind;
            const n = @min(mine.token.len, prob.other_token_buf.len);
            @memcpy(prob.other_token_buf[0..n], mine.token[0..n]);
            o.token = prob.other_token_buf[0..n];
        };
        prob.other = o.*;
        var pb: [12]u8 = undefined;
        const pid_s = std.fmt.bufPrint(&pb, "{d}", .{o.pid}) catch "?";
        const kind_s = i18n.get(if (o.kind == .window) "window.kind_window" else "window.kind_console");
        return prob.set("{s}", .{i18n.t(a, "service.other_instance", &.{ kind_s, pid_s, ps })});
    }
    if (instance.portOwner(a, port)) |ow| {
        prob.owner_pid = ow.pid;
        const n = @min(ow.name.len, prob.owner_buf.len);
        @memcpy(prob.owner_buf[0..n], ow.name[0..n]);
        prob.owner_name = prob.owner_buf[0..n];
        var pb: [12]u8 = undefined;
        return prob.set("{s}", .{i18n.t(a, "service.port_owner", &.{ ps, prob.owner_name, std.fmt.bufPrint(&pb, "{d}", .{ow.pid}) catch "?" })});
    }
    return prob.set("{s}", .{i18n.t(a, "service.port_busy", &.{ps})});
}

/// True if http://host:port/healthz answers like DevSpace (Go or Zig).
pub fn isDevSpace(host: []const u8, port: u16) bool {
    const h = if (std.mem.eql(u8, host, "0.0.0.0") or std.mem.eql(u8, host, "::")) "127.0.0.1" else host;
    const addr = std.net.Address.parseIp(h, port) catch return false;
    var mem: [32 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&mem);
    const body = netutil.get(fba.allocator(), addr, "/healthz", 2048) orelse return false;
    return std.mem.indexOf(u8, body, "\"name\":\"devspace") != null;
}

// ------------------------------------------------------------ control

fn onTunnelEvent(ctx: ?*anyopaque, ev: tunnel.Event) void {
    const s: *Service = @ptrCast(@alignCast(ctx.?));
    {
        var mem: [4096]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&mem);
        const a = fba.allocator();
        s.status_mutex.lock();
        defer s.status_mutex.unlock();
        switch (ev.kind) {
            .active, .delayed_ready => {
                const path = s.publicPath(a) catch "/mcp";
                const u = std.fmt.bufPrint(&s.public_url_buf, "{s}{s}", .{ ev.url, path }) catch "";
                s.public_url_len = u.len;
            },
            .reconnecting, .exited, .all_failed, .local_only, .stopped, .unhealthy, .network_lost, .order_empty => s.public_url_len = 0,
            else => {},
        }
        const line = if (ev.kind == .active) i18n.t(a, "window.tunnel_active", &.{if (ev.label.len > 0) ev.label else @tagName(ev.provider)}) else tunnel.describe(a, ev);
        if (line.len > 0) {
            const n = @min(line.len, s.tunnel_text_buf.len);
            @memcpy(s.tunnel_text_buf[0..n], line[0..n]);
            s.tunnel_text_len = n;
            s.tunnel_tone = switch (ev.kind) {
                .attempt_failed, .check_failed, .reconnecting, .exited, .named_invalid, .dns_delayed, .skipped, .unhealthy, .network_lost => "warn",
                .all_failed, .local_only, .order_empty => "bad",
                .reconnected, .delayed_ready, .connected, .active => "good",
                else => "text",
            };
        }
    }
    if (s.front_handler.func) |f| f(s.front_handler.ctx, ev);
}

/// /control/status and /control/shutdown (http_server checks origin and token).
fn control(ctx: *anyopaque, a: std.mem.Allocator, method: std.http.Method, name: []const u8, query: []const u8) ?[]const u8 {
    const s: *Service = @ptrCast(@alignCast(ctx));
    if (std.mem.eql(u8, name, "shutdown")) {
        if (method != .POST) return null;
        log.status("{s}", .{i18n.get("service.shutdown_requested")});
        if (on_shutdown) |f| f();
        return "{\"ok\":true}";
    }
    if (!std.mem.eql(u8, name, "status")) return null;
    var after: u64 = 0;
    if (std.mem.indexOf(u8, query, "after=")) |i| after = std.fmt.parseInt(u64, std.mem.sliceTo(query[i + 6 ..], '&'), 10) catch 0;
    var aw: std.Io.Writer.Allocating = .init(a);
    var js: std.json.Stringify = .{ .writer = &aw.writer };
    js.beginObject() catch return null;
    s.status_mutex.lock();
    js.objectField("public_url") catch {};
    js.write(s.public_url_buf[0..s.public_url_len]) catch {};
    js.objectField("tunnel") catch {};
    js.write(if (s.tunnel_text_len > 0) s.tunnel_text_buf[0..s.tunnel_text_len] else if (s.tunnel == null) i18n.get("tunnel.off") else "") catch {};
    js.objectField("tunnel_tone") catch {};
    js.write(s.tunnel_tone) catch {};
    s.status_mutex.unlock();
    js.objectField("tunnel_off") catch {};
    js.write(s.tunnel == null) catch {};
    js.objectField("local_url") catch {};
    js.write(s.localUrl(a) catch "") catch {};
    js.objectField("lines") catch {};
    js.beginArray() catch {};
    recent_mutex.lock();
    const first = @max(after + 1, if (recent_next > recent_cap) recent_next - recent_cap else 1);
    var seq = first;
    while (seq < recent_next) : (seq += 1) {
        const e = &recent[seq % recent_cap];
        if (e.seq != seq) continue;
        js.beginObject() catch {};
        js.objectField("seq") catch {};
        js.write(seq) catch {};
        js.objectField("level") catch {};
        js.write(@tagName(e.level)) catch {};
        js.objectField("text") catch {};
        js.write(e.text[0..e.len]) catch {};
        js.endObject() catch {};
    }
    const next = recent_next;
    recent_mutex.unlock();
    js.endArray() catch {};
    js.objectField("next") catch {};
    js.write(next) catch {};
    js.endObject() catch return null;
    return aw.written();
}
