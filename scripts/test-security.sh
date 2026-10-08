#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM
libs=""
if [ "$(uname -s)" != Darwin ]; then libs="-lcrypto"; fi
"${CXX:-c++}" -std=c++17 -Wall -Wextra -Werror -Wno-deprecated-declarations -fsanitize=address,undefined tests/test_security.cpp $libs -o "$test_dir/security"
ASAN_OPTIONS=detect_leaks=0 "$test_dir/security"
echo 'WPA2 security tests passed.'

"${CXX:-c++}" -std=c++17 -Wall -Wextra -Werror -fsanitize=address,undefined tests/test_scan_freshness.cpp -o "$test_dir/scan-freshness"
ASAN_OPTIONS=detect_leaks=0 "$test_dir/scan-freshness"
