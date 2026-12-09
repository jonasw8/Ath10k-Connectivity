import Foundation

struct AgentCommand: Codable, Sendable {
    var action: String
    var bssid: String? = nil
    var name: String? = nil
    var password: String? = nil
    var remember: Bool? = nil
    var profile: SavedNetwork? = nil
    var preferences: [String: Bool]? = nil
    var enabled: Bool? = nil
    var valid: Bool {
        let allowed = ["scan", "connect", "disconnect", "cancel", "autojoin", "recover", "profile", "forget", "preferences", "wifi"]
        return allowed.contains(action) && (bssid?.utf8.count ?? 0) <= 17 && (name?.utf8.count ?? 0) <= 32 &&
            (password?.utf8.count ?? 0) <= 64 && (profile?.id.utf8.count ?? 0) <= 128 && (preferences?.count ?? 0) <= 6 &&
            (action != "wifi" || enabled != nil)
    }
}

