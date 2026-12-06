# Project instructions

Read `DESIGN.md` first. It is the contract for the feature and the patcher.

## Rules

- Never turn this into a fork. The official `RoversX/ThinkTerm` tag is the only
  app source; changes live in `patches/`.
- Keep patches small and ordered. A patch must apply cleanly to the tag named
  in `pin.txt` before it is committed.
- The patcher builds **only** `wezterm-gui`; the mux server must keep running.
- Do not add browser-client work, telemetry, tokens, or network calls other
  than the official repository.
- No secrets in files, argv, logs, or tracker comments.
- PowerShell must stay Windows PowerShell 5.1 compatible unless the design is
  explicitly changed.

## Verification

Builds default to `--jobs 4`. Keep it that way: this host is also the user's
desktop, and a default cargo build spawns enough `rustc` processes to saturate
every core. Only raise it when the user explicitly asks.

A clean release build needs roughly 8-10 GB free on the drive holding
`%LOCALAPPDATA%\ThinkTerm\patcher`. The patcher refuses to start below 8 GB so
the failure is legible instead of a late `os error 112`.

```powershell
# patches apply to the pinned tag
.\patcher\run-patcher.ps1 --version 0.6.7 --dry-run

# full build, no install
.\patcher\run-patcher.ps1 --version 0.6.7 --build-only --jobs 4

# install smoke test (asks for UAC only at the copy)
.\patcher\run-patcher.ps1 --version 0.6.7 --jobs 4
```

Visual checks are manual: dark theme, light theme, blank cell, wide glyph,
scrollback, split, inactive pane, tab bar, scrollbar.

## Antivirus

Avast's AutoSandbox flags Rust's `build-script-*.exe` files under the Cargo
target, and can hold the unsigned patched GUI. Before the first build, add two
narrow exceptions (run `scripts/allow-av.ps1` for the exact paths):

- `%LOCALAPPDATA%\ThinkTerm\patcher\*`
- `<install dir>\thinkterm-gui.exe`

Do not disable shields globally and do not exclude all of `%TEMP%`. Check
`C:\ProgramData\Avast Software\Avast\log\autosandbox.log` when a build stalls.
The final binary is unsigned because it is a local rebuild; distribution would
need code signing, not just an exclusion.

## Pull requests

Keep patches rebased on the pinned tag, run `scripts/check.ps1`, and say which
ThinkTerm version and theme you tested.

