import Foundation
import Darwin
import Network
import SystemConfiguration

struct InterfaceAddress: Equatable, Codable, Sendable {
    var ipv4: [String] = []
    var ipv6: [String] = []
    var router = ""
    var dns: [String] = []
    var hasAddress: Bool { !ipv4.isEmpty || !ipv6.isEmpty }
    static func read(_ name: String) -> InterfaceAddress {
        var result = InterfaceAddress()
        guard !name.isEmpty else { return result }
        var first: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&first) == 0 {
            defer { freeifaddrs(first) }
            var cursor = first
            while let entry = cursor {
                defer { cursor = entry.pointee.ifa_next }
                guard String(cString: entry.pointee.ifa_name) == name,
                      let address = entry.pointee.ifa_addr else { continue }
                let family = Int32(address.pointee.sa_family)
                guard family == AF_INET || family == AF_INET6 else { continue }
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let text = String(cString: host)
                    if family == AF_INET && !text.hasPrefix("169.254.") && text != "0.0.0.0" { result.ipv4.append(text) }
                    if family == AF_INET6 && !text.hasPrefix("fe80:") && text != "::" && text != "::1" { result.ipv6.append(text) }
                }
            }
        }
        if let store = SCDynamicStoreCreate(nil, "Ath10k Connectivity" as CFString, nil, nil) {
            // Interface-specific keys: Ethernet/cable addresses never imply Wi-Fi connectivity.
            if let value = SCDynamicStoreCopyValue(store, "State:/Network/Interface/\(name)/IPv4" as CFString) as? [String: Any] {
                result.router = value["Router"] as? String ?? ""
            }
            if let services = SCDynamicStoreCopyKeyList(store, "State:/Network/Service/.*/IPv4" as CFString) as? [String] {
                for key in services {
                    guard let value = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
                          value["InterfaceName"] as? String == name else { continue }
                    if result.router.isEmpty { result.router = value["Router"] as? String ?? "" }
                    let dnsKey = String(key.dropLast(4)) + "DNS"
                    if let dns = SCDynamicStoreCopyValue(store, dnsKey as CFString) as? [String: Any] {
                        result.dns = dns["ServerAddresses"] as? [String] ?? []
                    }
                }
            }
        }
        return result
    }
}

enum InternetState: String, Codable, Sendable {
    case unknown = "Internet não verificada"
    case checking = "Verificando Internet pela interface Wi-Fi…"
    case reachable = "Internet verificada pela interface Wi-Fi"
    case portal = "Possível portal de autenticação"
    case inconclusive = "Teste de Internet inconclusivo"

    // Keep Codable wire values stable; translate only the displayed label.
    var localizedDescription: String { L10n.text(rawValue) }
}

@MainActor
final class InterfaceProbe {
    private var monitor: NWPathMonitor?
    private var connection: NWConnection?
    private var timeout: DispatchWorkItem?
    private var token = UUID()
    private var response = Data()
    private var completion: ((InternetState) -> Void)?
    func cancel() {
        token = UUID(); timeout?.cancel(); timeout = nil
        monitor?.cancel(); monitor = nil
        connection?.stateUpdateHandler = nil; connection?.cancel(); connection = nil
        response.removeAll(); completion = nil
    }
    func check(interface name: String, completion: @escaping (InternetState) -> Void) {
        cancel(); self.completion = completion
        let identity = token
        let monitor = NWPathMonitor(); self.monitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor [weak self] in
                guard let self, self.token == identity, self.connection == nil else { return }
                guard let ownInterface = path.availableInterfaces.first(where: { $0.name == name }) else {
                    self.finish(.inconclusive); return
                }
                self.monitor?.cancel(); self.monitor = nil
                let parameters = NWParameters.tcp
                parameters.requiredInterface = ownInterface
                let connection = NWConnection(host: "captive.apple.com", port: 80, using: parameters)
                self.connection = connection
                connection.stateUpdateHandler = { [weak self] state in
                    Task { @MainActor [weak self] in
                        guard let self, self.token == identity else { return }
                        switch state {
                        case .ready:
                            let request = Data("GET /hotspot-detect.html HTTP/1.1\r\nHost: captive.apple.com\r\nConnection: close\r\n\r\n".utf8)
                            connection.send(content: request, completion: .contentProcessed { [weak self] error in
                                Task { @MainActor [weak self] in
                                    guard let self, self.token == identity else { return }
                                    if error != nil { self.finish(.inconclusive) } else { self.receive(identity) }
                                }
                            })
                        case .failed, .cancelled: self.finish(.inconclusive)
                        default: break
                        }
                    }
                }
                connection.start(queue: .global(qos: .utility))
            }
        }
        let timeout = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.token == identity else { return }; self.finish(.inconclusive)
            }
        }
        self.timeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 7, execute: timeout)
        monitor.start(queue: .global(qos: .utility))
    }
    private func receive(_ identity: UUID) {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, done, error in
            Task { @MainActor [weak self] in
                guard let self, self.token == identity else { return }
                if let data { self.response.append(data) }
                if self.response.count > 16384 { self.finish(.inconclusive); return }
                if error != nil { self.finish(.inconclusive); return }
                if done {
                    let text = String(decoding: self.response, as: UTF8.self)
                    let lower = text.lowercased()
                    // This is a diagnostic, not a security decision. HTTP can be intercepted.
                    if text.hasPrefix("HTTP/1.1 200") || text.hasPrefix("HTTP/1.0 200") {
                        self.finish(lower.contains("<title>success</title>") && lower.contains("<body>success</body>") ? .reachable : .portal)
                    } else if text.hasPrefix("HTTP/1.") && lower.contains("location:") { self.finish(.portal) }
                    else { self.finish(.inconclusive) }
                } else { self.receive(identity) }
            }
        }
    }
    private func finish(_ state: InternetState) {
        let callback = completion; cancel(); callback?(state)
    }
}
