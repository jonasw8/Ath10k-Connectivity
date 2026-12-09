# Ath10k Connectivity 2.0.0 — build 19

## Português brasileiro

A versão 2.0.0 reúne as melhorias desenvolvidas após a 1.0.0. Ela mantém o código funcional da 1.1.4, que recebeu retorno positivo em uso real, com atualização de versão/build, verificações de metadados e documentação.

Mudanças desde a 1.0.0:

- Painel inspirado no Wi-Fi do macOS, com ícone Wi-Fi + 10K, redes conhecidas, outras redes recolhíveis e janelas próprias para senha, detalhes, preferências e diagnóstico.
- Agrupamento por bytes do SSID e segurança, mantendo a escolha individual de banda/BSSID nos detalhes. A rede conectada mostra a banda, HT/VHT e largura informados pelo driver.
- Troca de rede em um clique. O agente valida a senha, encerra a sessão anterior e aguarda sua liberação antes de iniciar a nova conexão. Uma busca válida é reutilizada; uma nova busca é feita quando necessária. Cancelamento, pausa de Wi-Fi e repouso descartam pedidos pendentes.
- Painel com altura intrínseca e conteúdo preso ao topo, para acompanhar a lista e o controle Wi-Fi sem manter uma altura anterior. Atualizações de layout não abrem um painel fechado.
- Inicialização automática com a interface fechada; abertura pelo Finder e pelo ícone da barra de menus. O agente usa seu caminho de execução sem criar uma aplicação gráfica.
- Menos atualizações repetidas da interface, política de consultas conforme o estado da conexão e cache de autenticação XPC com nova validação antes de comandos. Não há medição de ganho de CPU ou bateria no equipamento afetado.
- Sobre com Jonas Wander e github.com/jonasw8; mensagens em português brasileiro, inglês e espanhol; importações explícitas de CoreGraphics.
- Scripts de build, instalação e verificação atualizados, com preferência por Release e testes de versão, recursos, arquitetura e argumentos do lipo.

O projeto usa 2.0.0/build 19 em Debug e Release. O teste de localização cobre 188 chaves nos três idiomas. Os sete cenários simulados do verificador de bundle e a sintaxe dos scripts passaram nesta promoção. Os arquivos de execução são idênticos aos da 1.1.4; não foram alteradas a kext nem a lógica funcional do app nesta promoção de versão.

O pacote contém fontes. A compilação do novo número de versão no Xcode ainda precisa ser executada no Mac. O retorno positivo da 1.1.4 é um relato do usuário e não substitui uma matriz completa de testes em hardware.

Consulte CHANGED-FILES-1.0.0-to-2.0.0.txt para todos os arquivos alterados/adicionados. O ZIP de atualização contém esses arquivos nos caminhos relativos do projeto. A sobreposição dele ao pacote original da 1.0.0 foi conferida por conteúdo e permissões de execução. Não há arquivos removidos.

## English release notes

Version 2.0.0 collects the improvements since 1.0.0 and retains the functional code of 1.1.4, which received positive feedback from a user in real use.

- macOS-style Wi-Fi panel with a Wi-Fi + 10K menu bar item, known networks, collapsible other networks and separate settings/details windows.
- Network grouping by raw SSID and security, while keeping individual BSSID/band selection. Connected network details show driver-reported band, HT/VHT and channel width.
- One-click network switching with password validation, asynchronous teardown, current target resolution and scan reuse when valid. A single adapter still ends its previous association before connecting to the next AP.
- Intrinsic panel sizing with top-pinned content, including Wi-Fi pause/resume and hidden updates after sleep.
- Silent automatic login, Finder reopening, a headless agent, reduced repeated GUI updates and state-dependent polling. XPC peer authentication remains enforced; no battery or CPU improvement percentage is claimed.
- Jonas Wander/GitHub credits, three languages, explicit CoreGraphics imports and updated build/install/bundle checks.

Debug and Release now use version 2.0.0/build 19. This promotion changes version metadata, checks and documentation; functional sources match 1.1.4. Localization, seven simulated bundle-checker scenarios and shell syntax passed. A native Xcode build of 2.0.0 remains pending on a Mac. The kext and its protocol are not changed by this version promotion.

Suggested commit:

    Release Ath10k Connectivity 2.0.0
