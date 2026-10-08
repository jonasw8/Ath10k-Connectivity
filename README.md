# Ath10k Connectivity

[English](#english) | [Português (Brasil)](#português-brasil)

## English

Ath10k Connectivity is the Wi-Fi connection and network management application for the **[Ath10kMac](https://github.com/jonasw8/Ath10kMac)** driver on macOS.

Version **1.0.0** provides a menu bar interface for scanning, connecting, managing saved networks, and monitoring connection status. The application is available in **Brazilian Portuguese, English, and Spanish**.

### Requirements

- **macOS 13 or later**.
- An **Intel (x86_64)** computer.
- The **[Ath10kMac](https://github.com/jonasw8/Ath10kMac)** driver installed and loaded.

The application was developed alongside **Ath10kMac 0.0.91**. Adapter compatibility depends on the driver: the **QCA6174** has been confirmed in use, including recovery after sleep; the **QCA9377** has not yet been tested with this release.

### Features

- **Menu bar** interface, with a window for networks, preferences, and diagnostics.
- Network scanning on **2.4 GHz and 5 GHz**, depending on driver support.
- Connections to open networks and **WPA2-Personal with AES/CCMP**.
- Connection status, signal strength, channel, and IP address information.
- Saved network management, automatic connection, and network priorities.
- Passwords stored in the **user's Keychain** after a successful connection.
- Preferences for reconnection, roaming, periodic scanning, and launching at login.
- A background connection service that maintains WPA2 authentication and key renewal.
- Connection diagnostics and optional internet access checks through the Ath10k interface.

The application uses the network interface exposed by Ath10kMac. Current support covers open and WPA2-Personal networks; WPA3/SAE and Enterprise/EAP authentication are not yet available.

### Installation and usage

1. Install and load the **[Ath10kMac](https://github.com/jonasw8/Ath10kMac)** driver.
2. Obtain a compiled copy of **Ath10k Connectivity.app**, or build the project using the instructions below.
3. Copy the application to the **Applications** folder and double-click it in Finder.
4. Use the Wi-Fi menu bar icon to select a network and connect. Enter the password when required.
5. Configure automatic connection and launch at login in preferences, if desired.

The application runs in your user session. **Run the app and its installation scripts without sudo.**

Closing the window keeps the application in the menu bar and preserves the connection. To reopen the window, choose the networks, preferences, and diagnostics option in the menu, or double-click the application again.

When the connection service is active, **Quit Ath10k Connectivity** closes the interface while the service keeps the connection active. To end the connection, choose **Disconnect**.

### Saved networks and priorities

Networks are saved after a successful connection. Passwords are stored in Keychain; profiles and preferences are stored in the user's settings.

Each saved network has a priority from **0 to 100**. A higher priority increases the app's preference for that network during automatic connection. When priorities are equal, the stronger signal takes preference.

Manually disconnecting or canceling a connection pauses automatic connection. Choose **Resume automatic connection** to enable it again.

### Languages

Available languages:

- **Brazilian Portuguese** — `pt-BR`.
- **English** — `en`.
- **Spanish** — `es`.

The language follows the macOS application language preference, with English as the fallback. To change the language for this app only, use **System Settings → General → Language & Region → Applications**.

After changing it, quit and reopen the application. Applying a new language to the service restarts the connection. Network names, passwords, and saved profiles are preserved.

### Building

Requires **Xcode 16 or later**, on a compatible macOS version, and **Python 3**.

From the project directory, run:

```sh
sh scripts/build-app.sh
```

The script builds the Debug application, applies an ad-hoc signature, and checks the bundle. The product is generated at:

```text
build/Build/Products/Debug/Ath10k Connectivity.app
```

To install the compiled product:

```sh
sh scripts/install-app.sh
```

When updating, choose **Quit Ath10k Connectivity** before installing. The installer replaces the application, restarts the service, and opens the new version. The Wi-Fi connection will be restarted.

If the Applications folder requires authorization, quit the interface, run `sh scripts/uninstall-agent.sh`, copy the new application using Finder, and open it again.

To build and validate Debug and Release, including localization resources:

```sh
sh scripts/validate-macos.sh
```

### Connection service

The service is registered automatically for the current user. It maintains the connection even when the application's interface is closed.

To remove the service, quit the interface and run this command from the project directory:

```sh
sh scripts/uninstall-agent.sh
```

This ends the connection and removes the service registration. Opening the application again registers the service once more.

### Reporting issues

If the application is waiting for Ath10kMac, confirm that the kext is loaded and that the driver recognizes the adapter.

When opening an issue, include the macOS, application, and kext versions, the adapter model, and the steps to reproduce the issue. Include the app's diagnostics when possible.

The copy diagnostics option omits SSID, BSSID, IP addresses, and passwords. Also review screenshots and other logs before publishing them, as they may show information about your network.

### Acknowledgments

- **[OpenIntelWireless](https://github.com/OpenIntelWireless)**, for **[HeliPort](https://github.com/OpenIntelWireless/HeliPort)** and **[itlwm](https://github.com/OpenIntelWireless/itlwm)**, references for Wi-Fi connection applications and drivers on macOS.
- **[acidanthera](https://github.com/acidanthera)**, for **[MacKernelSDK](https://github.com/acidanthera/MacKernelSDK)**, used by the Ath10kMac driver.
- **Qualcomm / Qualcomm Atheros** and the **Linux ath10k** developers, for the drivers, firmware, and logic that served as references for Ath10kMac.
- **Davi**, for providing the laptop with the **QCA6174** used to test the driver.
- Everyone who contributes testing, translations, issue reports, and improvements.

---

## Português (Brasil)

Ath10k Connectivity é o aplicativo de conexão e gerenciamento de redes Wi-Fi para o driver **[Ath10kMac](https://github.com/jonasw8/Ath10kMac)** no macOS.

A versão **1.0.0** oferece uma interface na barra de menu para procurar redes, conectar, gerenciar redes conhecidas e acompanhar o estado da conexão. O aplicativo está disponível em **português brasileiro, inglês e espanhol**.

### Requisitos

- **macOS 13 ou posterior**.
- Computador **Intel (x86_64)**.
- Driver **[Ath10kMac](https://github.com/jonasw8/Ath10kMac)** instalado e carregado.

O aplicativo foi desenvolvido em conjunto com a **Ath10kMac 0.0.91**. A compatibilidade com as placas depende do driver: a **QCA6174** foi confirmada em uso, incluindo o retorno do repouso; a **QCA9377** ainda não foi testada nesta versão.

### Recursos

- Interface na **barra de menu**, com janela para redes, preferências e diagnóstico.
- Busca de redes em **2,4 GHz e 5 GHz**, conforme o suporte do driver.
- Conexão a redes abertas e **WPA2-Personal com AES/CCMP**.
- Exibição do estado da conexão, sinal, canal e endereços IP.
- Gerenciamento de redes conhecidas, conexão automática e prioridades.
- Senhas armazenadas no **Keychain do usuário**, após uma conexão bem-sucedida.
- Preferências de reconexão, roaming, busca periódica e início com a sessão.
- Serviço de conexão em segundo plano para manter a autenticação e a renovação das chaves WPA2.
- Diagnóstico da conexão e verificação opcional de acesso à internet pela interface Ath10k.

O aplicativo usa a interface de rede exposta pela Ath10kMac. O suporte atual é para redes abertas e WPA2-Personal; WPA3/SAE e autenticação Enterprise/EAP ainda não estão disponíveis.

### Instalação e uso

1. Instale e carregue o driver **[Ath10kMac](https://github.com/jonasw8/Ath10kMac)**.
2. Obtenha uma cópia compilada de **Ath10k Connectivity.app**, ou compile o projeto conforme as instruções abaixo.
3. Copie o aplicativo para a pasta **Aplicativos** e abra-o com dois cliques pelo Finder.
4. Use o ícone de Wi-Fi na barra de menu para selecionar uma rede e conectar. Informe a senha quando necessário.
5. Ajuste a conexão automática e o início com a sessão nas preferências, se desejar.

O aplicativo funciona na sessão do usuário. **Execute o app e seus scripts de instalação sem sudo.**

Fechar a janela mantém o aplicativo na barra de menu e preserva a conexão. Para reabrir a janela, use a opção de redes, preferências e diagnóstico no menu, ou dê dois cliques no aplicativo novamente.

Com o serviço de conexão ativo, **Sair do Ath10k Connectivity** encerra a interface e mantém a conexão no serviço. Para encerrar a conexão, use **Desconectar**.

### Redes conhecidas e prioridades

As redes são salvas após uma conexão bem-sucedida. As senhas ficam no Keychain; os perfis e as preferências ficam nas configurações do usuário.

Cada rede conhecida possui uma prioridade de **0 a 100**. Uma prioridade maior aumenta a preferência por essa rede na conexão automática. Em caso de empate, o sinal mais forte tem preferência.

Ao desconectar ou cancelar uma conexão manualmente, a conexão automática fica pausada. Use **Retomar conexão automática** para ativá-la novamente.

### Idiomas

Idiomas disponíveis:

- **Português brasileiro** — `pt-BR`.
- **Inglês** — `en`.
- **Espanhol** — `es`.

O idioma segue a preferência do aplicativo no macOS, com inglês como idioma de fallback. Para alterar apenas o idioma deste app, use **Ajustes do Sistema → Geral → Idioma e Região → Aplicativos**.

Depois da alteração, encerre e abra novamente o aplicativo. A aplicação de um novo idioma ao serviço reinicia a conexão. Nomes de redes, senhas e perfis salvos são preservados.

### Compilação

Requer **Xcode 16 ou posterior**, em uma versão compatível do macOS, e **Python 3**.

Na pasta do projeto, execute:

```sh
sh scripts/build-app.sh
```

O script compila o aplicativo em Debug, aplica assinatura ad-hoc e confere o bundle. O produto é gerado em:

```text
build/Build/Products/Debug/Ath10k Connectivity.app
```

Para instalar o produto compilado:

```sh
sh scripts/install-app.sh
```

Ao atualizar, use **Sair do Ath10k Connectivity** antes da instalação. O instalador substitui o aplicativo, reinicia o serviço e abre a nova versão. A conexão Wi-Fi será reiniciada.

Se a pasta Aplicativos exigir autorização, encerre a interface, execute `sh scripts/uninstall-agent.sh`, copie o novo aplicativo pelo Finder e abra-o novamente.

Para compilar e verificar Debug e Release, incluindo os recursos de tradução:

```sh
sh scripts/validate-macos.sh
```

### Serviço de conexão

O serviço é registrado automaticamente para o usuário atual. Ele mantém a conexão mesmo quando a interface do aplicativo está fechada.

Para remover o serviço, encerre a interface e execute, na pasta do projeto:

```sh
sh scripts/uninstall-agent.sh
```

Isso encerra a conexão e remove o registro do serviço. Ao abrir o aplicativo novamente, o serviço será registrado outra vez.

### Relatos de problemas

Se o aplicativo estiver aguardando a Ath10kMac, confirme que a kext está carregada e que a placa é reconhecida pelo driver.

Ao abrir uma issue, informe a versão do macOS, do aplicativo e da kext, o modelo da placa e os passos para reproduzir o problema. Inclua o diagnóstico do app quando possível.

A opção de copiar diagnóstico omite SSID, BSSID, IP e senhas. Revise também capturas de tela e outros logs antes de publicá-los, pois eles podem mostrar informações da sua rede.

### Agradecimentos

- **[OpenIntelWireless](https://github.com/OpenIntelWireless)**, pelo **[HeliPort](https://github.com/OpenIntelWireless/HeliPort)** e pelo **[itlwm](https://github.com/OpenIntelWireless/itlwm)**, referências para aplicativos de conexão e drivers Wi-Fi no macOS.
- **[acidanthera](https://github.com/acidanthera)**, pelo **[MacKernelSDK](https://github.com/acidanthera/MacKernelSDK)** utilizado no driver Ath10kMac.
- **Qualcomm / Qualcomm Atheros** e os desenvolvedores do **ath10k do Linux**, pelos drivers, firmwares e pela lógica que serviram de referência para a Ath10kMac.
- **Davi**, por disponibilizar o notebook com a **QCA6174** utilizado nos testes do driver.
- Todos que contribuírem com testes, traduções, relatos de problemas e melhorias.

