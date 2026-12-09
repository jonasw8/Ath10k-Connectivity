import Foundation

// Active connection metadata, separate from scan results and grouped bands.
// Never infer HT/VHT from band or width alone: legacy and VHT20 both exist.
struct ActiveRadio: Codable, Equatable, Sendable {
    var channel = 0
    var widthMHz = 0
    var phy = ""

    var band: String? {
        if (1...14).contains(channel) { return L10n.text("2,4 GHz") }
        if (30...196).contains(channel) { return "5 GHz" }
        return nil
    }
    var mode: String? {
        if phy == "legacy" { return widthMHz == 20 ? L10n.text("Legado") : nil }
        let parts = phy.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[1] == "1SS" || parts[1] == "2SS" else { return nil }
        let value = String(parts[0])
        switch value {
        case "HT20", "VHT20": guard widthMHz == 20 else { return nil }
        case "HT40", "VHT40": guard widthMHz == 40 else { return nil }
        case "VHT80": guard widthMHz == 80 else { return nil }
        default: return nil
        }
        if value.hasPrefix("VHT"), (1...14).contains(channel) { return nil }
        return value
    }
    var summary: String {
        var values: [String] = []
        if let band { values.append(band) }
        if let mode { values.append(mode) }
        if [20, 40, 80, 160].contains(widthMHz) { values.append("\(widthMHz) MHz") }
        return values.isEmpty ? L10n.text("Banda e largura indisponíveis") : values.joined(separator: " · ")
    }
}
