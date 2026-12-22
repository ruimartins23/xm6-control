#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/xm6-widget-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/installed" "$work/other"
printf '#include <unistd.h>\nint main(void) { sleep(15); return 0; }\n' |
    xcrun clang -x c - -o "$work/installed/XM6Widget"
cp "$work/installed/XM6Widget" "$work/other/XM6Widget"
xcrun swiftc Sources/XM6Control/WidgetUpdate.swift Tests/WidgetUpdate/main.swift -o "$work/check"
"$work/check" "$work"
