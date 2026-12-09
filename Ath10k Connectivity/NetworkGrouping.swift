import Foundation

// Presentation only: preserve every driver BSSID and its connection index.
// Base64 contains the raw SSID bytes, unlike a localized/display name. Hidden
// SSIDs have no shared identity until named and therefore stay per BSSID.
struct NetworkGroup: Identifiable, Equatable, Sendable {
    let id: String
    let accessPoints: [WiFiNetwork]
    let connectedBSSID: String
    var preferred: WiFiNetwork { accessPoints[0] }
    var isConnected: Bool { accessPoints.contains { $0.bssid == connectedBSSID } }
    var has2GHz: Bool { accessPoints.contains { $0.channel <= 14 } }
    var has5GHz: Bool { accessPoints.contains { $0.channel > 14 } }
}

struct NetworkSections: Equatable, Sendable {
    let known: [NetworkGroup]
    let other: [NetworkGroup]

    init(networks: [WiFiNetwork], profiles: [SavedNetwork], connectedBSSID: String) {
        let saved = Set(profiles.map(\.id))
        let priorities = Dictionary(profiles.map { ($0.id, $0.priority) }, uniquingKeysWith: max)
        let groups = Dictionary(grouping: networks, by: Self.identity).map { id, values in
            NetworkGroup(id: id, accessPoints: values.sorted { a, b in
                if (a.bssid == connectedBSSID) != (b.bssid == connectedBSSID) { return a.bssid == connectedBSSID }
                if a.signal != b.signal { return a.signal > b.signal }
                return a.bssid < b.bssid
            }, connectedBSSID: connectedBSSID)
        }
        let ordered = groups.sorted { a, b in
            if a.isConnected != b.isConnected { return a.isConnected }
            let aPriority = priorities[a.preferred.profileID] ?? 0, bPriority = priorities[b.preferred.profileID] ?? 0
            if aPriority != bPriority { return aPriority > bPriority }
            if a.preferred.signal != b.preferred.signal { return a.preferred.signal > b.preferred.signal }
            if a.preferred.name != b.preferred.name { return a.preferred.name < b.preferred.name }
            return a.id < b.id
        }
        known = ordered.filter { $0.isConnected || saved.contains($0.preferred.profileID) }
        other = ordered.filter { !$0.isConnected && !saved.contains($0.preferred.profileID) }
    }

    static func identity(_ network: WiFiNetwork) -> String {
        if network.hidden || network.credentialID.isEmpty { return "hidden:" + network.bssid }
        return "ssid:" + network.credentialID + (network.secure ? "|secure" : "|open") +
            (network.supported ? "|supported" : "|unsupported")
    }
}
