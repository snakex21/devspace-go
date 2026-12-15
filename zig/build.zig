const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // The core (HTTP, MCP, tools, process runner) is one module shared by the
    // CLI and, later, the GUI front-end.
    const core = b.addModule("devspace_core", .{
        .root_source_file = b.path("src/core/core.zig"),
        .target = target,
        .optimize = optimize,
    });
    if (target.result.os.tag == .windows) {
        core.linkSystemLibrary("user32", .{}); // CharLowerBuffW (path case folding)
        core.linkSystemLibrary("ws2_32", .{});
    }

    const exe = b.addExecutable(.{
        .name = "devspace",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "devspace_core", .module = core }},
        }),
    });
    b.installArtifact(exe);

    const run = b.addRunArtifact(exe);
    if (b.args) |args| run.addArgs(args);
    b.step("run", "Run devspace").dependOn(&run.step);

    const core_tests = b.addTest(.{ .root_module = core });
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&b.addRunArtifact(core_tests).step);

    // GUI base copied from FerrumScope: compile check (Windows only).
    if (target.result.os.tag == .windows) {
        const gui_tests = b.addTest(.{ .root_module = b.createModule(.{
            .root_source_file = b.path("src/gui/gui_base.zig"),
            .target = target,
            .optimize = optimize,
        }) });
        gui_tests.linkSystemLibrary("user32");
        gui_tests.linkSystemLibrary("gdi32");
        gui_tests.linkSystemLibrary("comctl32");
        gui_tests.linkSystemLibrary("advapi32");
        gui_tests.linkSystemLibrary("uxtheme");
        test_step.dependOn(&b.addRunArtifact(gui_tests).step);
    }
}
