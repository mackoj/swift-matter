#!/bin/bash
# Writes the folder Generated of Matter and of MatterClusters from the Matter SDK's description of its clusters, pinned by commit and checksum.
# generate.sh --check changes nothing, and fails when what is there is not what the generator writes.
set -euo pipefail
commit=3bcdd56ba54fb88b2afb4bfef575014671df7aa7 # v1.6.1.0
checksum=2fc840c5633cd61b570b7096980e0bdfa19b810db2e0284ec3745a3f2675e701

root="$(cd "$(dirname "$0")/.." && pwd)"
source="$root/Tools/.build/controller-clusters-$commit.matter"

matches() {
    if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | grep -q "^$checksum "
}
if ! { [ -f "$source" ] && matches "$source"; }; then
    mkdir -p "$(dirname "$source")"
    url="https://raw.githubusercontent.com/project-chip/connectedhomeip/$commit"
    curl -fsSL --retry 3 --max-time 60 -o "$source" "$url/src/controller/data_model/controller-clusters.matter"
    matches "$source" || { echo "the SDK's file doesn't have the expected checksum" >&2; exit 1; }
fi

new="$(mktemp -d)"
trap 'rm -rf "${new:?}"' EXIT
swift run --package-path "$root/Tools" generate-clusters "$source" "$new"
for module in Matter MatterClusters; do
    output="$root/Sources/$module/Generated"
    if [ "${1:-}" = --check ]; then
        diff -r "$output" "$new/$module" || { echo "run Tools/generate.sh and commit what it changes" >&2; exit 1; }
    else
        mkdir -p "$output"
        rm -f "${output:?}"/*.swift
        cp "$new/$module"/*.swift "$output"
    fi
done
