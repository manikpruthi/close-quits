#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMP="$(mktemp -d)"
trap 'rm -rf "$TEMP"' EXIT
mkdir -p "$TEMP/bin" "$TEMP/repo/release"
cp "$ROOT/build.sh" "$ROOT/package.sh" "$TEMP/repo/"
cp -R "$ROOT/Sources" "$ROOT/Resources" "$TEMP/repo/"

for tool in xcrun swiftc lipo codesign plutil ditto hdiutil mv; do
    ln -s "$ROOT/Tests/fixtures/native-tool" "$TEMP/bin/$tool"
done
export PATH="$TEMP/bin:$PATH"
export CLOSE_QUITS_BUILD_DIR="$TEMP/build with spaces"

cd "$TEMP/repo"
VERSION="$(plutil -extract CFBundleShortVersionString raw -o - Resources/Info.plist)"
IMAGE="release/CloseQuits-$VERSION.dmg"
APP="$CLOSE_QUITS_BUILD_DIR/CloseQuits.app"
EXECUTABLE="$APP/Contents/MacOS/CloseQuits"
mkdir -p "$(dirname "$EXECUTABLE")"
printf 'old executable\n' > "$EXECUTABLE"
chmod +x "$EXECUTABLE"
cp "$EXECUTABLE" "$TEMP/old-executable"
printf 'old image\n' > "$IMAGE"
cp "$IMAGE" "$TEMP/old-image"
printf 'other version\n' > release/CloseQuits-0.1.dmg
printf 'unrelated file\n' > release/notes.txt

assert_clean() {
    shopt -s nullglob dotglob
    local stages=("$CLOSE_QUITS_BUILD_DIR"/.close-quits-* release/.close-quits-*)
    shopt -u nullglob dotglob
    test "${#stages[@]}" -eq 0
}

assert_unrelated() {
    test "$(cat release/CloseQuits-0.1.dmg)" = 'other version'
    test "$(cat release/notes.txt)" = 'unrelated file'
}

expect_failure() {
    local step="$1"
    shift
    if FAIL_STEP="$step" "$@" > "$TEMP/last-run" 2>&1; then
        printf 'Expected %s to fail at %s\n' "$*" "$step" >&2
        cat "$TEMP/last-run" >&2
        exit 1
    fi
}

for step in compile-arm64 compile-x86_64 sign-verify promote-app; do
    expect_failure "$step" ./build.sh
    cmp "$TEMP/old-executable" "$EXECUTABLE"
    test -x "$EXECUTABLE"
    assert_clean
    printf 'PASS build failure at %s\n' "$step"
done

mkdir "$CLOSE_QUITS_BUILD_DIR/.close-quits-promotion"
expect_failure promotion-busy ./build.sh
cmp "$TEMP/old-executable" "$EXECUTABLE"
rmdir "$CLOSE_QUITS_BUILD_DIR/.close-quits-promotion"
assert_clean
printf 'PASS competing build preserves published app\n'

for step in compile-arm64 image-create image-verify promote-image; do
    expect_failure "$step" ./package.sh
    cmp "$TEMP/old-image" "$IMAGE"
    cmp "$TEMP/old-executable" "$EXECUTABLE"
    assert_unrelated
    assert_clean
    printf 'PASS package failure at %s\n' "$step"
done

./build.sh --release
grep -qx 'arm64 release' "$EXECUTABLE"
grep -qx 'x86_64 release' "$EXECUTABLE"
test -s "$APP/signed"
test -s "$APP/Contents/Info.plist"
cmp "$TEMP/old-image" "$IMAGE"
assert_clean
printf 'PASS build promotes a verified universal bundle\n'

./build.sh
grep -qx 'arm64 debug' "$EXECUTABLE"
cp "$EXECUTABLE" "$TEMP/debug-executable"
./package.sh
hdiutil verify "$IMAGE"
cmp "$TEMP/debug-executable" "$EXECUTABLE"
assert_unrelated
assert_clean
printf 'PASS package replaces only the requested image using a release build\n'
