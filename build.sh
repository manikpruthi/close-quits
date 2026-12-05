#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="CloseQuits"
BUILD_DIR="${CLOSE_QUITS_BUILD_DIR:-$HOME/Library/Caches/CloseQuitsBuild}"
APP="$BUILD_DIR/$APP_NAME.app"
MODE="${1:-debug}"

SDK="$(xcrun --show-sdk-path)"
MIN_MACOS="13.0"

if [ "$MODE" = "release" ] || [ "$MODE" = "--release" ]; then
    OPTIMIZATION=(-O -whole-module-optimization)
else
    OPTIMIZATION=(-Onone -g)
fi

SOURCES=()
while IFS= read -r file; do SOURCES+=("$file"); done < <(find Sources -name '*.swift' | sort)

mkdir -p "$BUILD_DIR"
STAGE="$(mktemp -d "$BUILD_DIR/.close-quits-build.XXXXXXXX")"
STAGED_APP="$STAGE/$APP_NAME.app"
BACKUP="$STAGE/previous.app"
LOCK="$BUILD_DIR/.close-quits-promotion"
LOCK_HELD=false

cleanup() {
    local status=$?
    trap '' HUP INT TERM
    if [ -e "$BACKUP" ] || [ -L "$BACKUP" ]; then
        if [ ! -e "$APP" ] && [ ! -L "$APP" ]; then
            if ! mv "$BACKUP" "$APP"; then
                printf 'Could not restore the previous app. It is saved at %s\n' "$BACKUP" >&2
                rmdir "$LOCK"
                return 1
            fi
        fi
    fi
    rm -rf "$STAGE"
    if "$LOCK_HELD"; then rmdir "$LOCK"; fi
    return "$status"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$STAGED_APP/Contents/MacOS" "$STAGED_APP/Contents/Resources"
EXECUTABLE="$STAGED_APP/Contents/MacOS/$APP_NAME"

BINARIES=()
for ARCH in arm64 x86_64; do
    OUT="$STAGE/$APP_NAME-$ARCH"
    echo "Compiling ${#SOURCES[@]} Swift files for $ARCH-apple-macos$MIN_MACOS ($MODE)…"
    swiftc -swift-version 6 -sdk "$SDK" -target "$ARCH-apple-macos$MIN_MACOS" "${OPTIMIZATION[@]}" \
        "${SOURCES[@]}" -o "$OUT" -framework AppKit -framework ApplicationServices
    BINARIES+=("$OUT")
done

lipo -create "${BINARIES[@]}" -output "$EXECUTABLE"
test -x "$EXECUTABLE"
lipo "$EXECUTABLE" -verify_arch arm64
lipo "$EXECUTABLE" -verify_arch x86_64
cp Resources/Info.plist "$STAGED_APP/Contents/Info.plist"
printf 'APPL????' > "$STAGED_APP/Contents/PkgInfo"
codesign --force --sign - "$STAGED_APP"
codesign --verify --strict "$STAGED_APP"
lipo -info "$EXECUTABLE"

touch "$BUILD_DIR/.metadata_never_index"
# Only one invocation can replace the published bundle at a time. The backup
# and both bundle paths are on the same filesystem.
if ! mkdir "$LOCK" 2>/dev/null; then
    printf 'Could not acquire the build promotion lock at %s\n' "$LOCK" >&2
    exit 1
fi
LOCK_HELD=true
if [ -e "$APP" ] || [ -L "$APP" ]; then mv "$APP" "$BACKUP"; fi
mv "$STAGED_APP" "$APP"
echo "Built $APP"
