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

## Tunnel programs (not in git)

`cloudflared.exe` and `ngrok.exe` are not part of the repository. To run with a real
tunnel from a source build, download `cloudflared-windows-amd64.exe` from
https://github.com/cloudflare/cloudflared/releases (rename it to `cloudflared.exe`) or
ngrok from https://ngrok.com/download, and put it in a `tools` folder next to the
program or next to `devspace.toml`. Tests never need them (they use the fakes).
