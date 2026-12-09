#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM
"${CXX:-c++}" -std=c++17 -Wall -Wextra -Werror -fsanitize=address,undefined \
    tests/test_polling_policy.cpp -o "$test_dir/polling"
ASAN_OPTIONS=detect_leaks=0 "$test_dir/polling"
# This executes the production Swift cache, rather than a rewritten model of it.
if command -v swiftc >/dev/null 2>&1; then
    swiftc -swift-version 5 -strict-concurrency=complete \
        'Ath10k Connectivity/AgentPeerTrust.swift' tests/test_peer_trust.swift \
        -o "$test_dir/peer-trust"
    "$test_dir/peer-trust"
elif [ "$(uname -s)" = Darwin ]; then
    echo 'swiftc is required for the peer-trust regression.' >&2
    exit 1
else
    echo 'SKIP: Swift compiler unavailable; peer-trust execution requires Swift/macOS.'
fi
