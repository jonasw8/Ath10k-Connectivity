#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ "$(uname -s)" != Darwin ]; then
    echo 'SKIP: status-panel integration needs AppKit/SwiftUI on macOS.'
    exit 0
fi
if [ "${ATH10K_RUN_UI_TESTS:-0}" != 1 ]; then
    echo 'SKIP: run ATH10K_RUN_UI_TESTS=1 sh scripts/test-status-panel-macos.sh from a graphical session; this opens/closes a test panel.'
    exit 0
fi
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM
swiftc -swift-version 5 -strict-concurrency=complete \
    'Ath10k Connectivity/Localization.swift' 'Ath10k Connectivity/PanelSizePolicy.swift' \
    'Ath10k Connectivity/StatusPanelController.swift' tests/test_status_panel.swift \
    -o "$test_dir/status-panel"
"$test_dir/status-panel"
