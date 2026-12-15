# DevSpace (Zig)

Rewrite of DevSpace, a local MCP server that exposes your workspaces to ChatGPT
through a tunnel. Status: **phase 0**: design, plan and proof of the riskiest parts.

- `docs/INVENTORY.md`: what the Go version does (the reference).
- `docs/DESIGN.md`: architecture, UI choice, test strategy, milestones, open decisions.

## Build (Zig 0.15.2)

    zig.cmd build        # zig-out/bin/devspace.exe (pinned Zig in tools\, see tools/TOOLCHAIN.md)
    zig.cmd build test   # unit tests, including the job-object process tree tests

## Proof server

Double-click `devspace.exe`: on first run it writes a commented `devspace.toml`
next to itself. Add a folder to `roots`, start it again. Optional overrides:

    devspace serve --port 17677 --root D:\some\folder

It answers MCP `initialize`, `tools/list` and `tools/call` for
`open_default_workspace` and `read` on `http://127.0.0.1:<port>/mcp`.

## Parity test against the Go version

    python tests/parity/parity.py http://127.0.0.1:<go-port> http://127.0.0.1:<zig-port> <outside-file> [<root>]

See NOTICE.md for code taken from FerrumScope.
