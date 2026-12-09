#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
[ "$(uname -s)" = Darwin ] || { echo 'SKIP: launch Apple Event tests require macOS and Xcode.'; exit 0; }
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM
xcrun swiftc -swift-version 5 -strict-concurrency=complete \
    'Ath10k Connectivity/AppLaunchPolicy.swift' tests/test_launch_policy.swift \
    -o "$test_dir/launch-policy"
"$test_dir/launch-policy"
