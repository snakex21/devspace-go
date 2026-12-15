//! DevSpace core library: shared by the CLI (`devspace serve`) and the GUI.
pub const http_server = @import("http_server.zig");
pub const mcp = @import("mcp.zig");
pub const tools = @import("tools.zig");
pub const pathguard = @import("pathguard.zig");
pub const proc = @import("proc_windows.zig");

test {
    _ = http_server;
    _ = mcp;
    _ = tools;
    _ = pathguard;
    _ = proc;
}
