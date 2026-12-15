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

    /// Takes ownership of `cfg` (also on failure).
    pub fn start(gpa: std.mem.Allocator, cfg0: config.Config, prob: *StartProblem) !*Service {
        var cfg = cfg0;
        errdefer cfg.deinit();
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
            error.AddressUnavailable => return prob.set("host {s} is not an address of this computer; check host in devspace.toml", .{cfg.host}),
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
            .full => if (s.cfg.access_remote) "whole computer, read-write" else "whole computer for local clients; workspace only through the tunnel",
            .roots => "workspace plus the folders listed in devspace.toml",
            .off => "the open workspace only",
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
    if (by_mutex or isDevSpace(host, port))
        return prob.set("DevSpace is already running on port {d} (http://127.0.0.1:{d}/mcp). Use that one, or close it first; to run two, give this one another port in devspace.toml.", .{ port, port });
    return prob.set("port {d} is used by another program. Close that program, or set another port in devspace.toml ([server] port).", .{port});
}

/// True if http://host:port/healthz answers like DevSpace (Go or Zig).
pub fn isDevSpace(host: []const u8, port: u16) bool {
    const h = if (std.mem.eql(u8, host, "0.0.0.0") or std.mem.eql(u8, host, "::")) "127.0.0.1" else host;
    const addr = std.net.Address.parseIp(h, port) catch return false;
    const stream = std.net.tcpConnectToAddress(addr) catch return false;
    defer stream.close();
    const t: u32 = 2000;
    const ws2 = windows.ws2_32;
    _ = ws2.setsockopt(stream.handle, ws2.SOL.SOCKET, ws2.SO.RCVTIMEO, std.mem.asBytes(&t), 4);
    stream.writeAll("GET /healthz HTTP/1.0\r\nHost: 127.0.0.1\r\n\r\n") catch return false;
    var buf: [1024]u8 = undefined;
    var n: usize = 0;
    while (n < buf.len) {
        const k = stream.read(buf[n..]) catch break;
        if (k == 0) break;
        n += k;
    }
    return std.mem.indexOf(u8, buf[0..n], "\"name\":\"devspace") != null;
}
