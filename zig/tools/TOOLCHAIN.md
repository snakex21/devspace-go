# Toolchain

DevSpace (Zig) builds with **Zig 0.15.2** (the same version as the Minecraft-in-Zig
project and FerrumScope). `build.zig.zon` declares `minimum_zig_version = "0.15.2"`.

The compiler lives in `tools\zig-x86_64-windows-0.15.2\` (about 370 MB; ignored by git).
Use the wrapper in the repo root:

    zig.cmd build
    zig.cmd build test

If the folder is missing, restore it from one of:

- the official archive `zig-x86_64-windows-0.15.2.zip` from ziglang.org (unpack into `tools\`);
- the backup copy `K:\minecraft-1.12-backup-2026-12-13\minecraft 1.12\build-migration\tools\`
  (contains both `zig-0.15.2.zip` and the unpacked folder).
