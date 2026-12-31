#!/bin/bash
# interop-controller against the SDK's example light. Runs in the SDK's container.
set -uo pipefail
# shellcheck source=Interop/network.sh
source /interop/network.sh

/root/chip-lighting-app --KVS /tmp/kvs --discriminator 3840 --passcode 20202021 >/tmp/light.log 2>&1 &
light=$!
trap 'kill $light 2>/dev/null' EXIT
sleep 2
if ! timeout 90 stdbuf -oL /interop/.build/linux/bin/interop-controller 34970112332; then
    echo "--- light"
    cat /tmp/light.log
    echo "controller: FAILED"
    exit 1
fi
echo "controller: PASS"
