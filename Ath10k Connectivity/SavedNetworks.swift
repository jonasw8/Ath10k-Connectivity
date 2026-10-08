import Foundation

struct SavedNetwork: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var credentialID: String
    var name: String
    var secure: Bool
    var autoJoin = true
    var priority = 0
    var lastConnected: Date
    var hiddenBSSID: String? = nil
}

@MainActor
final class SavedNetworks {
    private let key = "Ath10k.savedNetworks.v1"
    private(set) var items: [SavedNetwork]
    init() {
        items = UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode([SavedNetwork].self, from: $0) } ?? []
    }
    func remember(_ network: WiFiNetwork) {
        if let i = items.firstIndex(where: { $0.id == network.profileID }) {
            items[i].lastConnected = Date(); items[i].name = network.name
            if network.hidden { items[i].hiddenBSSID = network.bssid }
        } else {
            items.append(SavedNetwork(id: network.profileID, credentialID: network.credentialID,
                                      name: network.name, secure: network.secure, lastConnected: Date(),
                                      hiddenBSSID: network.hidden ? network.bssid : nil))
        }
        persist()
    }
    func update(_ profile: SavedNetwork) {
        guard let i = items.firstIndex(where: { $0.id == profile.id }) else { return }
        items[i] = profile; persist()
    }
    func forget(_ id: String) { items.removeAll { $0.id == id }; persist() }
    private func persist() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: key) }
    }
}
