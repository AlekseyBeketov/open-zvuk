#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
sh build.sh
version=$(plutil -extract CFBundleShortVersionString raw mac/Info.plist)
archive="Pulse-$version-arm64.zip"
bundle="out/Пульс.app"
plutil -lint "$bundle/Contents/Info.plist"
test "$(lipo -archs "$bundle/Contents/MacOS/Pulse")" = arm64
ditto -c -k --norsrc --noextattr --noqtn --keepParent "$bundle" "out/$archive"
check=$(mktemp -d "$PWD/out/.verify.XXXXXX")
trap 'rm -rf "$check"' EXIT
ditto -x -k "out/$archive" "$check"
codesign --verify --strict "$check/Пульс.app"
diff -qr "$bundle" "$check/Пульс.app"
cd out
shasum -a 256 "$archive" > "$archive.sha256"
shasum -a 256 -c "$archive.sha256"
