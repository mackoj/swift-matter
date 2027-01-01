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
against chip-bridge-app bridge

# A light that restarts remembers our controller, which then resumes their session.
start_light() {
    /root/chip-lighting-app --KVS /tmp/resume --discriminator 3840 --passcode 20202021 >"$1" 2>&1 &
    light=$!
    sleep 2
}
start_light /tmp/light.log
{
    timeout 30 bash -c 'until grep -q "ready for the restart" /tmp/controller.log 2>/dev/null; do sleep 0.2; done'
    kill $light
    while kill -0 $light 2>/dev/null; do sleep 0.1; done
    start_light /tmp/light2.log
    echo $light >/tmp/light.pid
    echo
} | timeout 90 stdbuf -oL /interop/.build/linux/bin/interop-controller 34970112332 resume | tee /tmp/controller.log
result=$?
kill "$(cat /tmp/light.pid)" 2>/dev/null
if [ $result != 0 ] || ! grep -q "Sent Sigma2Resume" /tmp/light2.log; then
    cat /tmp/light.log /tmp/light2.log
    echo "controller: FAILED to resume a session"
    exit 1
fi
echo "ok resume a session after a restart"
echo "controller: PASS"
