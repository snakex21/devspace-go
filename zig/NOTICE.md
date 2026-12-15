# Notices

## Code from FerrumScope

The files in `src/gui/ferrumscope/` were copied from FerrumScope, the author's
own Windows hardware tool (same author; FerrumScope is planned to be released
under GPL-3.0-or-later). Copied on 2026-12-15 from
`L:\Projekty\03_Aplikacje_Desktop\Narzedzia\FerrumScope` (commit 983ddd6):

| File here | FerrumScope source | Changes |
|---|---|---|
| `win32.zig` | `src/gui/win32.zig` | none |
| `gdi.zig` | `src/gui/gdi.zig` | none |
| `dpi.zig` | `src/gui/dpi.zig` | import path of `sysdll.zig` |
| `sysdll.zig` | `src/sys/win/sysdll.zig` | none |
| `theme.zig` | `src/gui/theme.zig` | none |
| `skin.zig` | `src/gui/skin.zig` | none |
| `icons.zig` | `src/gui/icons.zig` | none |
| `overflow.zig` | `src/gui/overflow.zig` | none |
| `ferrumscope-gui.manifest` | `src/gui/ferrumscope-gui.manifest` | none (to be renamed for DevSpace) |

`src/gui/devspace-gui.manifest` is a renamed copy of `ferrumscope-gui.manifest`
(identity, description and comments changed). The rest of `src/gui/` is DevSpace's own
code that uses the files above.

The license of DevSpace (Zig) is not decided yet. If FerrumScope is released
under the GPL, these files carry that license, and DevSpace must either be
released under a compatible license or replace them.

## Data from DevSpace (Go)

`tests/fixtures/go-tools-list.json` and `src/core/tool_defs.json` are the tool
definitions served by devspace-go 2.4.0, kept so the tool contract stays identical.
