import Foundation
import Combine
import AppKit
import ServiceManagement

struct WiFiNetwork: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let index: Int
    let credentialID: String
    let name: String
    let bssid: String
    let channel: Int
    let signal: Int
    let security: String
    let secure: Bool
    let supported: Bool
    var hidden: Bool = false
    var band: String { channel <= 14 ? L10n.text("2,4 GHz") : "5 GHz" }
    var dfs: Bool { (52...144).contains(channel) }
    var profileID: String { credentialID + (secure ? "|wpa2" : "|open") }
    var connectable: Bool { supported && !hidden }
    var signalText: String { signal == Int(Int32.min) ? L10n.text("Sinal indisponível") : "≈ \(signal) dBm" }
}

@MainActor
final class NetworkModel: ObservableObject {
    static weak var active: NetworkModel?
    @Published var networks: [WiFiNetwork] = []
    @Published var selection: String? { didSet { if selection != oldValue {
        password = ""; credentialMessage = "";hiddenSSID = ""
        if let network = selected, network.hidden, let profile = profiles.first(where: { $0.hiddenBSSID == network.bssid }) { hiddenSSID = profile.name }
    } } }
    @Published var password = ""
    @Published var hiddenSSID = ""
    @Published var radioOptionsAvailable = false
    @Published var hiddenSSIDAvailable = false
    @Published var powerSaving: Bool { didSet { preferenceChanged() } }
    @Published var roaming: Bool { didSet { preferenceChanged() } }
    @Published var status = L10n.text("Procurando o driver…")
    @Published var diagnostics = ""
    @Published var canConnect = false
    @Published var canDisconnect = false
    @Published var canCancel = false
    @Published var editing = true
    @Published var linkUp = false
    @Published var available = false
    @Published var scanning = false
    @Published var extended = false
    @Published var connectedSSID = ""
    @Published var connectedBSSID = ""
    @Published var interfaceName = ""
    @Published var radio = ""
    @Published var signal = Int(Int32.min)
    @Published var addresses = InterfaceAddress()
    @Published var internet = InternetState.unknown
    @Published var rememberPassword = true
    @Published var credentialMessage = ""
    @Published var profiles: [SavedNetwork] = []
    @Published var autoJoinPaused = false
    @Published var autoJoin: Bool { didSet { preferenceChanged() } }
    @Published var autoRecover: Bool { didSet { preferenceChanged() } }
    @Published var periodicScan: Bool { didSet { preferenceChanged() } }
    @Published var verifyInternet: Bool { didSet { preferenceChanged() } }
    @Published var startAtLogin = SMAppService.mainApp.status == .enabled
    private let saved = SavedNetworks()
    private let driver = AthDriver()
    private let probe = InterfaceProbe()
    let usesAgent: Bool
    private var agent: ConnectionAgentClient?
    private var receivingSnapshot = false
    private var updates: AnyCancellable?
    private var notifications: [NSObjectProtocol] = []
    private var pendingNetwork: WiFiNetwork?
    private var pendingCredential: (account: String, password: String)?
    private var lastPoll = Date.distantPast, lastScan = Date.distantPast, lastProbe = Date.distantPast
    private var nextAutoJoin = Date.distantPast
    private var failures: [String: (count: Int, retry: Date)] = [:]
    private var sleeping = false, previousSession = false, previousLink = false
    private var roamCandidate = "", roamSince = Date.distantPast, nextRoam = Date.distantPast
    private var roamTarget: WiFiNetwork?
    private var scanAfterLoss = false
    private var scanCompletionSerial: UInt = 0, lossScanSerial: UInt = 0
    private var lastScanRequest = Date.distantPast
    var selected: WiFiNetwork? { networks.first { $0.id == selection } }
    var selectionConnectable: Bool {
        guard let network = selected, network.supported else { return false }
        return !network.hidden || (hiddenSSIDAvailable && (1...32).contains(hiddenSSID.utf8.count))
    }
    var connectionSummary: String {
        guard linkUp else { return status }
        return addresses.hasAddress ? internet.localizedDescription : L10n.format("Associado a %@. Aguardando DHCP/endereço IP…", connectedSSID)
    }
    var sortedNetworks: [WiFiNetwork] {
        networks.sorted { rank($0) > rank($1) }
    }
    private func rank(_ network: WiFiNetwork) -> Int {
        let profile = profiles.first { $0.id == network.profileID }
        return (profile == nil ? 0 : 10000 + (profile?.priority ?? 0) * 100) + (network.signal == Int(Int32.min) ? -100 : network.signal)
    }
    init(engine: Bool = false) {
        usesAgent = !engine
        let defaults = UserDefaults.standard
        powerSaving = defaults.object(forKey: "powerSaving") as? Bool ?? false
        roaming = defaults.object(forKey: "roaming") as? Bool ?? true
        autoJoin = defaults.object(forKey: "autoJoin") as? Bool ?? true
        autoRecover = defaults.object(forKey: "autoRecover") as? Bool ?? true
        periodicScan = defaults.object(forKey: "periodicScan") as? Bool ?? true
        verifyInternet = defaults.object(forKey: "verifyInternet") as? Bool ?? true
        profiles = saved.items
        if engine { driver.autoRecover = autoRecover; driver.powerSaving = powerSaving; driver.start() }
        else {
            status = L10n.text("Conectando ao serviço de Wi-Fi…")
            agent = ConnectionAgentClient(model: self)
            agent?.start()
        }
        updates = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            Task { @MainActor [weak self] in self?.synchronize() }
        }
        if engine {
        let center = NSWorkspace.shared.notificationCenter
        notifications.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.sleeping = true; self.probe.cancel(); self.driver.suspend()
            }
        })
        notifications.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }; self.sleeping = false; self.driver.resume()
                self.lastScan = .distantPast; self.nextAutoJoin = Date().addingTimeInterval(3)
            }
        })
        }
        NetworkModel.active = self
        synchronize()
    }
    private func synchronize() {
        if usesAgent { agent?.poll(); return }
        guard !sleeping else { return }
        let now = Date()
        let rows = driver.networks.compactMap { row -> WiFiNetwork? in
            guard let index = row["index"] as? NSNumber, let name = row["ssid"] as? String,
                  let account = row["credentialID"] as? String, let bssid = row["bssid"] as? String,
                  let channel = row["channel"] as? NSNumber, let security = row["security"] as? String,
                  let secure = row["secure"] as? NSNumber, let supported = row["supported"] as? NSNumber else { return nil }
            return WiFiNetwork(id: bssid, index: index.intValue, credentialID: account, name: name, bssid: bssid,
                               channel: channel.intValue, signal: (row["signal"] as? NSNumber)?.intValue ?? Int(Int32.min),
                               security: security, secure: secure.boolValue, supported: supported.boolValue,
                               hidden: (row["hidden"] as? NSNumber)?.boolValue ?? account.isEmpty)
        }
        if networks != rows { networks = rows; if !rows.contains(where: { $0.id == selection }) { selection = rows.first?.id } }
        status = driver.status; diagnostics = driver.diagnostics
        canConnect = driver.canConnect; canDisconnect = driver.canDisconnect; canCancel = driver.canCancel
        editing = driver.editingEnabled; available = driver.available; scanning = driver.scanning
        extended = driver.extensionsAvailable; connectedSSID = driver.connectedSSID; connectedBSSID = driver.connectedBSSID
        radioOptionsAvailable = driver.radioOptionsAvailable; hiddenSSIDAvailable = driver.hiddenSSIDAvailable
        interfaceName = driver.interfaceName; linkUp = driver.linkUp; signal = driver.signalDbm
        radio = L10n.format("Canal %ld · %ld MHz · %ld fluxo(s)", driver.channel, driver.channelWidth, driver.spatialStreams)
        if driver.scanCompletionSerial != scanCompletionSerial {
            scanCompletionSerial = driver.scanCompletionSerial
            if driver.scanSucceeded { lastScan = now }
            if scanAfterLoss && scanCompletionSerial != lossScanSerial && driver.scanSucceeded { scanAfterLoss = false }
        }
        if !linkUp && previousLink {
            probe.cancel(); addresses = InterfaceAddress(); internet = .unknown; nextAutoJoin = now.addingTimeInterval(3)
            scanAfterLoss = autoJoin && !autoJoinPaused && roamTarget == nil
            lossScanSerial = scanCompletionSerial
        }
        if linkUp, let network = pendingNetwork {
            saved.remember(network); profiles = saved.items; failures[network.profileID] = nil; pendingNetwork = nil
            if let credential = pendingCredential {
                pendingCredential = nil
                do { try WiFiKeychain.save(credential.account, password: credential.password); credentialMessage = L10n.text("Senha salva no Keychain.") }
                catch { credentialMessage = error.localizedDescription }
            }
        }
        if previousSession && !driver.sessionActive && !linkUp {
            if let network = pendingNetwork {
                let count = (failures[network.profileID]?.count ?? 0) + 1
                failures[network.profileID] = (count, now.addingTimeInterval(min(300, pow(2, Double(count)) * 10)))
            }
            pendingNetwork = nil; pendingCredential = nil
            nextAutoJoin = now.addingTimeInterval(3)
        }
        if linkUp && now.timeIntervalSince(lastPoll) >= 2 {
            lastPoll = now; let current = InterfaceAddress.read(interfaceName)
            if addresses != current { addresses = current; probe.cancel(); internet = .unknown; lastProbe = .distantPast }
            if verifyInternet && addresses.hasAddress && internet != .checking && now.timeIntervalSince(lastProbe) >= 60 {
                lastProbe = now; internet = .checking
                probe.check(interface: interfaceName) { [weak self] state in self?.internet = state }
            }
        }
        if scanAfterLoss && extended && available && !linkUp && !driver.sessionActive && !scanning && now.timeIntervalSince(lastScanRequest) >= 3 {
            refresh();scanning = driver.scanning;nextAutoJoin = now.addingTimeInterval(3)
        }
        if !scanAfterLoss && !linkUp && !driver.sessionActive && !scanning && canConnect && autoJoin && !autoJoinPaused && now >= nextAutoJoin {
            nextAutoJoin = now.addingTimeInterval(3)
            if let target = roamTarget, let fresh = networks.first(where: { $0.bssid == target.bssid && $0.profileID == target.profileID }), fresh.connectable {
                roamTarget = nil; joinSaved(fresh)
            } else { roamTarget = nil; attemptAutoJoin(now) }
        }
        if roaming && autoJoin && !autoJoinPaused && linkUp && extended && !scanning && signal != Int(Int32.min) && signal <= -70 && now.timeIntervalSince(lastScanRequest) >= 3 && now.timeIntervalSince(lastScan) >= 30 { refresh() }
        considerRoaming(now)
        if periodicScan && extended && !scanning && now.timeIntervalSince(lastScanRequest) >= 3 && now.timeIntervalSince(lastScan) >= 120 &&
            (linkUp || (canConnect && !driver.sessionActive)) { refresh() }
        previousSession = driver.sessionActive; previousLink = linkUp
    }
    private func attemptAutoJoin(_ now: Date) {
        let candidates = sortedNetworks.map { resolveHidden($0) }.filter { network in
            (network.connectable || (network.hidden && hiddenSSIDAvailable && !network.credentialID.isEmpty)) && profiles.contains { $0.id == network.profileID && $0.autoJoin } &&
            (failures[network.profileID]?.retry ?? .distantPast) <= now
        }
        for network in candidates {
            if joinSaved(network) { return }
        }
    }
    @discardableResult private func joinSaved(_ network: WiFiNetwork) -> Bool {
        var secret = ""
        if network.secure {
            guard let value = try? WiFiKeychain.read(network.credentialID, interactive: false) else { return false }
            secret = value
        }
        begin(network, secret: secret, automatic: true); return true
    }
    private func resolveHidden(_ network: WiFiNetwork) -> WiFiNetwork {
        guard network.hidden, network.supported,
              let profile = profiles.first(where: { $0.hiddenBSSID == network.bssid && $0.secure == network.secure }),
              let bytes = Data(base64Encoded: profile.credentialID), let name = String(data: bytes, encoding: .utf8) else { return network }
        return namedHidden(network, name: name)
    }
    private func namedHidden(_ network: WiFiNetwork, name: String) -> WiFiNetwork {
        WiFiNetwork(id: network.id, index: network.index, credentialID: Data(name.utf8).base64EncodedString(),
                    name: name, bssid: network.bssid, channel: network.channel, signal: network.signal,
                    security: network.security, secure: network.secure, supported: network.supported, hidden: true)
    }
    private func considerRoaming(_ now: Date) {
        guard roaming, autoJoin, !autoJoinPaused, linkUp, driver.canDisconnect, driver.scanSucceeded, !scanning, !driver.sessionFailed, now >= nextRoam, now.timeIntervalSince(lastScan) <= 60,
              let current = networks.first(where: { $0.bssid == connectedBSSID }),
              let target = networks.filter({ $0.connectable && $0.bssid != current.bssid && $0.profileID == current.profileID })
                .max(by: { $0.signal < $1.signal }),
              RoamingPolicy.eligible(current: signal, candidate: target.signal) else { roamCandidate = ""; return }
        if roamCandidate != target.bssid { roamCandidate = target.bssid; roamSince = now; return }
        guard now.timeIntervalSince(roamSince) >= 12 else { return }
        if target.secure, (try? WiFiKeychain.read(target.credentialID, interactive: false)) == nil { return }
        if driver.disconnectForRoaming() {
            roamTarget = target;nextRoam = now.addingTimeInterval(120);roamCandidate = ""
        } // Drain/remove old keys and peer; begin performs a fresh WPA2 handshake.
    }
    func refresh() {
        if usesAgent { agent?.perform(AgentCommand(action: "scan")); return }
        lastScanRequest = Date()
        _ = driver.refresh()
    }
    func connect() {
        guard let selected = selected, selectionConnectable, canConnect else { return }
        let network = selected.hidden ? namedHidden(selected, name: hiddenSSID) : selected
        var secret = password
        if network.secure && secret.isEmpty {
            do { secret = try WiFiKeychain.read(network.credentialID) ?? "" }
            catch { credentialMessage = error.localizedDescription; return }
        }
        if network.secure && secret.isEmpty { credentialMessage = L10n.text("Digite a senha WPA2 desta rede."); return }
        begin(network, secret: secret, automatic: false)
    }
    private func begin(_ network: WiFiNetwork, secret: String, automatic: Bool) {
        if usesAgent {
            agent?.perform(AgentCommand(action: "connect", bssid: network.bssid, name: network.hidden ? network.name : nil,
                                       password: secret, remember: rememberPassword))
            password = ""; return
        }
        selection = network.id; driver.selectedIndex = network.index; driver.password = secret
        driver.hiddenSSID = network.hidden ? network.name : ""
        if !automatic { autoJoinPaused = false; failures[network.profileID] = nil }
        pendingNetwork = network
        pendingCredential = network.secure && rememberPassword && !automatic ? (network.credentialID, secret) : nil
        driver.connect(); password = ""; driver.password = ""
        if !driver.sessionActive {
            pendingNetwork = nil; pendingCredential = nil
            let count = (failures[network.profileID]?.count ?? 0) + 1
            failures[network.profileID] = (count, Date().addingTimeInterval(min(300, pow(2, Double(count)) * 10)))
            nextAutoJoin = Date().addingTimeInterval(10)
        }
        previousSession = driver.sessionActive
    }
    // Returns false to open the connection window when a password or disconnect is needed.
    func connectFromMenu(_ network: WiFiNetwork) -> Bool {
        selection = network.id
        guard canConnect, network.connectable else { return false }
        if network.secure {
            do { guard let secret = try WiFiKeychain.read(network.credentialID), !secret.isEmpty else { return false }; begin(network, secret: secret, automatic: false) }
            catch { credentialMessage = error.localizedDescription; return false }
        } else { begin(network, secret: "", automatic: false) }
        return true
    }
    func disconnect() { if usesAgent { agent?.perform(AgentCommand(action: "disconnect")); return }; scanAfterLoss = false;roamTarget = nil; autoJoinPaused = true; pendingCredential = nil; pendingNetwork = nil; driver.disconnect() }
    func cancel() { if usesAgent { agent?.perform(AgentCommand(action: "cancel")); return }; scanAfterLoss = false;roamTarget = nil; autoJoinPaused = true; pendingCredential = nil; pendingNetwork = nil; driver.cancel() }
    func resumeAutoJoin() { if usesAgent { agent?.perform(AgentCommand(action: "autojoin")); return }; autoJoinPaused = false; failures.removeAll(); nextAutoJoin = .distantPast }
    func recover() { if usesAgent { agent?.perform(AgentCommand(action: "recover")); return }; probe.cancel(); driver.recover() }
    func updateProfile(_ profile: SavedNetwork) { if usesAgent { agent?.perform(AgentCommand(action: "profile", profile: profile)); return }; saved.update(profile); profiles = saved.items }
    func forget(_ profile: SavedNetwork) {
        if usesAgent { agent?.perform(AgentCommand(action: "forget", profile: profile)); return }
        if pendingNetwork?.profileID == profile.id { pendingNetwork = nil; pendingCredential = nil }
        do {
            if profile.secure { try WiFiKeychain.remove(profile.credentialID) }
            saved.forget(profile.id); profiles = saved.items; failures[profile.id] = nil; password = ""
            credentialMessage = L10n.text("Rede e credencial removidas.")
        } catch { credentialMessage = error.localizedDescription }
    }
    func setLogin(_ enabled: Bool) {
        do { if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            startAtLogin = SMAppService.mainApp.status == .enabled
            if enabled && !startAtLogin { credentialMessage = L10n.text("Autorize o item de início nos Ajustes do Sistema.") }
        } catch { credentialMessage = error.localizedDescription }
    }
    func openPortal() { if let url = URL(string: "http://captive.apple.com/hotspot-detect.html") { NSWorkspace.shared.open(url) } }
    func copyDiagnostics() {
        NSPasteboard.general.clearContents()
        // SSIDs, BSSIDs, IPs and credentials are deliberately omitted from copied diagnostics.
        NSPasteboard.general.setString(diagnostics + "\n" + radio + "\n" + L10n.format("IP atribuído: %@", L10n.text(addresses.hasAddress ? "sim" : "não")) + "\n" + internet.localizedDescription, forType: .string)
    }
    func shutdown() {
        updates?.cancel(); updates = nil; probe.cancel()
        if usesAgent { agent?.stop(); agent = nil; password = ""; return }
        for token in notifications { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        notifications.removeAll(); pendingCredential = nil; pendingNetwork = nil; password = ""; driver.shutdown()
    }
    private func preferenceChanged() {
        guard !receivingSnapshot else { return }
        let values = ["powerSaving": powerSaving, "roaming": roaming, "autoJoin": autoJoin,
                      "autoRecover": autoRecover, "periodicScan": periodicScan, "verifyInternet": verifyInternet]
        if usesAgent { agent?.perform(AgentCommand(action: "preferences", preferences: values)); return }
        for (key, value) in values { UserDefaults.standard.set(value, forKey: key) }
        driver.autoRecover = autoRecover; driver.powerSaving = powerSaving
        if !verifyInternet { probe.cancel(); internet = .unknown }
    }
    func apply(_ value: AgentSnapshot) {
        receivingSnapshot = true; defer { receivingSnapshot = false }
        networks = value.networks; profiles = value.profiles
        status = value.status; diagnostics = value.diagnostics; canConnect = value.canConnect
        canDisconnect = value.canDisconnect; canCancel = value.canCancel; editing = value.editing
        linkUp = value.linkUp; available = value.available; scanning = value.scanning; extended = value.extended
        connectedSSID = value.connectedSSID; connectedBSSID = value.connectedBSSID; interfaceName = value.interfaceName
        radio = value.radio; signal = value.signal; addresses = value.addresses; internet = value.internet
        credentialMessage = value.credentialMessage; autoJoinPaused = value.autoJoinPaused
        radioOptionsAvailable = value.radioOptionsAvailable; hiddenSSIDAvailable = value.hiddenSSIDAvailable
        if !networks.contains(where: { $0.id == selection }) { selection = networks.first?.id }
        powerSaving = value.preferences["powerSaving"] ?? false; roaming = value.preferences["roaming"] ?? true
        autoJoin = value.preferences["autoJoin"] ?? true; autoRecover = value.preferences["autoRecover"] ?? true
        periodicScan = value.preferences["periodicScan"] ?? true; verifyInternet = value.preferences["verifyInternet"] ?? true
    }
    func serviceCommand(_ command: AgentCommand) {
        guard !usesAgent else { return }
        switch command.action {
        case "scan": refresh()
        case "disconnect": disconnect()
        case "cancel": cancel()
        case "autojoin": resumeAutoJoin()
        case "recover": recover()
        case "connect":
            guard canConnect, let network = networks.first(where: { $0.bssid == command.bssid }), network.supported else { return }
            let target = network.hidden ? namedHidden(network, name: command.name ?? "") : network
            guard !target.hidden || (hiddenSSIDAvailable && (1...32).contains(target.name.utf8.count)) else { return }
            let secret = command.password ?? ""
            guard !target.secure || (8...63).contains(secret.utf8.count) else { status = L10n.text("A senha WPA2 precisa ter 8 a 63 bytes."); return }
            rememberPassword = command.remember ?? true; begin(target, secret: secret, automatic: false)
        case "profile":
            if let requested = command.profile, var current = profiles.first(where: { $0.id == requested.id }) {
                current.autoJoin = requested.autoJoin; current.priority = min(100, max(0, requested.priority)); updateProfile(current)
            }
        case "forget": if let profile = profiles.first(where: { $0.id == command.profile?.id }) { forget(profile) }
        case "preferences":
            guard let values = command.preferences else { return }
            receivingSnapshot = true
            powerSaving = values["powerSaving"] ?? powerSaving; roaming = values["roaming"] ?? roaming
            autoJoin = values["autoJoin"] ?? autoJoin; autoRecover = values["autoRecover"] ?? autoRecover
            periodicScan = values["periodicScan"] ?? periodicScan; verifyInternet = values["verifyInternet"] ?? verifyInternet
            receivingSnapshot = false; preferenceChanged()
        default: break
        }
        synchronize()
    }
}
