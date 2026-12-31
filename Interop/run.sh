#!/bin/bash
# Runs swift-matter against the Matter SDK's own programs, in Linux containers:
#
#   1. chip-tool commissions and uses interop-device;
#   2. interop-controller commissions and uses chip-lighting-app;
#   3. the SDK's certification scripts test interop-device.
#
# Usage: Interop/run.sh [device|controller|certification [<test>…]]    SKIP_BUILD=1 reuses the last build.
#
# Without an argument it runs 1 and 2: the certification scripts take a quarter of an hour.
#
# Needs Apple's `container` or Docker (CONTAINER=docker). The first run downloads the SDK's
# image, about 3 GB.
set -euo pipefail

container="${CONTAINER:-container}"
swift_image="docker.io/library/swift:6.4-noble"
# The SDK's binaries at a known commit, built on the same Ubuntu as the Swift image.
sdk_image="docker.io/connectedhomeip/chip-cert-bins:267e7397b18760ec305e6453cec64a3c65c179a0"

root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/Interop/.build/linux"
mkdir -p "$build"

# shellcheck disable=SC2016  # The container expands the script.
[ "${SKIP_BUILD:-}" ] || "$container" run --rm --cpus 6 --memory 8G \
    --volume "$root:/swift-matter" --volume "$build:/build" --workdir /swift-matter/Interop \
    "$swift_image" bash -c '
        set -e
        options="--scratch-path /build --static-swift-stdlib"
        swift build $options
        mkdir -p /build/bin
        cp "$(swift build $options --show-bin-path)"/interop-{device,controller} /build/bin/'

run() {
    "$container" run --rm --cap-add NET_ADMIN --volume "$root/Interop:/interop:ro" --entrypoint /bin/bash \
        "$sdk_image" "/interop/$1.sh" "${@:2}"
}

case "${1:-all}" in
    device | controller | certification) run "$@" ;;
    all)
        run device
        run controller
        ;;
esac
