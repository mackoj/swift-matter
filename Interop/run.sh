#!/bin/bash
# Runs swift-matter against the Matter SDK's own programs, in Linux containers:
#
#   1. chip-tool commissions and uses interop-device;
#   2. interop-controller commissions and uses chip-lighting-app;
#   3. the SDK's certification scripts test interop-device.
#
# Usage: Interop/run.sh [device|controller|certification [<test>…]|vectors]    SKIP_BUILD=1 reuses the last build.
#
# Without an argument it runs 1 and 2: the certification scripts take half an hour. `vectors` writes what chip-tool sends
# for the clusters that few of these programs have, in Tests/MatterTests/ClusterVectors.swift.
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

# The image has no YAML tests: they come from the sources it was built from.
sdk_commit="b48a0d3cfe1b401f3234c77761a8fa8692777945"
sdk_sources="$root/Interop/.build/sdk"
fetch_sdk_sources() {
    [ "$(git -C "$sdk_sources" rev-parse HEAD 2>/dev/null)" = "$sdk_commit" ] &&
        ls "$sdk_sources"/src/app/tests/suites/certification/Test_TC_S_* >/dev/null 2>&1 && return
    rm -rf "$sdk_sources"
    git init --quiet "$sdk_sources"
    git -C "$sdk_sources" remote add origin https://github.com/project-chip/connectedhomeip
    git -C "$sdk_sources" sparse-checkout set --no-cone /SPECIFICATION_VERSION /scripts/tests/chipyaml/ \
        /scripts/tests/chiptest/ /src/app/zap-templates/zcl/data-model/chip/ \
        '/src/app/tests/suites/certification/Test_TC_OO_*' '/src/app/tests/suites/certification/Test_TC_LVL_*' \
        '/src/app/tests/suites/certification/Test_TC_CC_*' '/src/app/tests/suites/certification/Test_TC_S_*' \
        '/src/app/tests/suites/certification/Test_TC_I_*' \
        /src/app/tests/suites/certification/PICS.yaml /src/app/tests/suites/certification/ci-pics-values
    git -C "$sdk_sources" fetch --quiet --depth 1 --filter blob:none origin "$sdk_commit"
    git -C "$sdk_sources" checkout --quiet FETCH_HEAD
}

run() {
    "$container" run --rm --cap-add NET_ADMIN --volume "$root/Interop:/interop:ro" --entrypoint /bin/bash \
        "$sdk_image" "/interop/$1.sh" "${@:2}"
}

# The clusters of media, cameras, network gear and certificates.
vector_clusters=(
    Messages WakeOnLan Channel TargetNavigator MediaPlayback MediaInput AudioOutput KeypadInput ContentLauncher
    ApplicationLauncher ApplicationBasic AccountLogin ContentControl ContentAppObserver ZoneManagement
    CameraAvStreamManagement CameraAvSettingsUserLevelManagement WebRTCTransportProvider WebRTCTransportRequestor
    PushAvStreamTransport Chime WiFiNetworkManagement ThreadBorderRouterManagement ThreadNetworkDirectory
    EcosystemInformation CommissionerControl JointFabricDatastore JointFabricAdministrator TlsCertificateManagement
    TlsClientManagement
)
make_vectors() {
    # It also fetches the description of the clusters, in Tools/.build.
    "$root/Tools/generate.sh" --check >/dev/null
    "$container" run --rm --cpus 6 --cap-add NET_ADMIN --volume "$root/Interop:/interop:ro" \
        --volume "$root:/swift-matter" --entrypoint /bin/bash "$sdk_image" /interop/vectors.sh \
        "$(cd "$root" && echo Tools/.build/controller-clusters-*.matter | sed 's|^|/swift-matter/|')" \
        /swift-matter/Sources/MatterClusters/Generated /swift-matter/Tests/MatterTests/ClusterVectors.swift \
        "${@:-${vector_clusters[@]}}"
}

case "${1:-all}" in
    device | controller) run "$@" ;;
    vectors) make_vectors "${@:2}" ;;
    certification)
        fetch_sdk_sources
        run "$@"
        ;;
    all)
        run device
        run controller
        ;;
esac
