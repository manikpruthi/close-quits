# Releasing and CI Verification

CloseQuits builds for **Apple Silicon (`arm64`) only** on macOS 13.0 or later.

## GitHub Actions workflow

- **Workflow name**: `Verify and Package` ([`.github/workflows/verify-and-package.yml`](../.github/workflows/verify-and-package.yml))
- **Trigger**: Manual `workflow_dispatch` only (`permissions: contents: read`). There are no `push`, `pull_request`, or `schedule` triggers, no GitHub Releases are published, and no secrets are used.
- **Runner**: `macos-15` (`arm64`).

### How to run

1. Commit and push your changes to `main`. GitHub Actions runs the workflow definition from the committed branch ref.
2. In GitHub, open **Actions → Verify and Package → Run workflow**, select `main`, and click **Run workflow**.
   Or from the CLI:
   ```bash
   gh workflow run verify-and-package.yml --ref main
   gh run watch <run-id> --exit-status
   ```

### What runs on GitHub (`macos-15`)

1. Confirms the runner architecture is `arm64` (`uname -m`).
2. Runs shell syntax checks (`bash -n build.sh`, `bash -n package.sh`) and the stubbed packaging/promotion regression suite (`bash Tests/artifacts.sh`).
3. Compiles and runs the Swift 6 mock suite (`Sources/CloseSession.swift` + `Tests/CloseSessionTests.swift` with `-warnings-as-errors`).
4. Runs `./build.sh release` and verifies `lipo -archs` outputs `arm64` only and `codesign --verify --strict` passes.
5. Runs `./package.sh`, verifies the DMG with `hdiutil verify`, mounts it read-only to verify `CloseQuits.app` (`lipo -archs` = `arm64`, `codesign --verify --strict`) and the `Applications` symlink, generates `SHA256SUMS.txt`, and verifies it with `shasum -a 256 -c SHA256SUMS.txt`.
6. Uploads the Actions artifact `close-quits-macos-arm64` with `retention-days: 7` containing `CloseQuits-<version>.dmg` and `SHA256SUMS.txt`.

## Downloading, verifying, and installing the artifact

Prebuilt installers are published on [GitHub Releases](https://github.com/manikpruthi/close-quits/releases/latest). To download a fresh build from a manual Actions run instead:

1. Download the `close-quits-macos-arm64` artifact from the completed workflow run UI (or via CLI):
   ```bash
   gh run download <run-id> -n close-quits-macos-arm64 -D ./close-quits-artifact
   cd ./close-quits-artifact
   shasum -a 256 -c SHA256SUMS.txt
   ```
2. Optionally inspect the enclosed app before installing:
   ```bash
   hdiutil attach CloseQuits-*.dmg -nobrowse -readonly -mountpoint /tmp/closequits-mnt
   lipo -archs /tmp/closequits-mnt/CloseQuits.app/Contents/MacOS/CloseQuits
   codesign --verify --strict --verbose=2 /tmp/closequits-mnt/CloseQuits.app
   hdiutil detach /tmp/closequits-mnt
   ```
3. Open `CloseQuits-<version>.dmg` and drag **CloseQuits.app** into **Applications**.
4. **Ad-hoc signed / not notarized**: Builds are ad-hoc signed (`codesign --force --sign -`) and are **not** Developer ID signed or notarized by Apple. On first launch, macOS Gatekeeper will block a normal double-click; right-click **CloseQuits.app → Open** (or allow it in **System Settings → Privacy & Security → Open Anyway**).
5. Grant **Accessibility** access when prompted (or in **System Settings → Privacy & Security → Accessibility**). After replacing an ad-hoc build with a newer build, remove the old entry (`−`) and re-add `CloseQuits` in Accessibility settings so macOS recognizes the new signature.

## What still needs a physical Mac

CI only validates compilation, mock `CloseSession` state transitions, packaging, signatures, and checksums. The following require an interactive session on a real Apple Silicon Mac (see [`docs/validation.md`](validation.md)):

- Accessibility permission prompts and 2-second trust polling (`AXIsProcessTrustedWithOptions`)
- Live `CGEvent` tap interception and `AXUIElement` close-button hit-testing
- Unsaved-document prompts, Save/Cancel sheets, drag-off cancellation, and deferred termination (`applicationShouldTerminate`)
- Multi-display arrangements, Spaces, full-screen windows, Stage Manager, and excluded apps (Finder, QuickShare-Mac, OpenMausBot)
