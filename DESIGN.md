# Design

## Goal

Make the character under the mouse obvious in ThinkTerm without a visible OS
pointer, and keep that experience across official ThinkTerm updates by owning
the patch/build/install path.

One sentence: **hide the pointer over the terminal grid, outline the cell under
it, and make ThinkTerm's Update button run this patcher.**

## Non-goals

- No ThinkTerm fork. The official repository stays the only source of the app.
- No browser-client parity. This is a desktop terminal-pane feature.
- No mux-protocol changes. The mux server and its sessions must not restart for
  this patch.
- No colour inversion of the glyph. A 1px outline preserves readability with far
  less code and no sampling of cell colours.

## Feature behaviour

### Mouse pointer

- While the pointer is over a terminal grid, the OS pointer is hidden.
- The pointer is restored as soon as it leaves the grid: tab bar, split handles,
  sidebars, scrollbars, menus, dialogs, and the window edge keep their normal
  cursors.
- Links keep their underline; the pointer still hides over them because the
  cell outline already says where the pointer is. A future option may keep the
  hand cursor over links.

### Cell outline

- One terminal cell is outlined: the cell under the pointer, including blank
  cells and trailing space.
- The outline is a 1px line plus a 2px low-alpha halo. No fill.
- Dark terminal palette: light grey line. Light terminal palette: dark grey
  line. The halo is the same colour at low alpha.
- The glyph and its background are not recoloured, so text stays readable.
- The outline follows horizontally and vertically, respects pane padding, pane
  font scale, DPI and smooth scrolling, and is clipped exactly like the pane's
  rows.
- It appears on active and inactive pane cells, but only inside the terminal
  grid. It is hidden while a mouse button is held (selection/drag), over plugin
  pages, over UI items, and in `use_box_model_render` mode.
- Repaint happens when the pointer crosses a cell boundary, not on every pixel.

### Update button

- The patched GUI looks for the patcher at
  `%LOCALAPPDATA%\ThinkTerm\patcher\run-patcher.ps1`, or at `THINKTERM_PATCHER`
  when set.
- If present, the Update page and the update capsule launch it as:
  `powershell.exe -NoProfile -ExecutionPolicy Bypass -File <script> --latest`
- The stock download/install path is bypassed, so a release can never replace
  the patched GUI.
- If the patcher is missing, the stock updater still works. This keeps a
  patched binary usable before the patcher is installed.
- Automatic update checks also hand off to the patcher. The patcher is
  idempotent: rerunning `--latest` on the same tag just rebuilds/reinstalls.

## Patch series

Patches are ordinary `git diff` output applied in filename order against a
clean official tag.

### `0001-mouse-cell-highlight.patch`

- `config/src/config.rs`: new `mouse_cell_highlight` boolean, default `true`.
- `wezterm-gui/src/termwindow/mouseevent.rs`:
  - hide the cursor in the terminal path when the option is on;
  - invalidate when the pointer cell changes.
- `wezterm-gui/src/termwindow/render/pane.rs`:
  - draw the outline after rows and the overlay scrollbar, using the existing
    `last_pointer_cell`, pane position, font metrics, scroll offset and clip.

The implementation reuses `last_pointer_cell` (already maintained for
focus-follows-mouse) and the pane painter's existing geometry. There is no new
mouse tracking.

### `0002-update-button-to-patcher.patch`

- `wezterm-gui/src/settings_window.rs`: resolve the patcher, launch it, set the
  update UI to "installing", and return before the stock installer path.

## Patcher

Windows-first, PowerShell 5.1 compatible. No external modules.

### Resolution

- `--latest`: `git ls-remote --tags --refs` against the official repository,
  keep numeric `X.Y.Z` tags, pick the highest.
- `--version X.Y.Z`: exact tag.
- Default: `pin.txt`.
- The chosen tag is recorded in
  `%LOCALAPPDATA%\ThinkTerm\patcher\state.json`.

### Checkout

