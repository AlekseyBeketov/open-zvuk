#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
compiler=${BLOOD:-"$PWD/.tools/blood-0.0.26/blood"}
if [ ! -x "$compiler" ]; then
    compiler=$(command -v blood) || { echo "Для проверки нужен Blood 0.0.26" >&2; exit 1; }
fi
case "$compiler" in /*) ;; *) compiler="$PWD/$compiler" ;; esac
check=$(mktemp -d "${TMPDIR:-/tmp}/pulse-qa.XXXXXX")
trap 'rm -rf "$check"' EXIT
contents="$check/Transport.app/Contents"
mkdir -p "$check/mac" "$contents/MacOS" "$contents/Resources"
cp main.blood view.blood package.blood "$check/"
cp mac/*.m mac/*.h tests/Transport.m "$check/mac/"
cp mac/Service.js mac/Playback.js mac/Flow.js mac/Equalizer.js mac/TrackMenu.js tests/fixture.html "$contents/Resources/"
sed 's/local.zvukbloody.Pulse/local.zvukbloody.TransportTest/; s/<string>Pulse<\//<string>Transport<\//g' mac/Info.plist > "$contents/Info.plist"
cd "$check"
sed -i '' -e '/^void pulse_open/i\
#include "Transport.m"
' -e '/\[app setup\];/a\
        startTests();
' -e '/activateIgnoringOtherApps/d' -e 's/\[self.window makeKeyAndOrderFront:nil\];/[self.window orderBack:nil];/g' mac/Host.m
sed -i '' -e 's|\[self.catalogue loadRequest:.*|[self.catalogue loadHTMLString:[NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"fixture" withExtension:@"html"] encoding:NSUTF8StringEncoding error:nil] baseURL:url];|' mac/Service.m
if grep -q 'loadRequest:' mac/Service.m || ! grep -q 'loadHTMLString:' mac/Service.m; then
    echo "Подмена загрузки тестовой страницей не сработала" >&2
    exit 1
fi
"$compiler" build --offline -o Transport.app/Contents/MacOS/Transport
codesign --force --sign - Transport.app
Transport.app/Contents/MacOS/Transport
