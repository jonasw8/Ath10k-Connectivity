#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
    [ "$(uname -s)" != Darwin ] || { echo 'Swift compiler required.' >&2; exit 1; }
    echo 'SKIP: production network-switch Swift tests require a Swift compiler.'
    exit 0
fi
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM
swiftc -swift-version 5 -strict-concurrency=complete \
    'Ath10k Connectivity/Localization.swift' 'Ath10k Connectivity/WiFiNetwork.swift' \
    'Ath10k Connectivity/NetworkSwitchPolicy.swift' tests/test_network_switch.swift \
    -o "$test_dir/network-switch"
"$test_dir/network-switch"
