# DevSpace (Zig)

Rewrite of DevSpace, a local MCP server that exposes your workspaces to ChatGPT
through a tunnel. It lives in `zig/` next to the Go version until the switch
(M4). Status: **M1** (local server, all tools, console mode, simple ngrok).

- `docs/INVENTORY.md`: what the Go version does (the reference).
- `docs/DESIGN.md`: architecture, UI choice, tests, milestones, decisions.
- `docs/RESILIENCE.md`: failure handling and the results per milestone.

## Use

Double-click `devspace.exe`. On first run it writes a commented
`devspace.toml` next to itself (values from the Go version's
`.devspace\config.json` are taken over once) and starts:

- the MCP server on `http://127.0.0.1:7676/mcp`;
- ngrok, if `ngrok.exe` is in a `tools` folder next to DevSpace (or a parent
  folder) or on PATH. Put your free static domain in `[tunnel.ngrok] domain`.
  The console shows the address to paste into ChatGPT, including the secret
  path (`/mcp/<secret>`).

Everything is set in `devspace.toml`; flags only override one run:

    devspace [serve] [--config FILE] [--host H] [--port N] [--verbose]

## Build and test (Zig 0.15.2, pinned in tools\, see tools/TOOLCHAIN.md)

    zig.cmd build                 # zig-out/bin/devspace.exe
    zig.cmd build test            # unit tests
    zig.cmd build fakes           # fake-ngrok.exe for the tunnel tests
    python tests/lint/waits.py    # R0.1: no unexplained unbounded waits
    python tests/resilience/m1.py zig-out\bin\devspace.exe <work dir>
    python tests/soak.py zig-out\bin\devspace.exe <work dir> --minutes 15 --fake-ngrok zig-out\bin\fake-ngrok.exe
    python tests/parity/parity.py http://127.0.0.1:<go-port> http://127.0.0.1:<zig-port> <outside-file> <root>

The tests start their own copies on ports 17690+ and never start a real
tunnel. See NOTICE.md for code taken from FerrumScope.
