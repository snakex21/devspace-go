//! DevSpace core library: shared by the CLI (`devspace serve`) and the GUI.
pub const config = @import("config.zig");
pub const service = @import("service.zig");
pub const http_server = @import("http_server.zig");
pub const mcp = @import("mcp.zig");
pub const log = @import("log.zig");
pub const access = @import("access.zig");
pub const workspaces = @import("workspaces.zig");
pub const proc = @import("proc_windows.zig");
pub const toml = @import("toml.zig");
pub const regex = @import("regex.zig");
pub const i18n = @import("i18n.zig");
pub const tunnel_ngrok = @import("tunnel_ngrok.zig");
pub const tunnel = @import("tunnel.zig");
pub const activity = @import("activity.zig");
pub const tunnel_probe = @import("tunnel_probe.zig");
pub const watchdog = @import("watchdog.zig");
pub const crash = @import("crash.zig");
pub const instance = @import("instance.zig");
pub const updater = @import("updater.zig");

test {
    _ = config;
    _ = service;
    _ = http_server;
    _ = mcp;
    _ = log;
    _ = access;
    _ = workspaces;
    _ = proc;
    _ = toml;
    _ = regex;
    _ = i18n;
    _ = tunnel_ngrok;
    _ = tunnel;
    _ = activity;
    _ = tunnel_probe;
    _ = watchdog;
    _ = crash;
    _ = instance;
    _ = updater;
    _ = @import("paths.zig");
    _ = @import("validate.zig");
    _ = @import("tool_common.zig");
    _ = @import("tools_fs.zig");
    _ = @import("tools_search.zig");
    _ = @import("tools_shell.zig");
}
