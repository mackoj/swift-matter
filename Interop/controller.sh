#!/bin/bash
# interop-controller against the SDK's example lights. Runs in the SDK's container.
set -uo pipefail
# shellcheck source=Interop/network.sh
source /interop/network.sh

# against <light> [<mode> [<option of the light>…]]
against() {
    local app="$1" light result=0
    # The television stops when its input does.
    "/root/$app" "${@:3}" --KVS "/tmp/$app" --discriminator 3840 --passcode 20202021 \
        < <(sleep 90) >/tmp/light.log 2>&1 &
    light=$!
    sleep 2
    timeout 90 stdbuf -oL /interop/.build/linux/bin/interop-controller 34970112332 ${2:+"$2"} || result=1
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
against chip-all-clusters-app clusters
against chip-lock-app lock
against chip-air-purifier-app home
against chip-microwave-oven-app home
against chip-rvc-app home
against closure-app closure
against all-devices-app sensor --device ambient-context-sensor:1
against chip-evse-app car
against matter-water-heater-app water
against chip-energy-gateway-app grid
against chip-tv-app television
against chip-camera-app camera
against matter-network-manager-app router
against jfa-app administrator
against fabric-bridge-app aggregator
cat >/tmp/software.json <<'JSON'
{"deviceSoftwareVersionModel": [{
    "vendorId": 65521, "productId": 32768, "softwareVersion": 2, "softwareVersionString": "2.0", "cDVersionNumber": 1,
    "softwareVersionValid": true, "minApplicableSoftwareVersion": 0, "maxApplicableSoftwareVersion": 1,
    "otaURL": "/tmp/software.ota"
}]}
JSON
# It checks that the file says the same: a magic number, the sizes of the file and of the header, the header (core
# specification, section 11.21), with a digest of zeros that it doesn't look at, and a byte of software.
{
    printf '\x1e\xf1\xee\x1b\x53\0\0\0\0\0\0\0\x42\0\0\0\x15\x25\0\xf1\xff\x25\x01\0\x80\x24\x02\x02\x2c\x03\x032.0'
    printf '\x24\x04\x01\x24\x05\0\x24\x06\x01\x24\x08\x01\x30\x09\x20'
    head -c 32 /dev/zero
    printf '\x18!'
} >/tmp/software.ota
against chip-ota-provider-app provider --otaImageList /tmp/software.json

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
