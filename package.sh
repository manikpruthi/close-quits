#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(plutil -extract CFBundleShortVersionString raw -o - Resources/Info.plist)"
case "$VERSION" in
    ''|*[!0-9.]*)
        printf 'Invalid CFBundleShortVersionString: %s\n' "$VERSION" >&2
        exit 1
        ;;
esac

APP_NAME="CloseQuits"
BUILD_DIR="${CLOSE_QUITS_BUILD_DIR:-$HOME/Library/Caches/CloseQuitsBuild}"
RELEASE_DIR="release"
IMAGE_NAME="$APP_NAME-$VERSION.dmg"

mkdir -p "$BUILD_DIR" "$RELEASE_DIR"
STAGE="$(mktemp -d "$RELEASE_DIR/.close-quits-package.XXXXXXXX")"
PACKAGE_BUILD=""
cleanup() {
    rm -rf "$STAGE"
    if [ -n "$PACKAGE_BUILD" ]; then rm -rf "$PACKAGE_BUILD"; fi
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# Give this invocation a private release build so a parallel debug build
# cannot replace the app while it is being copied into the image.
PACKAGE_BUILD="$(mktemp -d "$BUILD_DIR/.close-quits-package.XXXXXXXX")"
CLOSE_QUITS_BUILD_DIR="$PACKAGE_BUILD" ./build.sh release

PAYLOAD="$STAGE/payload"
mkdir "$PAYLOAD"
ditto "$PACKAGE_BUILD/$APP_NAME.app" "$PAYLOAD/$APP_NAME.app"
ln -s /Applications "$PAYLOAD/Applications"

IMAGE="$STAGE/$IMAGE_NAME"
DESTINATION="$RELEASE_DIR/$IMAGE_NAME"
hdiutil create -srcfolder "$PAYLOAD" -format UDZO -volname "$APP_NAME" "$IMAGE" >/dev/null
test -s "$IMAGE"
hdiutil verify "$IMAGE" >/dev/null

if [ -d "$DESTINATION" ]; then
    printf 'Image destination is a directory: %s\n' "$DESTINATION" >&2
    exit 1
fi
touch "$RELEASE_DIR/.metadata_never_index"
mv -f "$IMAGE" "$DESTINATION"
echo "Packaged $DESTINATION"
