import SwiftUI

enum AppPanel: String, Hashable {
    case connection, knownNetworks, preferences, diagnostics
    var title: String {
        switch self {
        case .connection: return L10n.text("Conexão Wi-Fi")
        case .knownNetworks: return L10n.text("Redes conhecidas")
        case .preferences: return L10n.text("Ajustes de Wi-Fi")
        case .diagnostics: return L10n.text("Diagnóstico")
        }
    }
}

@MainActor
struct ContentView: View {
    @ObservedObject var model: NetworkModel
    let panel: AppPanel
    let open: (AppPanel) -> Void

    var body: some View {
        Group {
            switch panel {
            case .connection: ConnectionDetailsView(model: model)
            case .knownNetworks: KnownNetworksView(model: model)
            case .preferences: PreferencesView(model: model, open: open)
            case .diagnostics: DiagnosticsView(model: model)
            }
        }.padding(20)
    }
}

@MainActor
private struct ConnectionDetailsView: View {
    @ObservedObject var model: NetworkModel
    private var selectedConnected: Bool { model.linkUp && model.selected?.bssid == model.connectedBSSID }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(model.selected?.name ?? (model.linkUp ? model.connectedSSID : L10n.text("Outra rede…")), systemImage: "wifi")
                .font(.title2.weight(.semibold)).lineLimit(2).textSelection(.enabled)
            Picker(L10n.text("Rede e ponto de acesso"), selection: $model.selection) {
                Text(L10n.text("Selecione uma rede")).tag(Optional<String>.none)
                ForEach(model.sortedNetworks) { network in
                    Text(L10n.format("%@ · %@ · canal %ld", network.name, network.band, network.channel) + " · " + network.bssid)
                        .tag(Optional(network.id))
                }
            }.disabled(!model.canEditConnection)
            Text(L10n.text("Escolha o ponto de acesso para usar uma banda ou canal específico."))
                .font(.caption).foregroundStyle(.secondary)
            if let selected = model.selected {
                HStack {
                    Label(selected.security, systemImage: selected.secure ? "lock.fill" : "lock.open")
                    Spacer()
                    Text(selected.signalText)
                }.font(.caption).foregroundStyle(.secondary)
                if !selected.supported {
                    Label(L10n.text("A segurança ou o canal desta rede não permite conexão nesta configuração."),
                          systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.orange)
                }
                if selected.hidden {
                    TextField(L10n.text("Nome exato da rede oculta (SSID)"), text: $model.hiddenSSID)
                        .textFieldStyle(.roundedBorder).disabled(!model.canEditConnection || !model.hiddenSSIDAvailable)
                    Text(L10n.text("O nome será usado somente para o BSSID selecionado. A busca permanece passiva."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if selected.secure && !selectedConnected {
                    SecureField(L10n.text("Senha WPA2 (vazio: usar Keychain)"), text: $model.password)
                        .textFieldStyle(.roundedBorder).disabled(!model.canEditConnection)
                        .onSubmit { model.connect() }
                    Toggle(L10n.text("Salvar senha no Keychain após conectar"), isOn: $model.rememberPassword)
                        .disabled(!model.canEditConnection)
                } else if !selected.secure {
                    Text(L10n.text("Rede aberta: sem senha")).font(.callout).foregroundStyle(.secondary)
                }
            } else {
                Text(L10n.text("A busca inicial pode levar cerca de 35 segundos."))
                    .font(.callout).foregroundStyle(.secondary)
            }
            if model.linkUp, !selectedConnected {
                Text(L10n.text("Selecione outra rede para trocar automaticamente."))
                    .font(.callout).foregroundStyle(.secondary)
            }
            if !model.wifiEnabled {
                Text(L10n.text("Ative o controle Wi-Fi no painel para conectar.")).font(.callout).foregroundStyle(.secondary)
            }
            ConnectionSummary(model: model)
            if !model.credentialMessage.isEmpty {
                Text(model.credentialMessage).font(.callout).textSelection(.enabled)
            }
            Spacer(minLength: 0)
            HStack {
                Button(model.scanning ? L10n.text("Cancelar busca") : L10n.text("Pesquisar redes")) { model.refresh() }
                    .disabled(!model.available || !model.wifiEnabled || model.switching || (!model.editing && !model.linkUp))
                Spacer()
                if model.switching {
                    Button(L10n.text("Cancelar conexão")) { model.cancel() }
                } else if model.canDisconnect {
                    Button(L10n.text("Desconectar")) { model.disconnect() }
                } else if model.canCancel {
                    Button(L10n.text("Cancelar conexão")) { model.cancel() }
                }
                if !selectedConnected {
                    Button(model.linkUp || model.switching ? L10n.text("Trocar de rede") : L10n.text("Conectar")) { model.connect() }.buttonStyle(.borderedProminent)
                        .disabled(!model.canRequestConnection || !model.selectionConnectable)
                }
            }
        }.frame(minWidth: 500, minHeight: 350)
    }
}

@MainActor
private struct ConnectionSummary: View {
    @ObservedObject var model: NetworkModel
    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Label(model.connectionSummary, systemImage: model.linkUp ? "wifi" : "info.circle")
                    .textSelection(.enabled)
                if model.linkUp {
                    Text(model.activeRadio.summary).font(.caption).foregroundStyle(.secondary)
                    Text(model.radio + (model.signal == Int(Int32.min) ? "" : " · ≈ \(model.signal) dBm"))
                        .font(.caption).foregroundStyle(.secondary)
                    if !model.addresses.ipv4.isEmpty {
                        Text("IPv4: " + model.addresses.ipv4.joined(separator: ", ")).font(.caption.monospaced()).textSelection(.enabled)
                    }
                    if !model.addresses.ipv6.isEmpty {
                        Text("IPv6: " + model.addresses.ipv6.joined(separator: ", ")).font(.caption.monospaced()).textSelection(.enabled)
                    }
                    if !model.addresses.router.isEmpty {
                        Text(L10n.format("Roteador: %@", model.addresses.router)).font(.caption.monospaced()).textSelection(.enabled)
                    }
                    if model.internet == .portal {
                        Button(L10n.text("Abrir página de autenticação")) { model.openPortal() }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(5)
        }
    }
}

@MainActor
private struct KnownNetworksView: View {
    @ObservedObject var model: NetworkModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.text("Redes conhecidas")).font(.title2.weight(.semibold))
            Text(L10n.text("Redes salvas após uma conexão bem-sucedida. A senha fica somente no Keychain."))
                .font(.callout).foregroundStyle(.secondary)
            List {
                ForEach(model.profiles.sorted { $0.priority > $1.priority }) { profile in
                    SavedNetworkRow(profile: profile, model: model)
                }
            }.overlay {
                if model.profiles.isEmpty {
                    Text(L10n.text("Conecte a uma rede para adicioná-la aqui.")).foregroundStyle(.secondary).allowsHitTesting(false)
                }
            }
            Text(L10n.text("A prioridade mais alta é tentada primeiro. Entre APs da mesma rede, preferimos o sinal mais forte. Redes abertas só entram na conexão automática quando já foram salvas por você."))
                .font(.caption).foregroundStyle(.secondary)
        }.frame(minWidth: 540, minHeight: 350)
    }
}

