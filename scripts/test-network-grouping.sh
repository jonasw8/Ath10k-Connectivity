#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
    [ "$(uname -s)" != Darwin ] || { echo 'Swift compiler required.' >&2; exit 1; }
    echo 'SKIP: production Swift grouping test requires a Swift compiler.'
    exit 0
fi
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM
swiftc -swift-version 5 -strict-concurrency=complete \
    'Ath10k Connectivity/Localization.swift' 'Ath10k Connectivity/AgentCommand.swift' 'Ath10k Connectivity/WiFiNetwork.swift' \
    'Ath10k Connectivity/SavedNetworks.swift' 'Ath10k Connectivity/NetworkGrouping.swift' \
    tests/test_network_grouping.swift -o "$test_dir/grouping"
"$test_dir/grouping"
