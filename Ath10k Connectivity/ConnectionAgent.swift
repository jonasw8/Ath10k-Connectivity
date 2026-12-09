import Foundation
import Darwin

@objc protocol AthConnectionAgentAPI {
    func snapshot(withReply reply: @escaping (Data?) -> Void)
    func perform(_ command: Data, withReply reply: @escaping (Data?) -> Void)
}

struct AgentSnapshot: Codable, Sendable {
    let epoch: UUID, sequence: UInt64
    let networks: [WiFiNetwork], profiles: [SavedNetwork]
    let status: String, diagnostics: String
    let canConnect: Bool, canDisconnect: Bool, canCancel: Bool, editing: Bool
    let linkUp: Bool, available: Bool, scanning: Bool, extended: Bool
    let connectedSSID: String, connectedBSSID: String, interfaceName: String, radio: String
    let signal: Int, addresses: InterfaceAddress, internet: InternetState
    let credentialMessage: String, autoJoinPaused: Bool, radioOptionsAvailable: Bool, hiddenSSIDAvailable: Bool
    let preferences: [String: Bool]
    let wifiEnabled: Bool
    let switching: Bool
    let activeRadio: ActiveRadio
    @MainActor init(_ model: NetworkModel, epoch: UUID, sequence: UInt64) {
        self.epoch = epoch; self.sequence = sequence
        wifiEnabled = model.wifiEnabled
        switching = model.switching
        activeRadio = model.activeRadio
        networks = model.networks; profiles = model.profiles; status = model.status; diagnostics = model.diagnostics
        canConnect = model.canConnect; canDisconnect = model.canDisconnect; canCancel = model.canCancel; editing = model.editing
        linkUp = model.linkUp; available = model.available; scanning = model.scanning; extended = model.extended
        connectedSSID = model.connectedSSID; connectedBSSID = model.connectedBSSID; interfaceName = model.interfaceName
        radio = model.radio; signal = model.signal; addresses = model.addresses; internet = model.internet
        credentialMessage = model.credentialMessage; autoJoinPaused = model.autoJoinPaused
        radioOptionsAvailable = model.radioOptionsAvailable; hiddenSSIDAvailable = model.hiddenSSIDAvailable
        preferences = ["powerSaving": model.powerSaving, "roaming": model.roaming, "autoJoin": model.autoJoin,
                       "autoRecover": model.autoRecover, "periodicScan": model.periodicScan, "verifyInternet": model.verifyInternet]
    }
}

// XPC callbacks arrive outside the main thread. The box only transfers a
// once-used reply closure to the engine's main actor; all engine state stays there.
private final class AgentReply: @unchecked Sendable {
    let send: (Data?) -> Void
    init(_ send: @escaping (Data?) -> Void) { self.send = send }
}
private final class AgentEndpoint: NSObject, AthConnectionAgentAPI, @unchecked Sendable {
    let model: NetworkModel
    @MainActor private var sequence: UInt64 = 0
    private let epoch = UUID()
    @MainActor init(model: NetworkModel) { self.model = model }
    @MainActor private func state() -> Data? {
        sequence &+= 1
        return try? JSONEncoder().encode(AgentSnapshot(model, epoch: epoch, sequence: sequence))
    }
    func snapshot(withReply reply: @escaping (Data?) -> Void) {
        let box = AgentReply(reply)
        Task { @MainActor [self, box] in box.send(state()) }
    }
    func perform(_ command: Data, withReply reply: @escaping (Data?) -> Void) {
        let box = AgentReply(reply)
        guard command.count <= 8192, let value = try? JSONDecoder().decode(AgentCommand.self, from: command), value.valid else { box.send(nil); return }
        Task { @MainActor [self, box, value] in model.serviceCommand(value); box.send(state()) }
    }
}
private final class AgentListener: NSObject, NSXPCListenerDelegate {
    let endpoint: AgentEndpoint
    init(_ endpoint: AgentEndpoint) { self.endpoint = endpoint }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // Effective UID plus valid matching code hash of this exact executable.
        guard AthAgentPeerTrusted(connection) else { return false }
        connection.exportedInterface = NSXPCInterface(with: AthConnectionAgentAPI.self)
        connection.exportedObject = endpoint
        // A GUI interruption never closes IOUserClient or the supplicant.
        connection.resume(); return true
    }
}

enum ConnectionAgentServer {
    static let name = "br.com.jonasw8.ath10k.connectivity.agent"
    @MainActor static func run() {
        // This same signed executable also hosts the GUI. Creating NSApplication
        // here can register a faceless copy of that app with Launch Services; Finder
        // activation can then reach the agent instead of opening the GUI.
        // Foundation's main run loop handles the timers, XPC replies and main-actor
        // work without creating an application or entering its UI lifecycle.
        let model = NetworkModel(engine: true)
        let endpoint = AgentEndpoint(model: model), delegate = AgentListener(endpoint)
        let listener = NSXPCListener(machServiceName: name); listener.delegate = delegate; listener.resume()
        NSLog("Ath10k Connectivity: agent started with Foundation run loop")
        withExtendedLifetime((model, endpoint, delegate, listener)) {
            while autoreleasepool(invoking: {
                RunLoop.main.run(mode: .default, before: .distantFuture)
            }) {}
        }
        model.shutdown()
    }
}

