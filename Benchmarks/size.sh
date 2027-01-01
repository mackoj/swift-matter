#!/bin/bash
# Checks what the library adds to an app: the size of a small controller, built for release and stripped (macOS).
set -euo pipefail
budget_kb=7000

root="$(cd "$(dirname "$0")/.." && pwd)"
options=(--package-path "$root/Interop" -c release --product interop-controller)
swift build "${options[@]}"
binary="$(mktemp)"
trap 'rm -f "$binary"' EXIT
cp "$(swift build "${options[@]}" --show-bin-path)/interop-controller" "$binary"
strip "$binary"
size_kb=$(($(stat -f %z "$binary") / 1000))
echo "interop-controller: $size_kb kB, budget $budget_kb kB"
[ "$size_kb" -le "$budget_kb" ]
