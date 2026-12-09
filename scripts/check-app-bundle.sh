#!/bin/sh
set -eu
[ "$(uname -s)" = Darwin ] || { echo 'Execute no macOS.' >&2; exit 1; }
[ "$#" -eq 1 ] || { echo 'Uso: check-app-bundle.sh /caminho/Ath10k Connectivity.app' >&2; exit 1; }
app=$1
plist="$app/Contents/Info.plist"
plist_value() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist"; }
[ "$(plist_value CFBundleIdentifier)" = 'br.com.jonasw8.Ath10k-Connectivity' ]
[ "$(plist_value CFBundleShortVersionString)" = '2.0.0' ]
[ "$(plist_value CFBundleVersion)" = '19' ]
[ "$(plist_value CFBundlePackageType)" = 'APPL' ]
[ "$(plist_value LSUIElement)" = 'true' ]
background=$(plist_value LSBackgroundOnly 2>/dev/null || true)
case "$background" in ''|false) ;; *) echo 'O bundle da GUI foi marcado como background-only.' >&2; exit 1 ;; esac
executable=$(plist_value CFBundleExecutable)
[ "$executable" = 'Ath10k Connectivity' ]
[ -x "$app/Contents/MacOS/$executable" ]
/usr/bin/lipo "$app/Contents/MacOS/$executable" -verify_arch x86_64
[ -f "$app/Contents/Resources/Assets.car" ]
[ "$(plist_value CFBundleDevelopmentRegion)" = 'en' ]
for language in en pt-BR es; do
    strings="$app/Contents/Resources/$language.lproj/Localizable.strings"
    [ -f "$strings" ]
    /usr/bin/plutil -lint "$strings" >/dev/null
done
icon=$(plist_value CFBundleIconFile)
case "$icon" in *.icns) ;; *) icon="$icon.icns" ;; esac
[ -f "$app/Contents/Resources/$icon" ]
/usr/bin/codesign --verify --strict "$app"
echo 'Ath10k Connectivity 2.0.0: bundle, executável Intel, recursos e assinatura conferidos.'
