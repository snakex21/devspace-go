//! "Start with Windows": a shortcut DevSpace.lnk in the user's own Startup
//! folder (FOLDERID_Startup), never the registry. Tests point the folder
//! elsewhere with DEVSPACE_TEST_STARTUP_DIR, so they never touch the real one.
//! COM calls run on the window thread (a COM apartment, main.zig).

const std = @import("std");
const windows = std.os.windows;

pub const link_name = "DevSpace.lnk";

const GUID = extern struct { a: u32, b: u16, c: u16, d: [8]u8 };
const FOLDERID_Startup: GUID = .{ .a = 0xB97D20BB, .b = 0xF46A, .c = 0x4C97, .d = .{ 0xBA, 0x10, 0x5E, 0x36, 0x08, 0x43, 0x08, 0x54 } };
const CLSID_ShellLink: GUID = .{ .a = 0x00021401, .b = 0, .c = 0, .d = .{ 0xC0, 0, 0, 0, 0, 0, 0, 0x46 } };
const IID_IShellLinkW: GUID = .{ .a = 0x000214F9, .b = 0, .c = 0, .d = .{ 0xC0, 0, 0, 0, 0, 0, 0, 0x46 } };
const IID_IPersistFile: GUID = .{ .a = 0x0000010B, .b = 0, .c = 0, .d = .{ 0xC0, 0, 0, 0, 0, 0, 0, 0x46 } };

const ComObj = extern struct { vtbl: [*]const ?*const anyopaque };
extern "ole32" fn CoCreateInstance(*const GUID, ?*anyopaque, u32, *const GUID, *?*ComObj) callconv(.winapi) i32;
extern "ole32" fn CoTaskMemFree(?*anyopaque) callconv(.winapi) void;
extern "shell32" fn SHGetKnownFolderPath(*const GUID, u32, ?windows.HANDLE, *?[*:0]u16) callconv(.winapi) i32;

fn vfn(comptime T: type, o: *ComObj, i: usize) T {
    return @ptrCast(o.vtbl[i].?);
}
fn release(o: *ComObj) void {
    _ = vfn(*const fn (*ComObj) callconv(.winapi) u32, o, 2)(o);
}
fn queryInterface(o: *ComObj, iid: *const GUID) ?*ComObj {
    var out: ?*ComObj = null;
    if (vfn(*const fn (*ComObj, *const GUID, *?*ComObj) callconv(.winapi) i32, o, 0)(o, iid, &out) < 0) return null;
    return out;
}

/// The Startup folder (or the test override).
pub fn folder(a: std.mem.Allocator) ?[]const u8 {
    if (std.process.getEnvVarOwned(a, "DEVSPACE_TEST_STARTUP_DIR")) |d| return d else |_| {}
    var p: ?[*:0]u16 = null;
    if (SHGetKnownFolderPath(&FOLDERID_Startup, 0, null, &p) < 0 or p == null) return null;
    defer CoTaskMemFree(p);
    return std.unicode.utf16LeToUtf8Alloc(a, std.mem.span(p.?)) catch null;
}

pub fn linkPath(a: std.mem.Allocator) ?[]const u8 {
    const d = folder(a) orelse return null;
    return std.fs.path.join(a, &.{ d, link_name }) catch null;
}

fn toW(a: std.mem.Allocator, s: []const u8) ![:0]u16 {
    return std.unicode.utf8ToUtf16LeAllocZ(a, s);
}

/// Where the shortcut points (null: there is none, or it cannot be read).
pub fn target(a: std.mem.Allocator) ?[]const u8 {
    const lp = linkPath(a) orelse return null;
    std.fs.cwd().access(lp, .{}) catch return null;
    var link: ?*ComObj = null;
    if (CoCreateInstance(&CLSID_ShellLink, null, 1, &IID_IShellLinkW, &link) < 0 or link == null) return null;
    defer release(link.?);
    const pf = queryInterface(link.?, &IID_IPersistFile) orelse return null;
    defer release(pf);
    const lw = toW(a, lp) catch return null;
    if (vfn(*const fn (*ComObj, [*:0]const u16, u32) callconv(.winapi) i32, pf, 5)(pf, lw.ptr, 0) < 0) return null; // Load
    var buf: [1024]u16 = undefined;
    buf[0] = 0;
    const SLGP_RAWPATH = 0x4;
    if (vfn(*const fn (*ComObj, [*]u16, i32, ?*anyopaque, u32) callconv(.winapi) i32, link.?, 3)(link.?, &buf, buf.len, null, SLGP_RAWPATH) < 0) return null; // GetPath
    return std.unicode.utf16LeToUtf8Alloc(a, std.mem.sliceTo(&buf, 0)) catch null;
}

/// Creates or replaces the shortcut: `exe --startup [--config <cfg>]`.
pub fn create(a: std.mem.Allocator, exe: []const u8, cfg_path: ?[]const u8) !void {
    const lp = linkPath(a) orelse return error.NoStartupFolder;
    std.fs.cwd().makePath(std.fs.path.dirname(lp) orelse ".") catch {};
    var link: ?*ComObj = null;
    if (CoCreateInstance(&CLSID_ShellLink, null, 1, &IID_IShellLinkW, &link) < 0 or link == null) return error.ShellLinkUnavailable;
    defer release(link.?);
    const l = link.?;
    const set = *const fn (*ComObj, [*:0]const u16) callconv(.winapi) i32;
    if (vfn(set, l, 20)(l, (try toW(a, exe)).ptr) < 0) return error.SetPathFailed; // SetPath
    const args = if (cfg_path) |c| try std.fmt.allocPrint(a, "--startup --config \"{s}\"", .{c}) else "--startup";
    _ = vfn(set, l, 11)(l, (try toW(a, args)).ptr); // SetArguments
    _ = vfn(set, l, 9)(l, (try toW(a, std.fs.path.dirname(exe) orelse ".")).ptr); // SetWorkingDirectory
    _ = vfn(set, l, 7)(l, (try toW(a, "DevSpace")).ptr); // SetDescription
    const pf = queryInterface(l, &IID_IPersistFile) orelse return error.ShellLinkUnavailable;
    defer release(pf);
    if (vfn(*const fn (*ComObj, [*:0]const u16, windows.BOOL) callconv(.winapi) i32, pf, 6)(pf, (try toW(a, lp)).ptr, 1) < 0) return error.SaveFailed; // Save
}

pub fn remove(a: std.mem.Allocator) !void {
    const lp = linkPath(a) orelse return;
    std.fs.cwd().deleteFile(lp) catch |e| if (e != error.FileNotFound) return e;
}

/// The shortcut exists but points to another file (the exe moved).
pub fn stale(a: std.mem.Allocator, exe: []const u8) ?[]const u8 {
    const t = target(a) orelse return null;
    return if (std.ascii.eqlIgnoreCase(t, exe)) null else t;
}
