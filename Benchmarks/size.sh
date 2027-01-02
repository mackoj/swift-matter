#!/bin/bash
# Checks what the library adds to an app: the size of two controllers, built for release and stripped (macOS). The large
# one has every cluster of `MatterClusters`, and the small one none.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
binary="$(mktemp)"
trap 'rm -f "$binary"' EXIT
failures=0
check() {
    local product="$1" budget_kb="$2" size_kb options
    options=(--package-path "$root/Interop" -c release --product "$product")
    swift build "${options[@]}"
    cp "$(swift build "${options[@]}" --show-bin-path)/$product" "$binary"
    strip "$binary"
    size_kb=$(($(stat -f %z "$binary") / 1000))
    echo "$product: $size_kb kB, budget $budget_kb kB"
    [ "$size_kb" -le "$budget_kb" ] || failures=$((failures + 1))
}
check small-controller 7300
check interop-controller 11500
[ "$failures" -eq 0 ]
