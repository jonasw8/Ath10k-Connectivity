#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
[ "$(uname -s)" = Darwin ] || { echo 'Execute na sessão do usuário no macOS.' >&2; exit 1; }
[ "$(id -u)" -ne 0 ] || { echo 'Execute sem sudo na sessão do usuário.' >&2; exit 1; }
[ "$#" -le 1 ] || { echo 'Uso: install-app.sh [Debug|Release]' >&2; exit 1; }
configuration=${1:-Release}
case "$configuration" in Debug|Release) ;; *) echo 'Use Debug ou Release.' >&2; exit 1 ;; esac
app="build/Build/Products/$configuration/Ath10k Connectivity.app"
[ -d "$app" ] || { echo 'Compile primeiro: ./scripts/build-app.sh' >&2; exit 1; }
sh scripts/check-app-bundle.sh "$app"
destination='/Applications/Ath10k Connectivity.app'
[ -w /Applications ] || { echo 'Sem permissão de escrita em /Applications. Copie o app pelo Finder conforme README.md.' >&2; exit 1; }
if [ -e "$destination" ] && [ ! -w "$destination" ]; then
    echo 'O app existente não permite substituição. Use o Finder conforme README.md.' >&2
    exit 1
fi
# Closing the main window leaves the GUI running. Require its Quit command so
# it cannot recreate the old launchd job during replacement.
for process_id in $(/usr/bin/pgrep -u "$(id -u)" -f '/Contents/MacOS/Ath10k Connectivity' || true); do
    process_arguments=$(/bin/ps -ww -p "$process_id" -o command= || true)
    case "$process_arguments" in *' --agent'*) ;; '') ;; *)
        echo 'Use Sair do Ath10k Connectivity no menu antes de instalar; fechar a janela não encerra a GUI.' >&2
        exit 1 ;;
    esac
done
install_stage=$(mktemp -d '/Applications/.Ath10kConnectivity.XXXXXX')
cleanup() {
    if [ ! -e "$destination" ] && [ -d "$install_stage/previous.app" ]; then
        if ! mv "$install_stage/previous.app" "$destination"; then
            echo "Falha ao restaurar; versão anterior preservada em $install_stage/previous.app." >&2
            return
        fi
    fi
    rm -rf "$install_stage"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
/usr/bin/ditto "$app" "$install_stage/new.app"
sh scripts/check-app-bundle.sh "$install_stage/new.app"
agent_target="gui/$(id -u)/br.com.jonasw8.ath10k.connectivity.agent"
echo 'Atualizando o app: o serviço antigo será encerrado e a conexão Wi-Fi será reiniciada.'
/bin/launchctl bootout "$agent_target" 2>/dev/null || true
if /bin/launchctl print "$agent_target" >/dev/null 2>&1; then
    echo 'Não foi possível encerrar o serviço antigo; app instalado preservado.' >&2
    exit 1
fi
if [ -e "$destination" ]; then mv "$destination" "$install_stage/previous.app"; fi
if ! mv "$install_stage/new.app" "$destination"; then
    if [ -d "$install_stage/previous.app" ]; then mv "$install_stage/previous.app" "$destination"; fi
    echo 'Falha ao instalar o novo app; versão anterior restaurada.' >&2
    exit 1
fi
/usr/bin/open "$destination"
echo 'App instalado e aberto por Launch Services. Nas próximas aberturas, use dois cliques no Finder.'
