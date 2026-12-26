# CloseQuits

A tiny macOS menu-bar utility that makes an app's red close (×) button **quit the app** instead of
just closing its window — because the minimize (yellow) button already exists for hiding windows.
The behavior below describes a build from the current source.

![CloseQuits menu bar](docs/screenshots/closequits-menu.webp)

## Features

- **Quit on close** — clicking the red × on an app's last window quits the app (`terminate()`), so
  unsaved-changes prompts still appear as usual.
- **Shift-click to keep running** — hold `Shift` while clicking the red × to close the window
  normally without quitting the app.
- **Only when the window really closed** — the app is quit only after the click finishes and its
  last window is actually gone. Dragging off the button, cancelling a "Save?" sheet, or closing one
  of several windows leaves the app running.
- **Auxiliary windows close normally** — Quick Look previews, panels and other non-main windows are
  never treated as a quit.
- **Spaces-aware** — windows open on other desktops count, so an app is not quit while it still has
  a window on another Space.
- **Any display, full screen too** — works the same on the built-in display, extended displays
  (wherever they are arranged, including left of or above the main one) and Sidecar, in normal
  windows and in full screen.
- **System-wide, zero input lag** — the event tap only hands clicks to a background Accessibility check,
  so clicks are never delayed, even when the app under the cursor is hung.
- **Menu-bar only** — runs as an `LSUIElement` with no Dock icon and a negligible footprint.
- **Enable/disable** — toggle the behavior from the menu bar icon at any time.
- **Finder-safe** — Finder is excluded so the desktop/icons are never killed.
- **QuickShare-Mac-safe** — QuickShare-Mac (`tools.macexplorer.quickshare`) is excluded so its Send
  window (transfers, PIN confirmation, QR wake) always closes normally instead of quitting the app.
- **OpenMausBot-safe** — OpenMausBot (`com.openmausbot.app`) is excluded so closing its window never
  quits it, with or without Shift.
- **Apple Silicon (`arm64`)** — native Apple Silicon binary, macOS 13 or later.
- **No third-party dependencies** — pure AppKit/ApplicationServices, ad-hoc signed.

## Requirements

