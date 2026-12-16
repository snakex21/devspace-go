//! GUI base taken from FerrumScope (see NOTICE.md): Win32 declarations, GDI
//! helpers, per-monitor DPI, theme tokens (light/dark/system), owner-drawn
//! skin for standard controls, icons and text overflow handling.
//! Phase 0 only checks that these files compile with this toolchain.
pub const win32 = @import("ferrumscope/win32.zig");
pub const gdi = @import("ferrumscope/gdi.zig");
pub const dpi = @import("ferrumscope/dpi.zig");
pub const theme = @import("ferrumscope/theme.zig");
pub const overflow = @import("ferrumscope/overflow.zig");
pub const icons = @import("ferrumscope/icons.zig");
pub const skin = @import("ferrumscope/skin.zig");

test {
    const std = @import("std");
    std.testing.refAllDecls(win32);
    std.testing.refAllDecls(gdi);
    std.testing.refAllDecls(dpi);
    std.testing.refAllDecls(theme);
    std.testing.refAllDecls(overflow);
    std.testing.refAllDecls(icons);
    std.testing.refAllDecls(skin);
}
