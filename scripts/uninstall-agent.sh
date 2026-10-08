#!/bin/sh
set -eu
[ "$(uname -s)" = Darwin ] || { echo 'Execute na sessão do usuário no macOS.' >&2; exit 1; }
agent_label=br.com.jonasw8.ath10k.connectivity.agent
agent_plist="$HOME/Library/LaunchAgents/$agent_label.plist"
# This removes only the application's own per-user launchd registration.
# It ends its IOUserClient session; closing the GUI alone does not do so.
/bin/launchctl bootout "gui/$(id -u)/$agent_label" 2>/dev/null || true
if [ -f "$agent_plist" ]; then
    actual_label=$(/usr/libexec/PlistBuddy -c 'Print :Label' "$agent_plist")
    [ "$actual_label" = "$agent_label" ] || { echo 'Label diferente; arquivo preservado.' >&2; exit 1; }
    rm -- "$agent_plist"
fi
echo 'Serviço de conexão encerrado e removido. Abra o aplicativo para registrá-lo novamente.'
