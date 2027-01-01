#!/bin/bash
# interop-controller against the SDK's example lights. Runs in the SDK's container.
set -uo pipefail
# shellcheck source=Interop/network.sh
source /interop/network.sh

# against <light> [<option>…]
against() {
    local app="$1" light result=0
    "/root/$app" --KVS "/tmp/$app" --discriminator 3840 --passcode 20202021 >/tmp/light.log 2>&1 &
    light=$!
    sleep 2
    timeout 90 stdbuf -oL /interop/.build/linux/bin/interop-controller 34970112332 "${@:2}" || result=1
    kill $light 2>/dev/null
    wait $light 2>/dev/null
    [ $result = 0 ] && return
    echo "--- $app"
    cat /tmp/light.log
    echo "controller: FAILED"
    exit 1
}

against chip-lighting-app
# The one above is grouped with Groupcast, which is newer than the Groups cluster.
against chip-all-clusters-minimal-app groups
echo "controller: PASS"
