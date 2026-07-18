#!/bin/bash
# Build, then load the app into the Connect IQ simulator.
set -e
cd "$(dirname "$0")"

SDK_BIN="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")/bin"
export PATH="$SDK_BIN:$PATH"

./build.sh

# Start the simulator if it isn't already running.
if ! pgrep -if "connectiq\|simulator" >/dev/null 2>&1; then
  connectiq &
  sleep 4
fi

# monkeydo on macOS chokes on a path in the .prg argument -> run from bin/.
cd bin
monkeydo IntervalRun.prg fr645m
