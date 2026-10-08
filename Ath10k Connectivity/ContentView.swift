import SwiftUI
import AppKit

@MainActor
struct ContentView: View {
    @ObservedObject var model: NetworkModel
    @State private var tab = 0
    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ath10k Connectivity").font(.title2.bold())
                    Text(model.linkUp ? model.connectedSSID : L10n.text("Seu adaptador, suas redes.")).foregroundStyle(.secondary)
                }
                Spacer()
                Label(model.linkUp ? L10n.text("Associado") : L10n.text("Desconectado"), systemImage: model.linkUp ? "wifi" : "wifi.slash")
                    .foregroundStyle(model.linkUp ? Color.green : Color.secondary)
            }
            Picker(L10n.text("Página"), selection: $tab) {
                Text(L10n.text("Redes")).tag(0); Text(L10n.text("Redes conhecidas")).tag(1); Text(L10n.text("Preferências")).tag(2)
            }.pickerStyle(.segmented)
            if tab == 0 { networks }
            else if tab == 1 { savedNetworks }
            else { preferences }
            GroupBox {
                HStack(alignment: .top) {
                    Image(systemName: "info.circle").foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(model.connectionSummary).textSelection(.enabled)
                        if model.linkUp {
                            Text(model.radio + (model.signal == Int(Int32.min) ? "" : " · ≈ \(model.signal) dBm"))
                                .font(.caption).foregroundStyle(.secondary)
                            if !model.addresses.ipv4.isEmpty { Text("IPv4: " + model.addresses.ipv4.joined(separator: ", ")).font(.caption.monospaced()).textSelection(.enabled) }
                            if !model.addresses.ipv6.isEmpty { Text("IPv6: " + model.addresses.ipv6.joined(separator: ", ")).font(.caption.monospaced()).textSelection(.enabled) }
                            if !model.addresses.router.isEmpty { Text(L10n.format("Roteador: %@", model.addresses.router)).font(.caption.monospaced()).textSelection(.enabled) }
                            if model.internet == .portal { Button(L10n.text("Abrir página de autenticação")) { model.openPortal() } }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(6)
            }
            if !model.credentialMessage.isEmpty { Text(model.credentialMessage).font(.caption).textSelection(.enabled) }
            DisclosureGroup(L10n.text("Diagnóstico")) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.diagnostics).font(.caption.monospaced()).textSelection(.enabled)
                    HStack {
                        Button(L10n.text("Copiar diagnóstico sem dados da rede")) { model.copyDiagnostics() }
                        Button(L10n.text("Recuperar driver")) { model.recover() }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
            }
            Text(L10n.format("%@ · WPA2-Personal/AES e redes abertas · Fechar a janela mantém a conexão na barra de menus.", appVersion))
                .font(.caption2).foregroundStyle(.secondary)
        }.padding(24).frame(minWidth: 760, minHeight: 640)
    }
    private var networks: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.text("Redes disponíveis")).font(.headline)
                if model.scanning { ProgressView().controlSize(.small) }
                Spacer()
                Button(model.scanning ? L10n.text("Cancelar busca") : L10n.text("Pesquisar redes")) { model.refresh() }
                    .disabled(!model.available || (!model.editing && !model.linkUp))
            }
            List(selection: $model.selection) {
                ForEach(model.sortedNetworks) { network in
                    HStack(spacing: 12) {
                        Image(systemName: network.secure ? "lock.fill" : "lock.open").foregroundStyle(.secondary).frame(width: 20)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(network.name).fontWeight(.medium)
                                if model.linkUp && network.bssid == model.connectedBSSID {
                                    Image(systemName: "checkmark").foregroundStyle(.green)
                                }
                            }
                            Text(network.bssid).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(L10n.format("%@ · Canal %ld", network.band, network.channel))
                            Text(network.security + (network.dfs ? " · DFS" : "")).font(.caption).foregroundStyle(.secondary)
                            Text(network.signalText).font(.caption2).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 4).tag(network.id)
                }
            }.frame(minHeight: 200)
            .overlay {
                if model.networks.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "wifi.magnifyingglass").font(.largeTitle)
                        Text(model.scanning ? L10n.text("Pesquisando redes…") : L10n.text("Nenhuma rede disponível"))
                        Text(L10n.text("A busca inicial pode levar cerca de 35 segundos.")).font(.caption)
                    }.foregroundStyle(.secondary).allowsHitTesting(false)
                }
            }
            if model.selected?.hidden == true {
                TextField(L10n.text("Nome exato da rede oculta (SSID)"), text: $model.hiddenSSID)
                    .textFieldStyle(.roundedBorder).disabled(!model.editing || !model.hiddenSSIDAvailable)
                Text(L10n.text("O nome será usado somente para o BSSID selecionado. A busca permanece passiva."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                if model.selected?.secure == true {
                    SecureField(L10n.text("Senha WPA2 (vazio: usar Keychain)"), text: $model.password)
                        .textFieldStyle(.roundedBorder).disabled(!model.editing)
                        .onSubmit { if model.canConnect { model.connect() } }
                } else { Text(model.selected == nil ? L10n.text("Selecione uma rede") : L10n.text("Rede aberta: sem senha")).foregroundStyle(.secondary) }
                Spacer()
                if model.canDisconnect { Button(L10n.text("Desconectar")) { model.disconnect() } }
                else if model.canCancel { Button(L10n.text("Cancelar conexão")) { model.cancel() } }
                Button(L10n.text("Conectar")) { model.connect() }.buttonStyle(.borderedProminent)
                    .disabled(!model.canConnect || !model.selectionConnectable)
            }
            if model.selected?.secure == true {
                Toggle(L10n.text("Salvar senha no Keychain após conectar"), isOn: $model.rememberPassword).disabled(!model.editing)
            }
            if model.autoJoinPaused { Button(L10n.text("Retomar conexão automática")) { model.resumeAutoJoin() } }
            if !model.extended && model.available { Text(L10n.text("Scan novo, recuperação e renovação WPA2 requerem Ath10kMac 0.0.73.")).font(.caption).foregroundStyle(.orange) }
        }
    }
    private var savedNetworks: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("Redes salvas após uma conexão bem-sucedida. A senha fica somente no Keychain."))
                .font(.caption).foregroundStyle(.secondary)
            List {
                ForEach(model.profiles.sorted { $0.priority > $1.priority }) { profile in
                    SavedNetworkRow(profile: profile, model: model)
                }
            }.overlay {
                if model.profiles.isEmpty { Text(L10n.text("Conecte a uma rede para adicioná-la aqui.")).foregroundStyle(.secondary).allowsHitTesting(false) }
            }.frame(minHeight: 280)
            Text(L10n.text("A prioridade mais alta é tentada primeiro. Entre APs da mesma rede, preferimos o sinal mais forte. Redes abertas só entram na conexão automática quando já foram salvas por você."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private var preferences: some View {
        Form {
            Toggle(L10n.text("Conectar automaticamente às redes conhecidas"), isOn: $model.autoJoin)
            Toggle(L10n.text("Recuperar o driver após interrupção ou suspensão"), isOn: $model.autoRecover)
            Toggle(L10n.text("Pesquisar redes a cada dois minutos"), isOn: $model.periodicScan)
            Toggle(L10n.text("Trocar de AP quando o sinal estiver fraco"), isOn: $model.roaming)
            Text(L10n.text("Roaming usa uma nova associação e pode interromper brevemente o tráfego. APs da mesma rede precisam ter ganho de pelo menos 12 dB por 12 segundos."))
                .font(.caption).foregroundStyle(.secondary)
            Toggle(L10n.text("Economia de energia Wi-Fi (STA)"), isOn: $model.powerSaving).disabled(!model.radioOptionsAvailable)
            Toggle(L10n.text("Verificar Internet pela interface Ath10k"), isOn: $model.verifyInternet)
            Text(L10n.text("A verificação consulta captive.apple.com pela interface Wi-Fi, até uma vez por minuto. Um resultado inconclusivo não significa que a Internet parou."))
                .font(.caption).foregroundStyle(.secondary)
            Toggle(L10n.text("Abrir ao iniciar a sessão"), isOn: Binding(get: { model.startAtLogin }, set: { model.setLogin($0) }))
            Text(L10n.text("Instale o app em /Applications antes de ativar o início automático. A autorização é gerenciada pelos Ajustes do Sistema."))
                .font(.caption).foregroundStyle(.secondary)
            Text(L10n.text("Conexão manual interrompida por você pausa a conexão automática até clicar em Retomar. Senha incorreta gera espera progressiva entre tentativas."))
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }.frame(minHeight: 280)
    }
}

@MainActor
private struct SavedNetworkRow: View {
    let profile: SavedNetwork
    @ObservedObject var model: NetworkModel
    @State private var confirmForget = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(profile.name, systemImage: profile.secure ? "lock.fill" : "lock.open")
                Spacer()
                Button(L10n.text("Esquecer…")) { confirmForget = true }
            }
            HStack {
                Toggle(L10n.text("Conexão automática"), isOn: Binding(get: { profile.autoJoin }, set: {
                    var changed = profile; changed.autoJoin = $0; model.updateProfile(changed)
                }))
                Spacer()
                Stepper(L10n.format("Prioridade: %ld", profile.priority), value: Binding(get: { profile.priority }, set: {
                    var changed = profile; changed.priority = $0; model.updateProfile(changed)
                }), in: 0...100).frame(width: 190)
            }
        }.padding(.vertical, 5)
        .confirmationDialog(L10n.format("Esquecer %@?", profile.name), isPresented: $confirmForget) {
            Button(L10n.text("Esquecer rede e senha"), role: .destructive) { model.forget(profile) }
        } message: { Text(L10n.text("Remove o perfil e a senha salva. A conexão atual continua até você desconectar.")) }
    }
}
