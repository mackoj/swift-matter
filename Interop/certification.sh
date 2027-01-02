#!/bin/bash
# Runs the SDK's certification tests against interop-device: the scripts src/python_testing/TC_*.py, and Test_TC_*.yaml,
# which chip-tool plays. Each has a device fresh from the factory. Runs in the SDK's container.
#
# Usage: certification.sh [<test>…]    LOGS=<directory> keeps the logs.
set -uo pipefail
# shellcheck source=Interop/network.sh
source /interop/network.sh

wanted=("$@")
logs="${LOGS:-$(mktemp -d)}"
commissioning=(--commissioning-method on-network --qr-code MT:Y.K90AFN00KA0648G00)
failed=()
count=0
# Tells the scripts that no one is there to press a button or wait an hour, as in the SDK's own continuous integration.
unattended=/tmp/unattended.pics
echo "PICS_SDK_CI_ONLY=1" >$unattended
# Declares what is optional: the Leave event.
declared=/tmp/declared.pics
echo "BINFO.S.E02=1" >$declared
# The same for the YAML tests, which declare everything unless told otherwise. The device has no OnOffTransitionTime,
# OnTransitionTime, OffTransitionTime or DefaultMoveRate, and can turn on. Its colors have no 16-bit hue and no loops.
# It has no Groupcast.
sdk=/interop/.build/sdk
yaml_declared=/tmp/yaml.pics
sed -E "s/^(LVL\.S\.A001[0234]|OO\.S\.F02|GC\.S|CC\.S\.(F0[12]|A400[02-6]|C4[0-4]\.Rsp))=1/\1=0/" \
    $sdk/src/app/tests/suites/certification/ci-pics-values >$yaml_declared

# Runs a script on a device that it commissions first: run <test> [<option>…]
run() { run_uncommissioned "$1" "${commissioning[@]}" "${@:2}"; }

# Runs a script on a new device: run_uncommissioned <test> [<option>…]
run_uncommissioned() {
    local test="$1"
    attempt "$test" timeout 600 python3 "$scripts/$test.py" --paa-trust-store-path /interop/certificates \
        --storage-path controller.json --logs-path logs "${@:2}"
}

# Plays a YAML test on the light of endpoint 1: run_yaml <test>
run_yaml() { attempt "$1" play "$1"; }

play() {
    export TMPDIR="$PWD"
    /root/chip-tool pairing code 0x12344321 34970112332 &&
        cd $sdk && timeout 600 python3 -B scripts/tests/chipyaml/chiptool.py tests "$1" \
        --server_path /root/chip-tool --PICS $yaml_declared
}

