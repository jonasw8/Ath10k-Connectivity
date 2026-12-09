#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
[ "$(uname -s)" = Darwin ] || { echo 'Execute no macOS com Xcode completo.' >&2; exit 1; }
[ "$#" -le 1 ] || { echo 'Uso: build-app.sh [Debug|Release]' >&2; exit 1; }
configuration=${1:-Release}
case "$configuration" in Debug|Release) ;; *) echo 'Use Debug ou Release.' >&2; exit 1 ;; esac
xcodebuild -project 'Ath10k Connectivity.xcodeproj' -scheme 'Ath10k Connectivity' -configuration "$configuration" -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
app="build/Build/Products/$configuration/Ath10k Connectivity.app"
codesign --force --sign - "$app"
sh scripts/check-app-bundle.sh "$app"
