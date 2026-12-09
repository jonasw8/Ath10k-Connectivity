import Foundation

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

