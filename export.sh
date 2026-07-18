#!/bin/bash
# Export the data field into bin/IntervalRun.iq for the Connect IQ Store (incl. beta).
# Unlike build.sh (a single-device .prg for sideloading), this bundles every product
# in the manifest into a signed .iq package. Uses the SDK the SDK Manager marked active.
set -e
cd "$(dirname "$0")"

SDK_BIN="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")/bin"
export PATH="$SDK_BIN:$PATH"

mkdir -p bin
monkeyc -e -f monkey.jungle -o bin/IntervalRun.iq -y developer_key.der -w
echo "OK -> bin/IntervalRun.iq (upload this to the Connect IQ Store)"
