# AGENTS.md

Shared instructions for coding agents working in `manikpruthi/close-quits`.

## Project overview

- **Target architecture**: Apple Silicon (`arm64`) only, macOS 13.0 or later.
- **Stack**: Swift 6 (`swiftc -swift-version 6`), AppKit, and ApplicationServices; no third-party dependencies.
- **Signing**: Ad-hoc signed (`codesign --force --sign -`), not Developer ID signed or notarized.

## Build, test, and package

Run from the repository root:

```bash
# Shell syntax and regression suite (stubbed native tools)
bash -n build.sh
bash -n package.sh
bash Tests/artifacts.sh

# Swift 6 mock unit tests (CloseSession)
test_dir="$(mktemp -d)"
swiftc -swift-version 6 -warnings-as-errors -module-cache-path "$test_dir/modules" \
  Sources/CloseSession.swift Tests/CloseSessionTests.swift -o "$test_dir/close-session-tests"
"$test_dir/close-session-tests"
rm -rf "$test_dir"

# Native arm64 release build and DMG packaging (use disposable checkout or restore tracked DMG)
./build.sh release
./package.sh
```

- `build.sh` compiles an `arm64`-only binary and verifies `lipo -archs` equals `arm64` and `codesign --verify --strict` passes.
- `package.sh` builds a release app in a private staging directory and writes `release/CloseQuits-<version>.dmg`. Do not commit regenerated binary `.dmg` files from local test runs unless explicitly updating a release image.

## GitHub Actions and release rules

- Workflow file: [`.github/workflows/verify-and-package.yml`](.github/workflows/verify-and-package.yml) (`Verify and Package`).
- Trigger policy: **manual `workflow_dispatch` only** (`permissions: contents: read`). Never add `push`, `pull_request`, `schedule`, or other automatic triggers. Never publish GitHub Releases. Never use production secrets or live accounts in tests.
- Runner: `macos-15` (Apple Silicon `arm64`).
- Artifact: uploads `close-quits-macos-arm64` (`retention-days: 7`) containing `CloseQuits-<version>.dmg` and `SHA256SUMS.txt`.
- Workflow changes only take effect after committing and pushing to `main`; trigger via GitHub **Actions → Run workflow** (or `gh workflow run verify-and-package.yml --ref main`).

## Verification boundaries

- **Runs on GitHub (`macos-15`)**: shell syntax/regressions (`Tests/artifacts.sh`), Swift mock tests (`CloseSessionTests.swift`), native `arm64` release build, ad-hoc `codesign --verify --strict`, DMG packaging/mount verification, and SHA-256 checksum verification.
- **Requires a physical Mac**: Accessibility (`AXUIElement`) trust grants and 2 s polling, `CGEvent` tap click interception, multi-display/Spaces/full-screen/Stage Manager window detection, and real app unsaved-document / Save-sheet / deferred-termination prompts. See [`docs/validation.md`](docs/validation.md) and [`docs/releasing.md`](docs/releasing.md).
