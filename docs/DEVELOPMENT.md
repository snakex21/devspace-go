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
                                  # (real cloudflared/ngrok are not in git: tools/TOOLCHAIN.md)
    python tests/lint/waits.py    # no unexplained unbounded waits
    python tests/gui/gui_test.py zig-out\bin\devspace-gui.exe <work dir> <port>
    python tests/gui/update_test.py zig-out\bin\devspace-gui.exe <work dir> <port>
    python tests/gui/langlist_test.py zig-out\bin\devspace-gui.exe <work dir> <port> [--dpi=96]
    python tests/resilience/m1.py zig-out\bin\devspace.exe <work dir>
    python tests/soak.py zig-out\bin\devspace.exe <work dir> --minutes 15 --fake-ngrok zig-out\bin\fake-ngrok.exe
    zig build cross -Doptimize=ReleaseSafe   # zig-out/cross/<os>-<arch>/devspace, Linux and macOS

On Linux and macOS, `zig build` builds the console `devspace` only, and the
same `zig build test`, `zig build fakes`, `waits.py` and `m1.py` run there
(`python3 tests/resilience/m1.py zig-out/bin/devspace <work dir>`; the F2
row, mandatory file locks, is Windows-only and is skipped). The GUI tests are
Windows-only.

CI (`.github/workflows/ci.yml`) runs exactly these on Linux x64 and arm64,
macOS arm64 and x64 and Windows x64 for every push and pull request to main:
build, unit tests, the waits lint, `m1.py` with the fake tunnels, and a
ReleaseSafe build (plus, outside Windows, `zig build cross` and a
`--version` run of the runner's own package). It has read-only repository
access, no secrets, and never starts a real tunnel.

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

A release (tag `vX.Y.Z`) carries `devspace-gui.exe`, `devspace.exe`, the
packages `devspace-windows-x64.zip` and `devspace-<linux|macos>-<x64|arm64>.tar.gz`,
and `SHA256SUMS` (`<sha256>  <file name>` per line, for every file). The bare
exes stay in every release: the 3.0 updater downloads exactly those names. The updater in the app reads
the latest release of `snakex21/devspace` and refuses files whose sum does
not match. Build with `-Doptimize=ReleaseSafe` and set `server_version` in
`src/core/mcp.zig` to the tag's version first.

Build the release exes from a clean checkout of the tagged commit, so that
anyone can rebuild them and get the same SHA256:

    git archive vX.Y.Z | tar -x -C C:/build/devspace   (an empty folder)
    cd C:\build\devspace
    zig.cmd build -Doptimize=ReleaseSafe
    zig.cmd build cross -Doptimize=ReleaseSafe
    python tools\repro_pe.py zig-out\bin\devspace.exe zig-out\bin\devspace-gui.exe
    python tools\package.py zig-out\bin zig-out\cross dist

`repro_pe.py` sets the linker's build-time stamps to 0 and the id of the
(not shipped) PDB to a hash of the file; without it two builds of the same
commit differ in those 20 bytes only. The Linux and macOS binaries are
stripped and have no stamps. `package.py` writes the zip and the tar.gz files
with fixed dates and modes, so they are reproducible too, and `SHA256SUMS`.

The manual workflow `.github/workflows/release.yml` (Actions, "Run workflow")
does all of this twice from `git archive` copies of the chosen commit, fails
if the two builds differ, and uploads `dist` as a workflow artifact. It does
not create or change a GitHub release: that stays a manual step after
comparing the artifact with a local build.

See NOTICE.md for code taken from FerrumScope.