- Working tree: `%LOCALAPPDATA%\ThinkTerm\patcher\work\src`.
- Shallow clone of the chosen tag with submodules.
- On reuse: fetch the tag, hard reset, clean, update submodules, reapply patches.
- Patch application is checked first; failure stops before any build and names
  the patch that no longer applies.

### Build

- `cargo build --release --locked -p wezterm-gui`, preferring the
  `stable-x86_64-pc-windows-msvc` toolchain because that is what the official
  Windows release uses.
- Perl is required by `openssl-src`; the patcher uses Strawberry Perl from a
  system install or `%USERPROFILE%\.local\strawberry-perl`.
- `CARGO_TARGET_DIR=%LOCALAPPDATA%\ThinkTerm\patcher\work\target`, so repeated
  builds are incremental.
- Only the GUI is rebuilt. This is deliberate: the mux server can keep owning
  the running sessions while the GUI binary is replaced.
- Expected artifact: `target\release\thinkterm-gui.exe`.

### Install

- Resolve the install directory in this order:
  1. `%ProgramFiles%\ThinkTerm`
  2. `%ProgramFiles(x86)%\ThinkTerm`
  3. `%LOCALAPPDATA%\Programs\ThinkTerm`
  4. the directory of `thinkterm.exe` on `PATH`
- Copy the current `thinkterm-gui.exe` to
  `%LOCALAPPDATA%\ThinkTerm\patcher\backups\<timestamp>\`.
- Ask the GUI to close; force-stop only if it does not exit. Do not touch
  `thinkterm-mux-server.exe`.
- Copy the new binary. If the install directory needs elevation, re-run only the
  copy through `Start-Process -Verb RunAs` and verify the copy hash.
- Install the patcher itself to `%LOCALAPPDATA%\ThinkTerm\patcher` so the
  Update button can find it.
- Relaunch the GUI unless `--no-launch`.

### CLI

```
run-patcher.ps1 [--latest | --version X.Y.Z] [--build-only] [--no-launch]
                [--clean] [--jobs N] [--dry-run] [-Verbose]
```

`--jobs` defaults to 4. This is the user's desktop too, so the patcher must not
saturate every core by default.

## Safety

- Only the official `RoversX/ThinkTerm` repository is cloned.
- No secrets, no tokens, no release binaries are executed.
- UAC is requested only for the final copy, never for the build.
- Every install is backed up and the backup path is printed.
- A failed patch, build, or copy leaves the installed GUI untouched.
- The patcher does not delete session data or mux state.

## Acceptance criteria

1. `run-patcher.ps1 --version 0.6.7 --build-only` applies both patches and
   builds `thinkterm-gui.exe`.
2. On a dark theme the pointer is invisible over the grid and one cell has a
   thin light-grey glow; on a light theme the glow is dark grey.
3. Text under the outline is unchanged and readable; blank cells are outlined.
4. Moving over tabs, splits, the sidebar, scrollbars or dialogs restores the
   normal pointer.
5. Resizing, DPI changes, pane font scale and smooth scrolling keep the outline
   on the cell actually under the pointer.
6. Clicking Update with the patcher installed opens a patcher console, does not
   download the stock installer, replaces only the GUI, and relaunches it with
   sessions intact.
7. Removing the patcher script makes the Update button fall back to the stock
   updater.
8. `git status` in the checkout is clean before patching; a second run succeeds.

## Known risks

- **Upstream drift.** Hunk context can change. The patcher must fail loudly and
  name the patch; do not auto-merge silently.
- **Update timing.** The GUI stays open while the build runs and is closed only
  at install. The Update page has no real progress for the build; the patcher
  console is the progress surface.
- **Installer-owned install.** An Inno Setup update from upstream may later
  replace the patched GUI. The update redirect prevents this from inside
  ThinkTerm, but a manual reinstall of the official app will overwrite it.
- **Windows only.** The patch is cross-platform Rust, but the patcher's
  install/elevation path is Windows. macOS/Linux patchers are out of scope.
