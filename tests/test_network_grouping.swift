import Foundation

@main
enum NetworkGroupingTests {
    static func row(_ name: String, bssid: String, channel: Int, signal: Int = -60,
                    secure: Bool = true, supported: Bool = true, hidden: Bool = false,
                    index: Int = 0, rawSSID: Data? = nil) -> WiFiNetwork {
        let raw = rawSSID ?? Data(name.utf8)
        return WiFiNetwork(id: bssid, index: index, credentialID: hidden ? "" : raw.base64EncodedString(),
                           name: name, bssid: bssid, channel: channel, signal: signal,
                           security: secure ? "WPA2 AES" : "Open", secure: secure,
                           supported: supported, hidden: hidden)
    }
    static func profile(_ network: WiFiNetwork, priority: Int = 0) -> SavedNetwork {
        SavedNetwork(id: network.profileID, credentialID: network.credentialID, name: network.name,
                     secure: network.secure, priority: priority, lastConnected: .distantPast)
    }
    static func main() {
        let two = row("Home", bssid: "00:00:00:00:00:01", channel: 9, signal: -70, index: 7)
        let five = row("Home", bssid: "00:00:00:00:00:02", channel: 161, signal: -43, index: 42)
        let visible = NetworkSections(networks: [two, five], profiles: [], connectedBSSID: "")
        precondition(visible.known.isEmpty && visible.other.count == 1)
        precondition(visible.other[0].has2GHz && visible.other[0].has5GHz)
        precondition(visible.other[0].preferred == five)
        precondition(visible.other[0].accessPoints.map(\.index) == [42, 7])
        // An existing connection is the displayed AP even when another is stronger.
        let active = NetworkSections(networks: [two, five], profiles: [], connectedBSSID: two.bssid)
        precondition(active.known.count == 1 && active.other.isEmpty)
        precondition(active.known[0].preferred == two && active.known[0].isConnected)

        let open = row("Home", bssid: "00:00:00:00:00:03", channel: 6, secure: false)
        let unsupported = row("Home", bssid: "00:00:00:00:00:04", channel: 36, supported: false)
        let hiddenA = row("Hidden", bssid: "00:00:00:00:00:05", channel: 1, hidden: true)
        let hiddenB = row("Hidden", bssid: "00:00:00:00:00:06", channel: 44, hidden: true)
        let mixed = NetworkSections(networks: [two, five, open, unsupported, hiddenA, hiddenB], profiles: [], connectedBSSID: "")
        precondition(mixed.other.count == 5, "Security and unnamed hidden networks must remain distinct")
        precondition(mixed.other.flatMap(\.accessPoints).count == 6, "No driver BSSID may be discarded")

        // Display-equivalent SSIDs must retain their actual bytes and credentials.
        let nfc = row("Café", bssid: "00:00:00:00:00:07", channel: 11, rawSSID: Data([67,97,102,195,169]))
        let nfd = row("Cafe\u{301}", bssid: "00:00:00:00:00:08", channel: 149, rawSSID: Data([67,97,102,101,204,129]))
        let binaryA = row("Binary SSID", bssid: "00:00:00:00:00:09", channel: 1, rawSSID: Data([255]))
        let binaryB = row("Binary SSID", bssid: "00:00:00:00:00:10", channel: 36, rawSSID: Data([254]))
        let exact = NetworkSections(networks: [nfc,nfd,binaryA,binaryB], profiles: [], connectedBSSID: "")
        precondition(exact.other.count == 4)

        let strong = row("Office", bssid: "00:00:00:00:00:11", channel: 36, signal: -40)
        let saved = NetworkSections(networks: [two,five,strong], profiles: [profile(two, priority: 90),profile(strong)], connectedBSSID: "")
        precondition(saved.known.map(\.preferred.profileID) == [two.profileID,strong.profileID])
        precondition(saved.other.isEmpty)
        let reversed = NetworkSections(networks: [strong,five,two], profiles: [profile(strong),profile(two,priority:90)], connectedBSSID: "")
        precondition(saved == reversed, "Row identity/order must not depend on scan arrival order")
        let empty = NetworkSections(networks: [], profiles: [profile(two)], connectedBSSID: "")
        precondition(empty.known.isEmpty && empty.other.isEmpty)
        precondition(AgentCommand(action: "wifi", enabled: false).valid)
        precondition(AgentCommand(action: "wifi", enabled: true).valid)
        precondition(!AgentCommand(action: "wifi").valid)
        precondition(!AgentCommand(action: "unknown", enabled: true).valid)
        precondition(!AgentCommand(action: "connect", name: String(repeating: "a", count: 33)).valid)
        precondition(!AgentCommand(action: "connect", password: String(repeating: "p", count: 65)).valid)
        precondition(!AgentCommand(action: "preferences", preferences: Dictionary(uniqueKeysWithValues: (0..<7).map { (String($0), true) })).valid)
        let command = AgentCommand(action: "wifi", enabled: false)
        let encoded = try! JSONEncoder().encode(command)
        let decoded = try! JSONDecoder().decode(AgentCommand.self, from: encoded)
        precondition(decoded.valid && decoded.enabled == false)
        let wrongType = Data(#"{"action":"wifi","enabled":"false"}"#.utf8)
        precondition((try? JSONDecoder().decode(AgentCommand.self, from: wrongType)) == nil)
        print("Agent control passed: explicit Boolean, bounded fields, unknown-command rejection and Codable round trip.")
        print("Network grouping passed: dual-band retention, live BSSID, security separation, hidden/binary/Unicode SSIDs, saved priorities, stable ordering and empty scans.")
    }
}
