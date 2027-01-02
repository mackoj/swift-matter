#!/bin/bash
# Writes the folder Generated of Matter and of MatterClusters from the Matter SDK's descriptions of its clusters and device
# types, pinned by commit and checksum.
# generate.sh --check changes nothing, and fails when what is there is not what the generator writes.
set -euo pipefail
commit=3bcdd56ba54fb88b2afb4bfef575014671df7aa7 # v1.6.1.0

root="$(cd "$(dirname "$0")/.." && pwd)"
source="$root/Tools/.build/controller-clusters-$commit.matter"
devices="$root/Tools/.build/matter-devices-$commit.xml"

matches() {
    if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | grep -q "^$2 "
}
# fetch <file> <path in the SDK> <checksum>
fetch() {
    if [ -f "$1" ] && matches "$1" "$3"; then return; fi
    mkdir -p "$(dirname "$1")"
    curl -fsSL --retry 3 --max-time 60 -o "$1" "https://raw.githubusercontent.com/project-chip/connectedhomeip/$commit/$2"
    matches "$1" "$3" || { echo "the SDK's $2 doesn't have the expected checksum" >&2; exit 1; }
}
fetch "$source" src/controller/data_model/controller-clusters.matter \
    2fc840c5633cd61b570b7096980e0bdfa19b810db2e0284ec3745a3f2675e701
fetch "$devices" src/app/zap-templates/zcl/data-model/chip/matter-devices.xml \
    42d9f5badfe7de600be24fbb38f1f43fb3357f2822f2845a378d88241e677dc1

new="$(mktemp -d)"
trap 'rm -rf "${new:?}"' EXIT
swift run --package-path "$root/Tools" generate-clusters "$source" "$devices" "$new"
for module in Matter MatterClusters MatterTesting; do
    output="$root/Sources/$module/Generated"
    if [ "${1:-}" = --check ]; then
        diff -r "$output" "$new/$module" || { echo "run Tools/generate.sh and commit what it changes" >&2; exit 1; }
    else
        mkdir -p "$output"
        rm -f "${output:?}"/*.swift
        cp "$new/$module"/*.swift "$output"
    fi
done