@MainActor
private struct PreferencesView: View {
    @ObservedObject var model: NetworkModel
    let open: (AppPanel) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.text("Ajustes de Wi-Fi")).font(.title2.weight(.semibold))
            Form {
                Section {
                    Toggle(L10n.text("Conectar automaticamente às redes conhecidas"), isOn: $model.autoJoin)
                    Toggle(L10n.text("Recuperar o driver após interrupção ou suspensão"), isOn: $model.autoRecover)
                    Toggle(L10n.text("Pesquisar redes a cada dois minutos"), isOn: $model.periodicScan)
                    Toggle(L10n.text("Trocar de AP quando o sinal estiver fraco"), isOn: $model.roaming)
                    Text(L10n.text("Roaming usa uma nova associação e pode interromper brevemente o tráfego. APs da mesma rede precisam ter ganho de pelo menos 12 dB por 12 segundos."))
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle(L10n.text("Economia de energia Wi-Fi (STA)"), isOn: $model.powerSaving)
                        .disabled(!model.radioOptionsAvailable)
                } header: { Text(L10n.text("Conexão")) }
                Section {
                    Toggle(L10n.text("Abrir ao iniciar a sessão"), isOn: Binding(get: { model.startAtLogin }, set: model.setLogin))
                    Text(L10n.text("O início automático mantém a janela fechada e o ícone na barra de menus."))
                        .font(.caption).foregroundStyle(.secondary)
                    Text(L10n.text("Instale o app em /Applications antes de ativar o início automático. A autorização é gerenciada pelos Ajustes do Sistema."))
                        .font(.caption).foregroundStyle(.secondary)
                } header: { Text(L10n.text("Inicialização")) }
                Section {
                    Toggle(L10n.text("Verificar Internet pela interface Ath10k"), isOn: $model.verifyInternet)
                    Text(L10n.text("A verificação consulta captive.apple.com pela interface Wi-Fi, até uma vez por minuto. Um resultado inconclusivo não significa que a Internet parou."))
                        .font(.caption).foregroundStyle(.secondary)
                    Text(L10n.text("Pausa a conexão e as buscas do app. O rádio não é desligado fisicamente."))
                        .font(.caption).foregroundStyle(.secondary)
                } header: { Text(L10n.text("Internet e controle Wi-Fi")) }
            }.formStyle(.grouped)
            HStack {
                Button(L10n.text("Redes conhecidas…")) { open(.knownNetworks) }
                Button(L10n.text("Diagnóstico…")) { open(.diagnostics) }
                Spacer()
                Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.frame(minWidth: 560, minHeight: 520)
    }
}

@MainActor
private struct DiagnosticsView: View {
    @ObservedObject var model: NetworkModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.text("Diagnóstico")).font(.title2.weight(.semibold))
            ConnectionSummary(model: model)
            ScrollView {
                Text(model.diagnostics).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }.background(Color.primary.opacity(0.035)).clipShape(RoundedRectangle(cornerRadius: 8))
            HStack {
                Button(L10n.text("Copiar diagnóstico sem dados da rede")) { model.copyDiagnostics() }
                Spacer()
                Button(L10n.text("Recuperar driver")) { model.recover() }
            }
        }.frame(minWidth: 620, minHeight: 350)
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
