#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
[ "$(uname -s)" = Darwin ] || { echo 'Execute no macOS com Xcode completo.' >&2; exit 1; }
sh scripts/test-security.sh
sh scripts/test-performance-policy.sh
sh scripts/test-launch-policy-macos.sh
sh scripts/test-network-grouping.sh
sh scripts/test-network-switch.sh
sh scripts/test-active-radio.sh
sh scripts/test-status-panel-macos.sh
python3 tests/test_agent_linkage.py
python3 tests/test_localizations.py
python3 -m unittest discover -s tests -p 'test_bundle_check.py' -v
for configuration in Debug Release; do
    xcodebuild -project 'Ath10k Connectivity.xcodeproj' -scheme 'Ath10k Connectivity' \
        -configuration "$configuration" -derivedDataPath build CODE_SIGNING_ALLOWED=NO SWIFT_STRICT_CONCURRENCY=complete build
    app="build/Build/Products/$configuration/Ath10k Connectivity.app"
    /usr/bin/codesign --force --sign - "$app"
    sh scripts/check-app-bundle.sh "$app"
    sh scripts/test-localization-macos.sh "$app"
done
echo 'Build Debug/Release, assinatura ad-hoc e recursos conferidos. Execute os ensaios XPC e de hardware de VALIDATION.md.'
