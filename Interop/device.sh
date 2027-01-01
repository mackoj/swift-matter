#!/bin/bash
# chip-tool against interop-device. Runs in the SDK's container.
set -uo pipefail
# shellcheck source=Interop/network.sh
source /interop/network.sh

state=/tmp/state
stdbuf -oL /interop/.build/linux/bin/interop-device "$state" >/tmp/device.log 2>&1 &
device=$!
trap 'kill $device 2>/dev/null' EXIT
sleep 2

failures=0
# check <what> <text expected in the output> <chip-tool arguments…>
check() {
    local name="$1" expected="$2"
    shift 2
    timeout 40 /root/chip-tool "$@" >/tmp/tool.log 2>&1
    if grep -qE -- "$expected" /tmp/tool.log; then
        echo "ok $name"
    else
        echo "FAILED $name: chip-tool $*"
        grep -vE 'Shutting|Shutdown|shutdown|Known Good|NVS|Wrote' /tmp/tool.log | tail -40
        failures=$((failures + 1))
    fi
}

check "discover" "Discriminator: +3840" discover commissionables --discover-once true
check "commission" "commissioning completed with success" pairing code 1 "$(sed -n 's/^ready //p' /tmp/device.log)"
if [ "$failures" -gt 0 ]; then
    cat /tmp/device.log
    echo "device: FAILED, the rest needs a commissioned device"
    exit 1
fi
check "command" "status=0x0|Status=0x0" onoff on 1 1
check "read" "OnOff: TRUE" onoff read on-off 1 1
check "level" "Status=0x0" levelcontrol move-to-level-with-on-off 77 0 0 0 1 1
check "read level" "CurrentLevel: 77" levelcontrol read current-level 1 1
check "sensor" "MeasuredValue: 20" temperaturemeasurement read measured-value 1 2
check "descriptor" "PartsList: 2 entries" descriptor read parts-list 1 0
check "wildcard" "ClusterRevision" any read-by-id 0xFFFFFFFF 0xFFFFFFFF 1 0xFFFF
check "write" "status=0x0|Status=0x0|SUCCESS|Success" basicinformation write node-label Swift 1 0
check "read back" "NodeLabel: Swift" basicinformation read node-label 1 0
check "event" "SoftwareVersion: 1" basicinformation read-event start-up 1 0
check "wildcard event" "BootReason" any read-event-by-id 0xFFFFFFFF 0xFFFFFFFF 1 0xFFFF
check "event refusal" "UNSUPPORTED_EVENT|0xc7" any read-event-by-id 0x0028 0x0009 1 0
check "refusal" "UNSUPPORTED_ENDPOINT|0x7f" onoff on 1 9
check "open a window" "Manual pairing code" pairing open-commissioning-window 1 1 200 1000 3841

# Another commissioner, with its own fabric, joins with that code.
code="$(sed -nE 's/.*Manual pairing code: \[([0-9]+)\].*/\1/p' /tmp/tool.log | head -1)"
check "second fabric" "commissioning completed with success" pairing code 2 "$code" --commissioner-name beta
check "fabrics" "CommissionedFabrics: 2" operationalcredentials read commissioned-fabrics 2 0 --commissioner-name beta

# The device keeps its place after a restart.
kill $device
wait $device 2>/dev/null
stdbuf -oL /interop/.build/linux/bin/interop-device "$state" >>/tmp/device.log 2>&1 &
device=$!
sleep 2
check "after a restart" "NodeLabel: Swift" basicinformation read node-label 1 0
check "light after a restart" "OnOff: TRUE" onoff read on-off 1 1
check "leave" "success|Success|SUCCESS" pairing unpair 1

if [ "$failures" -gt 0 ]; then
    echo "--- device"
    tail -20 /tmp/device.log
    echo "device: $failures FAILED"
    exit 1
fi
echo "device: PASS"
