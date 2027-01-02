#!/bin/bash
# Makes Tests/MatterTests/ClusterVectors.swift: what chip-tool sends. Runs in the SDK's container.
set -uo pipefail
# shellcheck source=Interop/network.sh
source /interop/network.sh
python3 /interop/vectors.py "$@"
