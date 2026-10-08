#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
executable='build/Build/Products/Debug/Ath10k Connectivity.app/Contents/MacOS/Ath10k Connectivity'
if [ ! -x "$executable" ]; then
    echo 'Compile primeiro: ./scripts/build-app.sh' >&2
    exit 1
fi
exec open "build/Build/Products/Debug/Ath10k Connectivity.app"