- Apple Silicon (`arm64`) Mac running macOS 13 or later
- Accessibility permission (see [Permissions](#permissions))
- To build from source: Xcode Command Line Tools (`xcode-select --install`); Xcode 16+ also works

## Install

### Option 1: DMG (easiest)

1. Download `CloseQuits-1.1.0.dmg` from [GitHub Releases](https://github.com/manikpruthi/close-quits/releases/latest) (or download the latest `close-quits-macos-arm64` DMG artifact from a manual GitHub Actions run — see [Releasing and CI](docs/releasing.md))
2. Drag **CloseQuits.app** into **Applications**
3. Open it from Applications (right-click → **Open** the first time, since the build is ad-hoc signed and not notarized)

### Option 2: Build from source

```bash
./build.sh release
cp -R "$HOME/Library/Caches/CloseQuitsBuild/CloseQuits.app" /Applications/
open "/Applications/CloseQuits.app"
```

### Option 3: Build and package a DMG

```bash
./package.sh          # builds arm64 app, writes release/CloseQuits-<version>.dmg
```

Packaging uses a private release build and verifies the disk image before replacing the
versioned DMG. Use `./build.sh release` to produce the app in the build cache.

## Permissions

CloseQuits needs **Accessibility** access to read the UI element under the cursor and create the
event tap:

1. Open the menu-bar icon → **Grant Accessibility Access…** (shows the system prompt with an
   **Open System Settings** button), or go to **System Settings → Privacy & Security →
   Accessibility**.
2. Enable **CloseQuits**.
3. Within ~2 seconds the menu shows *Accessibility: Granted* and the tap starts — no relaunch
   needed. Revoking access stops the tap the same way.

> **After updating or rebuilding:** the app is ad-hoc signed, so every new build has a different
> signature and macOS silently stops trusting it, even though the switch in Settings still looks
> on. Remove CloseQuits from the Accessibility list (−) and add it again.

## Usage

| Action | How |
| --- | --- |
| Quit an app by closing it | Click the red × on the last main window |
| Close window without quitting | Hold `Shift` and click the red × |
| Enable / disable | Menu bar icon → **Quit on Close** (checkmark = on; greyed out until Accessibility is granted) |
| Check permission status | Menu bar icon shows *Accessibility: Granted* or *Grant Accessibility Access…* |
| Quit CloseQuits | Menu bar icon → **Quit CloseQuits** (or `⌘Q` with menu open) |

Minimize (yellow) and zoom (green) keep their normal behavior. The menu-bar icon is dimmed whenever
quit-on-close is not active (disabled or no Accessibility access).

## How it works

- A `CGEvent` tap (active, which needs only Accessibility — listen-only taps would also need Input Monitoring) observes left mouse down/up and hands the location to a background
  queue, so the tap never blocks input. Accessibility calls have a 0.25 s timeout. Holding `Shift` on
  mouse-down or mouse-up skips quit detection so the click closes the window normally without quitting the app.
- On mouse-down, `AXUIElementCopyElementAtPosition` finds the element under the cursor. It is a
  candidate only if it has the `AXCloseButton` subrole (or is a button equal to its window's
  `kAXCloseButtonAttribute`), belongs to the app's main window, the app isn't excluded (Finder,
  QuickShare-Mac, OpenMausBot), and that is the app's only window.
- On mouse-up, the app's windows are polled for up to 1.5 s. A window counts as open if it is on
  screen over a display, minimized (AX `kAXMinimizedAttribute`), or on a Space no display is
  showing (`CGWindowListCopyWindowInfo` plus private SkyLight calls; without them only the first
  two count). A window lying entirely inside another on-screen window of the same app is counted
  as part of it: in full screen the title bar/toolbar strip that slides down when the pointer
  reaches the top of the display (always showing when its × is clicked) is a separate window, as
  is a sheet. All positions — the click, the AX hit-test, CG window bounds and `CGDisplayBounds` —
  are in the same global display coordinates, so displays at negative coordinates need no special
  handling. Hidden windows that apps keep after "closing" them — ordered out or parked
  off-screen, as Activity Monitor does — are ignored even if the app still lists them over AX.
  With Stage Manager on, such hidden windows still show as thumbnails in the strip (CG reports the
  app's window at the thumbnail's frame, under a matching `WindowManager` frame); a strip window
  only counts if Accessibility lists an open window for it other than the one whose × was
  clicked, i.e. a real window in another stage.
- Apps that hide their window instead of closing it may keep listing it over Accessibility, so
  the window whose × was clicked is ignored in the AX count once it leaves the display.
- When the last window closes, CloseQuits sends the original app instance a normal quit request
  (`terminate()`). The app can finish saving, present a prompt, or decide to stay running.
- Accessibility trust is re-checked every 2 s and immediately before sending a quit request.
  Disabling Quit on Close or stopping the tap discards queued checks and unfinished mouse clicks.
- Quit requests and window checks can be inspected with
  `log show --last 10m --debug --predicate 'subsystem == "com.manikpruthi.closequits"'`.

### Known limitations

- A close that completes later than 1.5 s after the click (e.g. after answering a "Save?" sheet)
  leaves the app running.
- Minimized windows on another Space may not be counted.
- A separate window placed entirely inside another window of the same app is counted together
  with it, so closing the outer one is treated as a possible last-window close; the app is still
  only quit if the inner window is gone too.
- Apps can keep running in the background if they decline a quit request or leave helpers running.

## Validation

Run the [regression fixtures and macOS smoke checklist](docs/validation.md) when changing the build,
packaging, or quit behavior. See [Releasing and CI](docs/releasing.md) for the manual GitHub
Actions workflow (`Verify and Package`, triggered via **Actions → Run workflow**) and artifact
verification steps.

## Project layout

```
close-quits/
├── Sources/
│   ├── main.swift        # AppDelegate, CloseQuitManager, event tap, AX detection
│   └── CloseSession.swift # click pairing, cancellation, and launch identity
├── Resources/
│   └── Info.plist        # LSUIElement menu-bar app
├── docs/
│   ├── screenshots/      # README images
│   ├── releasing.md      # manual GitHub Actions workflow and install/signing notes
│   └── validation.md     # regression fixtures and physical-Mac smoke checklist
├── build.sh              # Apple Silicon (arm64) build
├── package.sh            # release build + DMG
└── README.md
```

Not affiliated with Apple. macOS is a trademark of Apple Inc.

## Provenance

CloseQuits is an **original project, not a fork**. Its source was written from scratch for this
repository. The close-to-quit behavior is inspired by the Windows title-bar convention (the × quits
the app) and by macOS utilities that remap the red close button; no upstream source code, assets, or
licenses were copied.

## License

MIT — see [LICENSE](./LICENSE).