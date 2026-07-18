#!/bin/bash
# Build the data field into bin/IntervalRun.prg
# Uses whichever Connect IQ SDK the SDK Manager has marked as active.
set -e
cd "$(dirname "$0")"

SDK_BIN="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")/bin"
export PATH="$SDK_BIN:$PATH"

mkdir -p bin
monkeyc -f monkey.jungle -o bin/IntervalRun.prg -y developer_key.der -d fr645m -w
echo "OK -> bin/IntervalRun.prg"