# Runs a command in a directory of its own, beside a new device: attempt <test> <command>…
attempt() {
    local test="$1" log work device start result
    [[ ${#wanted[@]} -eq 0 || " ${wanted[*]} " == *" $test "* ]] || return 0
    count=$((count + 1))
    log="$logs/$test.$count"
    work="$(mktemp -d)"
    start=$SECONDS
    stdbuf -oL /interop/.build/linux/bin/interop-device "$work/state" ${device_options:+"$device_options"} \
        >"$log.device.log" 2>&1 &
    device=$!
    until grep -qs ready "$log.device.log" || ! kill -0 $device 2>/dev/null; do sleep 0.1; done
    if (cd "$work" && "${@:2}") >"$log.log" 2>&1; then
        result=PASS
    else
        result=FAIL
    fi
    # The device must outlive the test, and stop cleanly.
    kill $device 2>/dev/null
    wait $device || result=CRASH
    echo "$result $test ($((SECONDS - start)) s)"
    [ $result = PASS ] && return
    failed+=("$test")
    sed 's/\x1b\[[0-9;]*m//g' "$log.log" | grep -A 12 -E 'failed for the following reason|Error at step|Test Failure' |
        head -n 20
}

scripts=/root/python_testing/scripts/sdk

# TESTS

# Access control. Left out:
#   TC_ACL_2_11: access restrictions, an optional feature.
run TC_AccessChecker
run TC_ACE_1_2
run TC_ACE_1_3
run TC_ACE_1_4 --endpoint 1 --int-arg PIXIT.ACE.APPENDPOINT:1 --int-arg PIXIT.ACE.APPDEVTYPEID:0x010d \
    --string-arg PIXIT.ACE.APPCLUSTER:OnOff --string-arg PIXIT.ACE.APPATTRIBUTE:OnOff
run TC_ACE_1_5
run TC_ACE_1_6 --endpoint 1
run TC_ACL_2_2
run TC_ACL_2_3 --endpoint 0
run TC_ACL_2_4
run TC_ACL_2_5 --endpoint 0
run TC_ACL_2_6 --endpoint 0
run TC_ACL_2_7 --endpoint 0
run TC_ACL_2_8 --endpoint 0
run TC_ACL_2_9 --endpoint 0
run TC_ACL_2_10

# Basic information. Left out:
#   TC_BINFO_3_2: ConfigurationVersion, which is newer than the version of the specification the device follows.
run TC_BINFO_2_1 --endpoint 0
run TC_BINFO_2_2 --endpoint 0 --PICS $declared
run TC_BINFO_3_1 --endpoint 0

# Commissioning windows.
run TC_CADMIN_1_3_4 --endpoint 0 --timeout 300
run TC_CADMIN_1_5
run TC_CADMIN_1_9
run TC_CADMIN_1_10
run TC_CADMIN_1_11
run TC_CADMIN_1_15
run TC_CADMIN_1_19
run TC_CADMIN_1_22
run TC_CADMIN_1_25

# General commissioning. Left out:
#   TC_CGEN_2_5, TC_CGEN_2_7, TC_CGEN_2_8, TC_CGEN_2_9, TC_CGEN_2_11: terms and conditions, an optional feature.
run TC_CGEN_2_1
run TC_CGEN_2_2 --PICS $unattended --int-arg PIXIT.CGEN.FailsafeExpiryLengthSeconds:1
run TC_CGEN_2_4
run TC_CGEN_2_6
run TC_CGEN_2_10
run TC_CNET_1_4

# Attestation, with the SDK's test identity. Left out:
#   TC_DA_1_1: a factory reset by hand.
#   TC_DA_1_9: a commissioner.
#   TC_DA_1_10 to TC_DA_1_13: post-quantum attestation, which is newer.
#   TC_DefaultWarnings: refuses the test vendor's identity.
run TC_DA_1_2 --PICS $unattended
run TC_DA_1_5
run TC_DA_1_7 --bool-arg allow_sdk_dac:true

# Discovery and setup codes. Left out:
#   TC_DD_1_5: NFC.
#   TC_DD_1_11: a commissioner.
#   TC_SC_4_6, TC_SC_4_7: discovery of commissioners, an optional feature.
#   TC_SC_7_1: refuses the default discriminator.
#   TC_SC_TC_*: Thread.
run_uncommissioned TC_DD_1_16_17 --tests test_TC_DD_1_16 --qr-code MT:Y.K90AFN00KA0648G00
run_uncommissioned TC_DD_1_16_17 --tests test_TC_DD_1_17 --manual-code 34970112332
run TC_SC_4_1
run TC_SC_4_3

# The data model, on every endpoint that the library offers. Left out:
#   TC_TestAttrAvail: tests the test framework.
device_options=every-endpoint
run TC_DeviceBasicComposition --tests test_TC_DESC_2_1 test_TC_DESC_2_2 test_TC_DT_1_1 test_TC_IDM_11_1 \
    test_TC_IDM_12_1 test_TC_IDM_10_1 test_TC_PS_3_1 test_TC_SM_1_1 test_TC_SM_1_2
run TC_DeviceConformance \
    --tests test_TC_DESC_2_3 test_TC_IDM_10_2 test_TC_IDM_10_3 test_TC_IDM_10_5 test_TC_IDM_10_6 test_TC_IDM_14_1
device_options=

# Diagnostics.
run TC_DGGEN_2_4
run TC_DGGEN_2_5 --endpoint 0
run TC_DGGEN_3_2

# The interaction model. Left out:
#   TC_IDM_1_5: delayed reports, which are newer.
#   TC_IDM_10_7: NFC.
run TC_IDM_1_2
run TC_IDM_1_4
run TC_IDM_2_2
run TC_IDM_2_3
run TC_IDM_3_2
run TC_IDM_4_2
run TC_IDM_4_3
run TC_IDM_5_2
run TC_IDM_9_1

# Operational credentials. Left out: TC_OPCREDS_3_9: post-quantum.
run TC_OPCREDS_3_1
run TC_OPCREDS_3_2
run TC_OPCREDS_3_4
run TC_OPCREDS_3_5
run TC_OPCREDS_3_8 --endpoint 0

# Sessions. Left out:
#   TC_SC_3_5: a commissioner.
run TC_SC_3_1
run TC_SC_3_2
run TC_SC_3_4
run TC_SC_3_6
run TC_SC_5_1
run TC_SC_5_2

# The clusters of the endpoints. Left out:
#   TC_CC_6_5: someone who restarts the device, which ColorTests.swift does instead.
#   Test_TC_CC_7_*, Test_TC_CC_9_*: a 16-bit hue and color loops, optional features.
#   Test_TC_CC_*_Simulated: a controller.
#   Test_TC_OO_2_4: someone who restarts the device, which LightTests.swift does instead.
#   Test_TC_S_2_2: the same, which SceneTests.swift does instead. The other steps pass.
#   Test_TC_OO_2_6: a light that stays off at first, an optional feature.
#   Test_TC_OO_3_2_Simulated: a controller.
run TC_CC_2_1 --endpoint 1
run TC_CC_2_2 --endpoint 1
run_yaml Test_TC_CC_3_1
run_yaml Test_TC_CC_3_2
run_yaml Test_TC_CC_3_3
run_yaml Test_TC_CC_4_1
run_yaml Test_TC_CC_4_2
run_yaml Test_TC_CC_4_3
run_yaml Test_TC_CC_4_4
run_yaml Test_TC_CC_5_1
run_yaml Test_TC_CC_5_2
run_yaml Test_TC_CC_5_3
run_yaml Test_TC_CC_6_1
run_yaml Test_TC_CC_6_2
run_yaml Test_TC_CC_6_3
run_yaml Test_TC_CC_8_1
run TC_G_2_2 --endpoint 1
run TC_GC_2_1 --endpoint 0
run TC_I_2_4 --endpoint 1
run TC_LVL_2_3 --endpoint 1
run TC_LVL_9_1 --endpoint 1
run TC_OO_2_7 --endpoint 1
run TC_OO_2_8 --endpoint 1
run TC_CC_10_1 --endpoint 1
run TC_S_2_3 --endpoint 1
run TC_S_2_5 --endpoint 1
run TC_S_2_6 --endpoint 1
run_yaml Test_TC_S_2_1
run_yaml Test_TC_S_2_4
run_yaml Test_TC_S_3_1
run_yaml Test_TC_I_2_1
run_yaml Test_TC_I_2_2
run_yaml Test_TC_I_2_3
run_yaml Test_TC_LVL_2_1
run_yaml Test_TC_LVL_2_2
run_yaml Test_TC_LVL_3_1
run_yaml Test_TC_LVL_4_1
run_yaml Test_TC_LVL_5_1
run_yaml Test_TC_LVL_6_1
run_yaml Test_TC_LVL_7_1
run_yaml Test_TC_LVL_8_1
run_yaml Test_TC_OO_2_1
run_yaml Test_TC_OO_2_2
run_yaml Test_TC_OO_2_3
run TC_TMP_2_1 --endpoint 2

[ $count -gt 0 ] || { echo "no such test: ${wanted[*]}" && exit 1; }
echo "$((count - ${#failed[@]})) of $count passed"
[ ${#failed[@]} -eq 0 ] || { echo "failed: ${failed[*]}" && exit 1; }
