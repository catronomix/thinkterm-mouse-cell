# Contributing

This project patches ThinkTerm; it does not vendor or fork it.

## Before you change a patch

1. Pick the official ThinkTerm tag in `pin.txt`.
2. Apply `patches/*.patch` to a clean checkout.
3. Change the Rust source in that checkout, not in a fork.
4. Regenerate the patch series in filename order.
5. Run `.\scripts\check.ps1`.
6. Build with `.\patcher\run-patcher.ps1 --version <tag> --build-only --jobs 4`.
7. Include the ThinkTerm tag and the theme you tested in the pull request.

## Rules

- Keep the patch small and ordered. Do not add browser-client work.
- The patcher builds only `wezterm-gui`; the mux server must keep running.
- Never add secrets, tokens, telemetry, or a second network endpoint.
- Keep PowerShell compatible with Windows PowerShell 5.1.
- Builds use 4 jobs by default. Do not raise that without asking.
