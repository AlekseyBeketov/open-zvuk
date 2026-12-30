#!/bin/sh
set -eu
umask 022
cd "$(dirname "$0")"
compiler=${BLOOD:-.tools/blood-0.0.26/blood}
if [ ! -x "$compiler" ]; then
    compiler=$(command -v blood) || { echo "Для сборки нужен Blood 0.0.26" >&2; exit 1; }
fi
bundle="out/Пульс.app"
mkdir -p out
temp=$(mktemp -d out/.pulse.XXXXXX)
trap 'rm -rf "$temp"' EXIT
contents="$temp/Пульс.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" "$temp/Pulse.iconset"
"$compiler" build --offline --release -o "$contents/MacOS/Pulse"
clang -fobjc-arc -framework AppKit mac/Icon.m -o "$temp/icon"
"$temp/icon" "$temp/Pulse.iconset"
iconutil -c icns "$temp/Pulse.iconset" -o "$contents/Resources/Pulse.icns"
cp mac/Info.plist "$contents/Info.plist"
cp mac/Service.js mac/Playback.js mac/Flow.js mac/Equalizer.js mac/TrackMenu.js "$contents/Resources/"
cp LICENSE NOTICE.md "$contents/Resources/"
mkdir -p "$contents/Resources/licenses/Blood"
cp licenses/Blood/LICENSE licenses/Blood/THIRD-PARTY-NOTICES.md licenses/Blood/UNICODE-LICENSE.txt "$contents/Resources/licenses/Blood/"
codesign --force --sign - "$temp/Пульс.app"
codesign --verify --strict "$temp/Пульс.app"
if [ -e "$bundle" ]; then
    mv "$bundle" "$temp/previous.app"
fi
if ! mv "$temp/Пульс.app" "$bundle"; then
    if [ -e "$temp/previous.app" ]; then mv "$temp/previous.app" "$bundle"; fi
    exit 1
fi
echo "$bundle"
