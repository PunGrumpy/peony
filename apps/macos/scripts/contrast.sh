#!/usr/bin/env bash
# Prints every text colour pair's contrast, light and dark; exits 1 when one is under 4.5 to 1.
set -euo pipefail
cd "$(dirname "$0")/.."

export SDKROOT="${SDKROOT:-$(scripts/sdk.sh)}"
swift run peony-snapshots contrast
