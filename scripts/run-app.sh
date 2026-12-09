#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
[ "$#" -le 1 ] || { echo 'Uso: run-app.sh [Debug|Release]' >&2; exit 1; }
configuration=${1:-Release}
case "$configuration" in Debug|Release) ;; *) echo 'Use Debug ou Release.' >&2; exit 1 ;; esac
app="build/Build/Products/$configuration/Ath10k Connectivity.app"
executable="$app/Contents/MacOS/Ath10k Connectivity"
if [ ! -x "$executable" ]; then
    echo 'Compile primeiro: ./scripts/build-app.sh' >&2
    exit 1
fi
exec open "$app"
