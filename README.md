# thinkterm-mouse-cell

**Know exactly which character the mouse is on.**

A patching pipeline for [ThinkTerm](https://github.com/RoversX/ThinkTerm) that
hides the OS mouse pointer over the terminal grid and outlines the cell under
it with a thin, theme-aware glow.

This is **not a fork**. It checks out an official ThinkTerm tag, applies a small
patch series, builds only the GUI, and installs the result over your existing
ThinkTerm. Your mux server and live sessions keep running.

```text
        without                          with
  ┌──────────────────┐            ┌──────────────────┐
  │ $ git status     │            │ $ git status     │
  │  modified: a.rs  │            │  modified: a.rs  │
  │  modified: b.rs  │            │  modified: b.rs  │
  │        ▯         │            │        ┌─┐       │
  └──────────────────┘            └────────└─┘───────┘
```

## What it does

- **Hides the pointer** while it is over a terminal grid.
- **Outlines the exact cell** under it with a 1px line and a soft 2px halo.
- **Keeps text readable** — no fill, no colour inversion, no glyph changes.
- **Follows the theme** — light grey on dark palettes, dark grey on light.
- **Works across the layout** — padding, pane font scale, DPI, smooth scrolling,
  splits, inactive panes, and blank cells.
- **Gets out of the way** — normal cursors return over tabs, splitters, sidebars,
  scrollbars and dialogs.
- **Stays patched** — ThinkTerm's Update button runs this patcher with
  `--latest` instead of the stock installer.

## Requirements

- Windows 10/11
- Rust with the `stable-x86_64-pc-windows-msvc` toolchain
- Visual Studio C++ build tools
- Strawberry Perl (`openssl-src` needs it)
- About 8–10 GB free for the first build

The patcher finds a system Strawberry Perl or a portable one at
`%USERPROFILE%\.local\strawberry-perl\perl\bin`.

## Install

```powershell
git clone https://github.com/catronomix/thinkterm-mouse-cell.git
cd thinkterm-mouse-cell

# latest official ThinkTerm tag
.\patcher\run-patcher.ps1 --latest --jobs 4

# or pin a tag
.\patcher\run-patcher.ps1 --version 0.6.7 --jobs 4
```

The first build takes a while; later builds are incremental. The patcher:

1. resolves and shallow-clones the official tag,
2. applies `patches/*.patch` in order,
3. builds only `wezterm-gui`,
4. backs up the installed GUI,
5. replaces it, and
6. relaunches ThinkTerm.

The mux server is untouched, so shells and agents keep running.

### Useful flags

| Flag | Purpose |
|---|---|
| `--latest` | Resolve the highest official numeric tag |
| `--version X.Y.Z` | Pin an exact ThinkTerm tag |
| `--build-only` | Build, do not install |
| `--dry-run` | Resolve and apply patches only |
| `--no-launch` | Install without relaunching |
| `--clean` | Delete the checkout and build cache |
| `--jobs N` | Parallel `rustc` jobs (default `4`) |

Builds default to four jobs so the desktop stays responsive.

## Update button

After the first install, the patcher lives at:

```
%LOCALAPPDATA%\ThinkTerm\patcher
```

The patched GUI looks for `run-patcher.ps1` there. If present, the Update page
and update capsule launch:

```text
powershell.exe -NoProfile -ExecutionPolicy Bypass -File <patcher> --latest
```

The stock download/installer path is bypassed, so an official update can never
silently replace the patched GUI. If the patcher is missing, the stock updater
still works.

## Configuration

The feature is on by default. To turn it off, add this to your ThinkTerm Lua
config:

```lua
config.mouse_cell_highlight = false
```

## Antivirus

Avast's AutoSandbox treats Rust's generated `build-script-*.exe` files as
suspicious and can also hold the unsigned patched GUI. Add these narrow
exceptions before building:

```
%LOCALAPPDATA%\ThinkTerm\patcher\*
<install dir>\thinkterm-gui.exe
```

`.\scripts\allow-av.ps1` prints the exact paths. Do not disable shields
globally or exclude all of `%TEMP%`.

## Recovery

Every install backs up the previous GUI:

```
%LOCALAPPDATA%\ThinkTerm\patcher\backups\<timestamp>\thinkterm-gui.exe
```

Close ThinkTerm and copy that file back to the install directory, or run the
official installer again.

## How it works

- `patches/0001-mouse-cell-highlight.patch` adds a `mouse_cell_highlight`
  config flag, hides the pointer in the terminal mouse path, and paints the cell
  outline using ThinkTerm's existing pane geometry.
- `patches/0002-update-button-to-patcher.patch` redirects the Update button to
  this patcher.
- `patcher/` resolves, patches, builds and installs without touching the mux
  server.
- `scripts/package.ps1` produces the release zip and its SHA256.

The patch series is pinned in `pin.txt` and applied with `git apply`. If
upstream context drifts, the patcher fails before building and names the patch.

## Development

```powershell
# checks: PowerShell parse + patch headers + pin
.\scripts\check.ps1

# package
.\scripts\package.ps1
```

The project is GPL-3.0 because it modifies GPL-3.0 ThinkTerm. The inherited
WezTerm code remains MIT.

## Limitations

- Windows patcher only; the Rust patch itself is cross-platform.
- Desktop client only, not the browser client.
- The rebuilt GUI is unsigned. A local exception is fine for this machine;
  distribution would need code signing.
- Upstream hunk drift can break a patch. The patcher stops cleanly and names it.
