//! The running DevSpace: config -> access policy, workspaces, shell, MCP app,
//! HTTP server (and, from M2, the tunnel supervisor). Used by both front-ends;
//! the GUI never shells out to the CLI.

const std = @import("std");
const config = @import("config.zig");
const access = @import("access.zig");
const workspaces = @import("workspaces.zig");
const shell_tools = @import("tools_shell.zig");
const mcp = @import("mcp.zig");
const http_server = @import("http_server.zig");
const log = @import("log.zig");
const i18n = @import("i18n.zig");
const tunnel = @import("tunnel.zig");
const netutil = @import("netutil.zig");
const windows = std.os.windows;

pub const StartProblem = struct {
    message: []const u8 = "",
    buf: [512]u8 = undefined,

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
    instance_mutex: ?windows.HANDLE,
    tunnel: ?*tunnel.Supervisor = null,
    /// Why there is no tunnel (when `tunnel` is null), for the front-end.
    tunnel_note: []const u8 = "",

    pub const TunnelHandler = struct {
        ctx: ?*anyopaque = null,
        func: ?*const fn (ctx: ?*anyopaque, ev: tunnel.Event) void = null,
    };

    /// Starts the tunnel chain configured in devspace.toml (Go order: the
    /// permanent Cloudflare address, ngrok, a quick Cloudflare tunnel,
    /// pinggy), unless provider = "off".
    pub fn startTunnel(s: *Service, handler: TunnelHandler) !void {
        const mode: tunnel.Mode = switch (s.cfg.tunnel) {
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
            .ngrok_exe = s.cfg.ngrok_path,
            .ngrok_domain = s.cfg.ngrok_domain,
            .base_dir = s.cfg.base_dir,
            .exe_dir = exe_dir,
            .origin = try std.fmt.allocPrint(a, "127.0.0.1:{d}", .{s.server.port()}),
            .public_path = try s.publicPath(a),
            .on_event = handler.func,
            .ctx = handler.ctx,
        });
    }

    /// Takes ownership of `cfg` (also on failure).
    pub fn start(gpa: std.mem.Allocator, cfg0: config.Config, prob: *StartProblem) !*Service {
        var cfg = cfg0;
        errdefer cfg.deinit();
        // The secret path never appears in a log line or log sink.
        if (cfg.secret_path.len > 0) log.addSecret(cfg.secret_path);
        std.fs.cwd().makePath(cfg.state_dir) catch |e|
            return prob.set("cannot create the state folder {s}: {s}", .{ cfg.state_dir, @errorName(e) });

        // C4: one DevSpace per port.
        const mutex = try instanceMutex(gpa, cfg.port);
        if (mutex == null) return portProblem(cfg.host, cfg.port, prob, true);
        errdefer if (mutex) |m| windows.CloseHandle(m);

        const policy = try access.Policy.init(gpa, try cfg.accessSettings());
        errdefer policy.deinit(gpa);
        const reg = try workspaces.Registry.init(gpa, cfg.roots, policy, cfg.state_dir, cfg.agent_dir);
        errdefer reg.deinit();
        const shell = try shell_tools.Shell.init(gpa, cfg.shell, cfg.state_dir);
        errdefer shell.deinit();
        const app = try mcp.App.init(gpa, reg, policy, shell);
        errdefer app.deinit();
        const server = http_server.Server.listen(gpa, app, .{ .host = cfg.host, .port = cfg.port, .secret = cfg.secret_path }) catch |e| switch (e) {
            error.AddressInUse => return portProblem(cfg.host, cfg.port, prob, false),
            error.AddressUnavailable => return prob.set("{s}", .{i18n.t(cfg.arena.allocator(), "service.bad_host", &.{cfg.host})}),
            error.ListenFailed => return prob.set("cannot listen on {s}:{d}", .{ cfg.host, cfg.port }),
            error.OutOfMemory => return error.OutOfMemory,
        };
        errdefer server.stopAndDestroy();
        try server.start();

        const s = try gpa.create(Service);
        s.* = .{ .gpa = gpa, .cfg = cfg, .policy = policy, .reg = reg, .shell = shell, .app = app, .server = server, .instance_mutex = mutex };
        log.detail("server listening on {s}:{d}", .{ cfg.host, server.port() });
        return s;
    }

    /// Stops everything; background jobs stop too unless marked to survive.
    pub fn stop(s: *Service) void {
        if (s.tunnel) |t| t.stop();
        s.server.stopAndDestroy();
        s.shell.deinit();
        s.app.deinit();
        s.reg.deinit();
        s.policy.deinit(s.gpa);
        if (s.instance_mutex) |m| windows.CloseHandle(m);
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

extern "kernel32" fn CreateMutexW(?*anyopaque, windows.BOOL, [*:0]const u16) callconv(.winapi) ?windows.HANDLE;

/// Null when another DevSpace already holds the mutex for this port.
fn instanceMutex(gpa: std.mem.Allocator, port: u16) !?windows.HANDLE {
    const name = try std.fmt.allocPrint(gpa, "Local\\DevSpace-{d}", .{port});
    defer gpa.free(name);
    const w = try std.unicode.utf8ToUtf16LeAllocZ(gpa, name);
    defer gpa.free(w);
    const h = CreateMutexW(null, 0, w.ptr) orelse return null;
    if (windows.GetLastError() == .ALREADY_EXISTS) {
        windows.CloseHandle(h);
        return null;
    }
    return h;
}

/// C3: says whether the port belongs to another DevSpace or another program.
fn portProblem(host: []const u8, port: u16, prob: *StartProblem, by_mutex: bool) error{StartFailed} {
    var buf: [8]u8 = undefined;
    const ps = std.fmt.bufPrint(&buf, "{d}", .{port}) catch "";
    var fba_buf: [1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&fba_buf);
    if (by_mutex or isDevSpace(host, port))
        return prob.set("{s}", .{i18n.t(fba.allocator(), "service.already_running", &.{ ps, ps })});
    return prob.set("{s}", .{i18n.t(fba.allocator(), "service.port_busy", &.{ps})});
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
