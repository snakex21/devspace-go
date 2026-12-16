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
        core.linkSystemLibrary("dnsapi", .{});
        core.linkSystemLibrary("iphlpapi", .{}); // NotifyIpInterfaceChange (N4)
    }
    core.addImport("go_locales", goLocales(b));
    core.addImport("zig_locales", zigLocales(b));

    const exe = b.addExecutable(.{
        .name = "devspace",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "devspace_core", .module = core }},
        }),
    });
    if (target.result.os.tag == .windows) exe.addWin32ResourceFile(.{ .file = b.path("src/gui/res/devspace.rc") });
    b.installArtifact(exe);

    const run = b.addRunArtifact(exe);
    if (b.args) |args| run.addArgs(args);
    b.step("run", "Run devspace").dependOn(&run.step);

    // Fake tunnel programs for tests (never shipped): zig build fakes
    const fake_ngrok = b.addExecutable(.{
        .name = "fake-ngrok",
        .root_module = b.createModule(.{ .root_source_file = b.path("tests/fakes/fake_ngrok.zig"), .target = target, .optimize = optimize }),
    });
    const fake_cf = b.addExecutable(.{
        .name = "fake-cloudflared",
        .root_module = b.createModule(.{ .root_source_file = b.path("tests/fakes/fake_cloudflared.zig"), .target = target, .optimize = optimize }),
    });
    const fakes = b.step("fakes", "Build fake tunnel programs for tests");
    fakes.dependOn(&b.addInstallArtifact(fake_ngrok, .{}).step);
    fakes.dependOn(&b.addInstallArtifact(fake_cf, .{}).step);

    const core_tests = b.addTest(.{ .root_module = core });
    core_tests.root_module.addImport("go_locales", goLocales(b));
    core_tests.root_module.addImport("zig_locales", zigLocales(b));
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&b.addRunArtifact(core_tests).step);

    // devspace-gui.exe: the window (Win32 + GDI, base copied from FerrumScope).
    if (target.result.os.tag == .windows) {
        const gui = b.addExecutable(.{
            .name = "devspace-gui",
            .root_module = b.createModule(.{
                .root_source_file = b.path("src/gui/main.zig"),
                .target = target,
                .optimize = optimize,
                .imports = &.{.{ .name = "devspace_core", .module = core }},
            }),
            // Common Controls v6 + PerMonitorV2 DPI + asInvoker.
            .win32_manifest = b.path("src/gui/devspace-gui.manifest"),
        });
        gui.subsystem = .Windows;
        gui.addWin32ResourceFile(.{ .file = b.path("src/gui/res/devspace.rc") });
        for ([_][]const u8{ "user32", "gdi32", "comctl32", "advapi32", "uxtheme", "dwmapi", "shell32" }) |lib| gui.linkSystemLibrary(lib);
        b.installArtifact(gui);
        b.step("gui", "Build devspace-gui.exe").dependOn(&b.addInstallArtifact(gui, .{}).step);

        const model_tests = b.addTest(.{ .root_module = b.createModule(.{
            .root_source_file = b.path("src/gui/model.zig"),
            .target = target,
            .optimize = optimize,
        }) });
        test_step.dependOn(&b.addRunArtifact(model_tests).step);
    }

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

/// The Go version's translations (../internal/locales/*.json), embedded
/// without copying them into this folder. At the switch (M4) they move here.
fn goLocales(b: *std.Build) *std.Build.Module {
    return localeModule(b, "../internal/locales", "go_locales.zig");
}

/// The strings only the Zig version has (src/core/locales/*.json), one file
/// per language, embedded the same way.
fn zigLocales(b: *std.Build) *std.Build.Module {
    return localeModule(b, "src/core/locales", "zig_locales.zig");
}

fn localeModule(b: *std.Build, dir_path: []const u8, gen_name: []const u8) *std.Build.Module {
    const wf = b.addWriteFiles();
    var src: std.ArrayList(u8) = .empty;
    src.appendSlice(b.allocator, "pub const files = [_]struct { []const u8, []const u8 }{\n") catch @panic("OOM");
    var dir = b.build_root.handle.openDir(dir_path, .{ .iterate = true }) catch @panic(b.fmt("cannot open {s}", .{dir_path}));
    defer dir.close();
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (it.next() catch null) |e| {
        if (e.kind == .file and std.mem.endsWith(u8, e.name, ".json")) names.append(b.allocator, b.dupe(e.name)) catch @panic("OOM");
    }
    std.mem.sort([]const u8, names.items, {}, struct {
        fn lt(_: void, x: []const u8, y: []const u8) bool {
            return std.mem.lessThan(u8, x, y);
        }
    }.lt);
    for (names.items) |name| {
        _ = wf.addCopyFile(b.path(b.fmt("{s}/{s}", .{ dir_path, name })), name);
        src.print(b.allocator, "    .{{ \"{s}\", @embedFile(\"{s}\") }},\n", .{ name[0 .. name.len - 5], name }) catch @panic("OOM");
    }
    src.appendSlice(b.allocator, "};\n") catch @panic("OOM");
    const gen = wf.add(gen_name, src.items);
    return b.createModule(.{ .root_source_file = gen });
}
