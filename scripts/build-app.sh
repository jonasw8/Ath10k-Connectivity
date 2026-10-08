#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
[ "$(uname -s)" = Darwin ] || { echo 'Execute no macOS com Xcode completo.' >&2; exit 1; }
xcodebuild -project 'Ath10k Connectivity.xcodeproj' -scheme 'Ath10k Connectivity' -configuration Debug -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
codesign --force --sign - 'build/Build/Products/Debug/Ath10k Connectivity.app'
sh scripts/check-app-bundle.sh 'build/Build/Products/Debug/Ath10k Connectivity.app'
