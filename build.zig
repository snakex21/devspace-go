const std = @import("std");

pub fn build(b: *std.Build) void {
    // The host's OS and architecture, named explicitly, and the baseline
    // CPU: a release must not depend on the build machine (its CPU features
    // and its detected OS version would be built in: the exe could fail on
    // an older CPU or Windows, and two build machines would give different
    // bytes). `-Dtarget=native` still builds for this exact machine.
    const host = @import("builtin");
    const target = b.standardTargetOptions(.{ .default_target = .{
        .cpu_arch = host.cpu.arch,
        .os_tag = host.os.tag,
        .cpu_model = .baseline,
    } });
    const optimize = b.standardOptimizeOption(.{});

    const core = coreModule(b, target, optimize);
    const exe = consoleExe(b, core, target, optimize);
    b.installArtifact(exe);

    // Every Linux and macOS package in one go (zig-out/cross/<os>-<arch>/devspace):
    // zig build cross -Doptimize=ReleaseSafe
    const cross = b.step("cross", "Build the console program for every released Linux and macOS CPU");
    for (cross_targets) |ct| {
        const t = b.resolveTargetQuery(std.Target.Query.parse(.{ .arch_os_abi = ct[1] }) catch @panic("bad target"));
        const c = coreModule(b, t, optimize);
        const e = consoleExe(b, c, t, optimize);
        // Release packages carry no debug info: it holds the build folder's
        // absolute paths (not reproducible from another folder) and is most
        // of the size.
        if (optimize != .Debug) e.root_module.strip = true;
        cross.dependOn(&b.addInstallArtifact(e, .{ .dest_dir = .{ .override = .{ .custom = b.fmt("cross/{s}", .{ct[0]}) } } }).step);
    }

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

/// Package name (devspace-<name>.tar.gz) and Zig target of every released
/// Linux and macOS build. Linux uses musl: one static binary for every
/// distribution. (Windows is the normal build: both exes, then
/// tools/repro_pe.py.)
const cross_targets = [_][2][]const u8{
    .{ "linux-x64", "x86_64-linux-musl" },
    .{ "linux-arm64", "aarch64-linux-musl" },
    .{ "macos-x64", "x86_64-macos" },
    .{ "macos-arm64", "aarch64-macos" },
};

/// The core (HTTP, MCP, tools, process runner): one module shared by the
/// console program and the GUI.
fn coreModule(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode) *std.Build.Module {
    const core = b.createModule(.{
        .root_source_file = b.path("src/core/core.zig"),
        .target = target,
        .optimize = optimize,
    });
    if (target.result.os.tag == .windows) {
        core.linkSystemLibrary("user32", .{}); // CharLowerBuffW (path case folding)
        core.linkSystemLibrary("ws2_32", .{});
        core.linkSystemLibrary("dnsapi", .{});
        core.linkSystemLibrary("iphlpapi", .{}); // NotifyIpInterfaceChange (N4)
    } else {
        // Linux, macOS: libc for localtime_r, flock and process groups
        // (musl on Linux, so the binary runs on any distribution).
        core.link_libc = true;
    }
    core.addImport("go_locales", goLocales(b));
    core.addImport("zig_locales", zigLocales(b));
    return core;
}

fn consoleExe(b: *std.Build, core: *std.Build.Module, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode) *std.Build.Step.Compile {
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
    return exe;
}

/// The base translations (src/core/locales_base/*.json, from the Go version), embedded
/// with the translations only DevSpace 3 has (zigLocales).
fn goLocales(b: *std.Build) *std.Build.Module {
    return localeModule(b, "src/core/locales_base", "go_locales.zig");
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
