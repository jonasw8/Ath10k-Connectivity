#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
[ "$(uname -s)" = Darwin ] || { echo 'Execute no macOS com Xcode completo.' >&2; exit 1; }
[ "$#" -eq 1 ] || { echo 'Uso: test-localization-macos.sh /caminho/Ath10k Connectivity.app' >&2; exit 1; }
app=$1
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM
xcrun swiftc -parse-as-library 'Ath10k Connectivity/Localization.swift' tests/LocalizationSmoke.swift -o "$test_dir/swift-smoke"
"$test_dir/swift-smoke" "$app"
smoke="$test_dir/Smoke.app"
mkdir -p "$smoke/Contents/MacOS" "$smoke/Contents/Resources"
cat > "$smoke/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>br.com.jonasw8.Ath10kConnectivity.LocalizationSmoke</string>
<key>CFBundleExecutable</key><string>smoke</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
</dict></plist>
PLIST
for language in en pt-BR es; do
    /usr/bin/ditto "$app/Contents/Resources/$language.lproj" "$smoke/Contents/Resources/$language.lproj"
done
xcrun clang -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    -I 'Ath10k Connectivity/Driver' tests/LocalizationSmoke.m -o "$smoke/Contents/MacOS/smoke"
for language in en pt-BR es; do
    ATH10K_APP_LANGUAGE="$language" "$smoke/Contents/MacOS/smoke" "$language"
done