@MainActor final class ConnectionAgentClient {
    private weak var model: NetworkModel?
    private var connection: NSXPCConnection?
    private var peerTrust = AgentPeerTrust()
    private var trusted = false, polling = false
    private var generation: UInt64 = 0, lastSequence: UInt64 = 0
    private var epoch: UUID?
    private var retryAt = Date.distantPast, pollStarted = Date.distantPast
    init(model: NetworkModel) { self.model = model }
    func start() {
        do { try AgentRegistration.installIfNeeded() }
        catch { model?.status = L10n.format("Não foi possível iniciar o serviço de Wi-Fi: %@", error.localizedDescription); retryAt = Date().addingTimeInterval(5); return }
        open()
    }
    private func open() {
        generation &+= 1; let current = generation
        trusted = false; polling = false; epoch = nil; lastSequence = 0; peerTrust.reset()
        let value = NSXPCConnection(machServiceName: ConnectionAgentServer.name)
        value.remoteObjectInterface = NSXPCInterface(with: AthConnectionAgentAPI.self)
        value.interruptionHandler = { [weak self] in Task { @MainActor in self?.lost(current) } }
        value.invalidationHandler = { [weak self] in Task { @MainActor in self?.lost(current) } }
        connection = value; value.resume(); poll()
    }
    private func lost(_ current: UInt64) {
        guard current == generation else { return }
        generation &+= 1; let old = connection; connection = nil; trusted = false; polling = false; peerTrust.reset(); old?.invalidate()
        model?.available = false; model?.canConnect = false; model?.canDisconnect = false; model?.canCancel = false
        model?.status = L10n.text("Aguardando o serviço de Wi-Fi…"); retryAt = Date().addingTimeInterval(2)
    }
    private func receive(_ data: Data?, generation current: UInt64, fromPoll: Bool) {
        guard current == generation, let value = connection else { return }
        if fromPoll { polling = false }
        // Authenticate this XPC connection once. UID/PID are checked on every
        // response; interruption/invalidation discards the cached signature.
        guard verifyPeer(value), let data, data.count <= 524288,
              let snapshot = try? JSONDecoder().decode(AgentSnapshot.self, from: data), snapshot.networks.count <= 64 else { lost(current); return }
        if epoch != snapshot.epoch { epoch = snapshot.epoch; lastSequence = 0 }
        guard snapshot.sequence > lastSequence else { return }
        lastSequence = snapshot.sequence; trusted = true; model?.apply(snapshot)
    }
    func poll() {
        if connection == nil { if Date() >= retryAt { start() }; return }
        if polling { if Date().timeIntervalSince(pollStarted) > 5 { lost(generation) }; return }
        let current = generation; polling = true; pollStarted = Date()
        guard let proxy = connection?.remoteObjectProxyWithErrorHandler({ [weak self] _ in
            Task { @MainActor in self?.lost(current) }
        }) as? AthConnectionAgentAPI else { lost(current); return }
        proxy.snapshot { [weak self] data in Task { @MainActor in self?.receive(data, generation: current, fromPoll: true) } }
    }
    private func verifyPeer(_ value: NSXPCConnection, force: Bool = false) -> Bool {
        peerTrust.validate(processID: value.processIdentifier,
                           sameUser: value.effectiveUserIdentifier == geteuid(), force: force) {
            AthAgentPeerTrusted(value)
        }
    }
    func perform(_ command: AgentCommand) {
        guard trusted, command.valid, let connection else { return }
        let current = generation
        // Commands, including credentials, always require a fresh signature check.
        guard verifyPeer(connection, force: true) else { lost(current); return }
        guard let data = try? JSONEncoder().encode(command), data.count <= 8192 else { return }
        guard let proxy = connection.remoteObjectProxyWithErrorHandler({ [weak self] _ in
            Task { @MainActor in self?.lost(current) }
        }) as? AthConnectionAgentAPI else { lost(current); return }
        proxy.perform(data) { [weak self] response in Task { @MainActor in self?.receive(response, generation: current, fromPoll: false) } }
    }
    func stop() { generation &+= 1; trusted = false; peerTrust.reset(); connection?.invalidate(); connection = nil }
}

enum AgentRegistration {
    @MainActor static func installIfNeeded() throws {
        guard let executable = Bundle.main.executableURL else { throw CocoaError(.fileNoSuchFile) }
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let path = folder.appendingPathComponent(ConnectionAgentServer.name + ".plist")
        let attributes = try FileManager.default.attributesOfItem(atPath: executable.path)
        let stamp = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let configuration: [String: Any] = [
            "Label": ConnectionAgentServer.name, "ProgramArguments": [executable.path, "--agent", "--generation", String(stamp)],
            "MachServices": [ConnectionAgentServer.name: true],
            // The headless service must use the GUI’s effective app language.
            "EnvironmentVariables": ["ATH10K_APP_LANGUAGE": L10n.language], "RunAtLoad": true, "KeepAlive": true,
            "ProcessType": "Background", "ThrottleInterval": 5, "LimitLoadToSessionType": "Aqua"
        ]
        let bytes = try PropertyListSerialization.data(fromPropertyList: configuration, format: .xml, options: 0)
        let target = "gui/\(getuid())/" + ConnectionAgentServer.name
        if (try? Data(contentsOf: path)) == bytes && launchctl(["print", target]) == 0 { return }
        // A new executable replaces the old engine as a complete connection epoch.
        _ = launchctl(["bootout", target])
        try bytes.write(to: path, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
        guard launchctl(["bootstrap", "gui/\(getuid())", path.path]) == 0 else { throw CocoaError(.executableRuntimeMismatch) }
    }
    private static func launchctl(_ arguments: [String]) -> Int32 {
        let process = Process(); process.executableURL = URL(fileURLWithPath: "/bin/launchctl"); process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        do { try process.run(); process.waitUntilExit(); return process.terminationStatus } catch { return -1 }
    }
}
