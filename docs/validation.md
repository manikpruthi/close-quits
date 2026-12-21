# CloseQuits validation

## Regression fixtures

Run from the repository root with Bash and Swift 6.

```bash
bash -n build.sh
bash -n package.sh
bash Tests/artifacts.sh
test_dir="$(mktemp -d)"
swiftc -swift-version 6 -warnings-as-errors -module-cache-path "$test_dir/modules" \
  Sources/CloseSession.swift Tests/CloseSessionTests.swift -o "$test_dir/close-session-tests"
"$test_dir/close-session-tests"
rm -rf "$test_dir"
```

The shell suite runs copies of the regular entry points in a temporary checkout with stubbed
macOS tools. It tests compiler and signature-verification failures, app promotion failure
and contention, image creation and verification failures, and successful replacement of
both artifacts. It checks the contents of the last good artifact and unrelated release files.
The Swift suite exercises mouse pairing, Shift-bypassed clicks, cancellation of work queued before a stop, trust loss
before a request, and unknown and reused process identities. The quit effect records mock requests.

## Native macOS smoke checklist

Use a disposable checkout, disposable test documents, and an Apple Silicon (`arm64`) test Mac with Swift 6 and the
macOS SDK selected.

- [ ] Run `./build.sh release`. Check `lipo -archs` prints `arm64` and run
  `codesign --verify --strict` against the built app. Launch it and confirm that its menu appears.
- [ ] Run `./package.sh` locally. Verify the generated DMG with `hdiutil verify`, then mount it
  read-only. Check for `CloseQuits.app` and the `Applications` shortcut, verify the enclosed
  signature, and unmount. Use a disposable checkout so the generated image stays out of commits.
- [ ] Grant Accessibility in System Settings. Check that the icon and menu become active within
  the polling interval. Close the last main window of a test app. Observe one normal quit request
  in the CloseQuits log and confirm the app exits.
- [ ] Reopen the test app's window, hold `Shift`, and click its red × button. Confirm the window
  closes normally while the app stays running, and a subsequent normal click (without `Shift`) quits it again.
- [ ] In a disposable unsaved document, click close and cancel the save prompt. Check that the
  document and app stay open. Drag off the red button before releasing it and check the same.
- [ ] Use a test app that can defer `applicationShouldTerminate` for at least 10 seconds after its
  last window closes. Confirm it remains running during the delay and obeys its own eventual
  response. Repeat with the app declining quit. If the test app has helpers, check that they
  follow the app's normal lifecycle. Relaunch the test app and confirm it remains open without a
  fresh close click.
- [ ] Use a test app that delays closing its last window by about one second. Trigger close,
  then toggle **Quit on Close** off before the window disappears. The window should close but
  the app should stay running. Re-enable the setting, reopen the window, and confirm a fresh
  click works.
- [ ] Repeat the delayed close with Accessibility Settings already visible. Turn off CloseQuits
  access before the window disappears and check that no quit request appears, including during the
  two-second status refresh interval. Restore access and check that a fresh click works.
- [ ] On a Mac with a mouse or trackpad plus keyboard controls for the menu bar, hold the red
  button down, disable and re-enable Quit on Close, then release. If macOS completes the window
  close, the app should stay running. A fresh close click should work after reopening the window.
- [ ] Close one of two app windows on the same desktop, with the other minimized, and with the
  other on a separate Space. Check that the app remains running when the other window is counted.
  Repeat a last-window close in full screen, on a secondary display, and under Stage Manager.
  Check that Finder, QuickShare-Mac, OpenMausBot, and auxiliary panels retain their usual close behavior.
