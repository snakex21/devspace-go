# DevSpace: development

DevSpace 3 is written in Zig 0.15.2 for Windows. Versions up to 2.4.0 were
written in Go; that code was removed at 3.0.0 and is in the git history (the
last Go commit is the parent of the switch commit).

- `docs/INVENTORY.md`: what the Go version did (the reference for parity).
- `docs/DESIGN.md`: architecture, UI choice, tests, milestones, decisions.
- `docs/RESILIENCE.md`: failure handling and the results per milestone.

## Layout

    src/core/          server, MCP tools, tunnels, config, updater (no UI)
    src/core/locales_base/   base translations (47 languages, from the Go version)
    src/core/locales/        strings added in DevSpace 3 (one file per language)
    src/gui/           the window (Win32), tray, Startup shortcut, icons
    src/main.zig       devspace.exe (console)
    tests/             GUI, resilience, soak and lint tests, fake tunnel programs
    tools/             TOOLCHAIN.md, the pinned Zig (not committed), icon script
    scripts/userscripts/     optional browser userscript

## Build and test (Zig 0.15.2, pinned in tools\, see tools/TOOLCHAIN.md)

    zig.cmd build                 # zig-out\bin\devspace-gui.exe, devspace.exe
    zig.cmd build -Doptimize=ReleaseSafe
    zig.cmd build test            # unit tests
    zig.cmd build fakes           # fake-ngrok.exe and fake-cloudflared.exe
    python tests/lint/waits.py    # no unexplained unbounded waits
    python tests/gui/gui_test.py zig-out\bin\devspace-gui.exe <work dir> <port>
    python tests/gui/update_test.py zig-out\bin\devspace-gui.exe <work dir> <port>
    python tests/gui/langlist_test.py zig-out\bin\devspace-gui.exe <work dir> <port> [--dpi=96]
    python tests/resilience/m1.py zig-out\bin\devspace.exe <work dir>
    python tests/soak.py zig-out\bin\devspace.exe <work dir> --minutes 15 --fake-ngrok zig-out\bin\fake-ngrok.exe

`gui_test.py`, `m1.py` and `soak.py` need the fake tunnel programs next to
the exe they test: run `zig build fakes` (same `--prefix` / optimize mode as
the build under test) before them, or the tool-status (TS) and tunnel rows
fail with "fake-ngrok.exe missing". `gui_test.py` copies `fake-ngrok.exe`
from the exe's folder into its own `tools\` folder; it never runs a real
ngrok, cloudflared or ssh.

The tests start their own copies on their own ports and never start a real
tunnel or reach the network: tunnels are fake programs, the updater test uses
a mock release server on 127.0.0.1 (`DEVSPACE_TEST_UPDATE_URL`), and the
Startup-shortcut tests use `DEVSPACE_TEST_STARTUP_DIR`.

## Releases

A release (tag `vX.Y.Z`) carries `devspace-gui.exe`, `devspace.exe` and
`SHA256SUMS` (`<sha256>  <file name>` per line). The updater in the app reads
the latest release of `snakex21/devspace-go` and refuses files whose sum does
not match. Build with `-Doptimize=ReleaseSafe` and set `server_version` in
`src/core/mcp.zig` to the tag's version first.

Build the release exes from a clean checkout of the tagged commit, so that
anyone can rebuild them and get the same SHA256:

    git archive vX.Y.Z | tar -x -C C:/build/devspace   (an empty folder)
    cd C:\build\devspace
    zig.cmd build -Doptimize=ReleaseSafe
    python tools\repro_pe.py zig-out\bin\devspace.exe zig-out\bin\devspace-gui.exe

`repro_pe.py` sets the linker's build-time stamps to 0 and the id of the
(not shipped) PDB to a hash of the file; without it two builds of the same
commit differ in those 20 bytes only.

See NOTICE.md for code taken from FerrumScope.
