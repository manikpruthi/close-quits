#!/bin/bash
# Run only in the trusted, manually dispatched macOS signing job.
set -euo pipefail
umask 077
: "${RUNNER_TEMP:?}"
: "${MAC_SIGN_P12:?Missing signing certificate secret}"
: "${MAC_SIGN_PASSWORD:?Missing signing password secret}"
[[ $# -eq 7 ]] || exit 2
source_dmg=$1
app_name=$2
bundle_id=$3
executable=$4
artifact_name=$5
release_dir=$6
make_zip=$7
stage="$(mktemp -d "$RUNNER_TEMP/mac-app-signing.XXXXXXXX")"
keychain="$stage/release.keychain-db"
mounted=0
cleanup() {
  if [[ "$mounted" == 1 ]]; then hdiutil detach "$stage/mount" -quiet || true; fi
  security delete-keychain "$keychain" >/dev/null 2>&1 || true
  rm -rf "$stage"
}
trap cleanup EXIT
mkdir "$stage/mount" "$stage/payload"
hdiutil verify "$source_dmg" >/dev/null
hdiutil attach -readonly -nobrowse -mountpoint "$stage/mount" "$source_dmg" >/dev/null
mounted=1
[[ "$(readlink "$stage/mount/Applications")" == /Applications ]]
[[ -d "$stage/mount/$app_name.app" && ! -L "$stage/mount/$app_name.app" ]]
ditto "$stage/mount/$app_name.app" "$stage/payload/$app_name.app"
hdiutil detach "$stage/mount" -quiet
mounted=0
app="$stage/payload/$app_name.app"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" == "$bundle_id" ]]
[[ "$(lipo -archs "$app/Contents/MacOS/$executable")" == arm64 ]]
[[ "$(ls -A "$app/Contents/MacOS")" == "$executable" ]]
[[ -z "$(find "$app" -type l -print -quit)" ]]
codesign --verify --strict "$app"
codesign -dv "$app" 2>&1 | grep -qx 'Signature=adhoc'
# These three bundles have no independently signable nested code or custom entitlements.
# Fail closed if that changes, rather than using a recursive signing override.
[[ -z "$(find "$app/Contents" -mindepth 1 \( -name '*.app' -o -name '*.xpc' -o -name '*.framework' -o -name '*.dylib' -o -name '*.appex' \) -print -quit)" ]]
ln -s /Applications "$stage/payload/Applications"

printf '%s' "$MAC_SIGN_P12" | base64 -D > "$stage/cert.p12"
fingerprint=B5A7080245F1506326A1C2E6323612DA91B01575
keychain_password="$(openssl rand -hex 32)"
security create-keychain -p "$keychain_password" "$keychain"
security list-keychains -d user -s "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import "$stage/cert.p12" -P "$MAC_SIGN_PASSWORD" -k "$keychain" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$keychain_password" "$keychain" >/dev/null
security find-identity -p codesigning "$keychain" | grep -F "$fingerprint"
security find-certificate -p "$keychain" | openssl x509 -outform DER | shasum -a 256 | grep '^5f1e7b06c8837493ee66437c5dcba0b5daa6290f027fa93e85825b75fdd72f95 '
unset MAC_SIGN_P12 MAC_SIGN_PASSWORD keychain_password
rm -f "$stage/cert.p12"
requirement="identifier \"$bundle_id\" and certificate leaf = H\"$fingerprint\""
sign=(codesign --force --keychain "$keychain" --sign "$fingerprint" --timestamp=none)
"${sign[@]}" --preserve-metadata=entitlements,flags --requirements "=designated => $requirement" "$app"
codesign --verify --strict --all-architectures -R "=$requirement" "$app"
codesign -d -r- "$app"

mkdir -p "$release_dir"
hdiutil create -volname "$app_name" -srcfolder "$stage/payload" -format UDZO \
  "$release_dir/$artifact_name.dmg" >/dev/null
"${sign[@]}" "$release_dir/$artifact_name.dmg"
codesign --verify --strict -R "=certificate leaf = H\"$fingerprint\"" "$release_dir/$artifact_name.dmg"
hdiutil verify "$release_dir/$artifact_name.dmg" >/dev/null
hdiutil attach -readonly -nobrowse -mountpoint "$stage/mount" "$release_dir/$artifact_name.dmg" >/dev/null
mounted=1
codesign --verify --strict -R "=$requirement" "$stage/mount/$app_name.app"
hdiutil detach "$stage/mount" -quiet
mounted=0
if [[ "$make_zip" == 1 ]]; then
  ditto -c -k --norsrc --noextattr --keepParent "$app" "$release_dir/$artifact_name.zip"
  unzip -tq "$release_dir/$artifact_name.zip"
  mkdir "$stage/unzipped"
  ditto -x -k "$release_dir/$artifact_name.zip" "$stage/unzipped"
  codesign --verify --strict -R "=$requirement" "$stage/unzipped/$app_name.app"
  (cd "$release_dir" && shasum -a 256 "$artifact_name.dmg" "$artifact_name.zip" > SHA256SUMS.txt)
else
  (cd "$release_dir" && shasum -a 256 "$artifact_name.dmg" > SHA256SUMS.txt)
fi
(cd "$release_dir" && shasum -a 256 -c SHA256SUMS.txt)
