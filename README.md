# Ath10k Connectivity 2.0.0

[English](README.en.md)

A versão 2.0.0 reúne as melhorias posteriores à 1.0.0 e mantém o comportamento da 1.1.4, que recebeu retorno positivo em uso real. Esta promoção de versão altera metadados e documentação; não acrescenta mudanças funcionais à 1.1.4.

Aplicativo para redes abertas e WPA2-Personal/AES com Ath10kMac. A versão **2.0.0, build 19**, oferece **português brasileiro, inglês e espanhol** na janela, barra de menus, preferências, confirmações, mensagens de conexão, Keychain e diagnóstico. O idioma segue a preferência do aplicativo no macOS; inglês é o fallback.

Esta versão apresenta um painel compacto inspirado no Wi-Fi do macOS, com **ícone Wi-Fi + 10K** na barra de menus, redes conhecidas em destaque e outras redes recolhíveis. Senha, escolha de banda/BSSID, redes salvas, preferências e diagnóstico abrem em janelas próprias. Redes com os mesmos bytes de SSID e segurança compatível compartilham uma linha; todos os pontos de acesso continuam disponíveis nos detalhes.

A chave Wi-Fi solicita a desconexão e pausa buscas e novas conexões do app. **Ela não desliga fisicamente o rádio**, pois essa operação não existe no protocolo atual da kext. O agente preserva o estado ao fechar a GUI e reiniciar. O protocolo do [Ath10kMac](https://github.com/jonasw8/Ath10kMac), o Keychain, os identificadores dos perfis e o início silencioso são preservados. Consulte [RELEASE-2.0.0.md](RELEASE-2.0.0.md).

Na rede conectada, o painel agora mostra a banda ativa, o modo HT/VHT publicado pela kext e a largura negociada: por exemplo, **2,4 GHz · HT40 · 40 MHz** ou **5 GHz · VHT80 · 80 MHz**. Se o modo não estiver disponível, a interface exibe somente os dados conhecidos. O Sobre inclui **Jonas Wander** e o link **github.com/jonasw8**.

A abertura manual e o Finder apresentam o painel ancorado no ícone. Foi removida a janela transparente separada que podia aparecer como uma barra vazia. O início automático mantém o painel fechado.

A revisão 2.0.0 usa a altura intrínseca do conteúdo SwiftUI e mantém o conteúdo preso ao topo de um contêiner separado. O painel acompanha as mudanças ao pausar/ativar o Wi-Fi e atualizar as redes, sem centralizar o cabeçalho em uma altura antiga. Atualizações de layout não abrem um painel fechado. A compilação e a confirmação visual ainda precisam ser feitas no Mac.

Para trocar de rede, clique em outra rede no painel. Se a senha não estiver salva, informe-a nos detalhes antes de iniciar a troca; a rede atual permanece conectada durante esse preenchimento. O agente encerra a sessão anterior, aguarda sua liberação e inicia a nova conexão. Reutiliza uma busca válida; faz outra quando necessário. Uma única placa ainda precisa terminar uma associação para iniciar a seguinte: não há promessa de continuidade da Internet. Cancelar, pausar Wi-Fi, repouso, recuperação e encerramento descartam a troca pendente. A recuperação normal do repouso continua no caminho existente.

## Compilar e instalar

Requer macOS 13+, Intel x86_64, Python 3 e Xcode completo compatível com grupos sincronizados (`objectVersion = 77`). Este pacote contém fontes; não inclui um novo `.app` compilado.

```sh
./scripts/validate-macos.sh
./scripts/build-app.sh
```

A validação compila Debug/Release, verifica versão, assinatura, arquitetura e as três tabelas dentro do produto e executa os testes nativos de localização Swift/Objective-C. O build produz o aplicativo **Release** com assinatura ad-hoc. Para depuração, use `./scripts/build-app.sh Debug` e instale com `./scripts/install-app.sh Debug`.

Encerre a GUI antiga com **Sair do Ath10k Connectivity** antes de atualizar:

```sh
./scripts/install-app.sh
```

O instalador copia para `/Applications`, encerra o serviço antigo e abre o novo app por Launch Services. A atualização reinicia a conexão. Execute na sessão gráfica do usuário, sem sudo. Se a pasta exigir autorização, encerre o agente com `./scripts/uninstall-agent.sh` e copie `build/Build/Products/Release/Ath10k Connectivity.app` pelo Finder. Depois abra o novo app normalmente.

Depois, abra o `.app` com dois cliques. A GUI conserva a barra de menus sem ícone no Dock; fechar a janela mantém a conexão. O serviço `--agent` continua mantendo WPA2 quando a GUI é encerrada. Cliente e serviço preservam a validação de UID e assinatura/hash do mesmo executável.

Com **Abrir ao iniciar a sessão** habilitado, a inicialização automática deve manter a janela fechada. Abra a janela pelo ícone da barra de menus ou pelo Finder. A abertura feita pelo instalador é manual e continua exibindo a janela.

## Idiomas

Os recursos ficam em `Resources/en.lproj`, `Resources/pt-BR.lproj` e `Resources/es.lproj`. Para alterar apenas o idioma do app, use **Ajustes do Sistema → Geral → Idioma e Região → Aplicativos**. Encerre e reabra a GUI após a mudança.

A GUI envia seu idioma efetivo ao LaunchAgent. Se ele mudar, o serviço é recriado para apresentar os mesmos textos; isso reinicia a conexão. SSIDs reais, BSSIDs, identificadores de credenciais, comandos XPC e códigos técnicos do driver mantêm os valores originais. Senhas e perfis existentes usam as mesmas chaves.

Para contribuir com outro idioma, copie uma tabela completa, preserve tipos e ordem dos argumentos printf e registre o idioma no grupo localizado do Xcode e nos dois helpers. Execute `python3 tests/test_localizations.py`.

## Comportamento

- Senhas no Keychain do usuário e perfis nas preferências. Autojoin usa apenas redes salvas e credenciais acessíveis sem diálogo.
- Prioridades **0–100**, maiores primeiro; em empate, sinal mais forte. A prioridade é do perfil: duas bandas com o mesmo SSID e segurança não têm prioridades separadas. A escolha manual de BSSID fica nos detalhes. Desconectar/cancelar manualmente pausa autojoin até Retomar.
- DHCP/IPv6 continuam no macOS. A verificação opcional de Internet usa a interface Ath10k.
- WPA2, rekey, scan, reconexão e roaming continuam no serviço. Roaming faz nova associação; repouso reconecta pelo caminho de reinicialização existente.
- O serviço permanece em `~/Library/LaunchAgents/br.com.jonasw8.ath10k.connectivity.agent.plist`. Para removê-lo, feche a GUI e execute `./scripts/uninstall-agent.sh`.
- Copiar diagnóstico omite SSID/BSSID/IP e senhas. A versão vem do bundle. Taxas do firmware são amostras, não velocidade de download; podem ficar indisponíveis se o formato não for decodificado.

## Consumo de CPU

A versão 1.0.1 autentica cada conexão XPC e volta a validar a assinatura antes dos comandos, evitando a validação repetida em cada resposta de estado. A interface atualiza apenas os valores que mudaram. As consultas usam 100 ms durante negociação, scan e chaves pendentes, 250 ms em WPA2 estável e 1 s em repouso lógico; durante suspensão o temporizador é parado. Diagnósticos completos passam a ser lidos a cada 5 s.

Os dois processos são esperados: GUI e agente de conexão. Use Release para comparar o consumo em [VALIDATION.md](VALIDATION.md). O ganho de CPU/bateria ainda precisa ser medido no Mac afetado.

## Validação

Passaram nesta revisão no Linux: WPA2/rekey e ScanFreshness com ASan/UBSan, política de consultas, ABI C/C++, 188 textos nos três idiomas, sintaxe shell e sete testes do verificador de bundle com ferramentas simuladas. Build Xcode, testes Swift de troca de rede, rádio/geometria, agrupamento/comandos, início automático e cache de autenticação, XPC real, login, GUI e consumo ainda precisam de validação no Mac. `./scripts/validate-macos.sh` reúne os testes nativos; o ensaio de login está em [VALIDATION.md](VALIDATION.md).

O teste gráfico opcional do painel usa a implementação real e precisa ser executado no Mac: ATH10K_RUN_UI_TESTS=1 sh scripts/test-status-panel-macos.sh. O teste verifica redimensionamento automático sem chamar uma função de resize, posição superior do conteúdo, mudanças com o painel fechado e retorno após uma notificação de repouso. Os testes Swift e de interface desta revisão ainda não foram executados aqui.

O perfil continua STA aberto/WPA2-Personal/CCMP. Consulte [RELEASE-2.0.0.md](RELEASE-2.0.0.md) e [VALIDATION.md](VALIDATION.md).

A pasta preview contém uma ilustração em claro/escuro. Ela não é uma captura do app compilado. A lista desta revisão está em CHANGED-FILES-2.0.0.txt.
