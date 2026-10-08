import Foundation
import Security

// User's login Keychain only. Never store passwords in preferences or diagnostics.
enum WiFiKeychain {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "br.com.jonasw8.Ath10kConnectivity.wifi",
         kSecAttrAccount as String: account + ":wpa2-psk-ccmp"]
    }
    static func read(_ account: String, interactive: Bool = true) throws -> String? {
        var q = query(account)
        if !interactive { q[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail }
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let code = SecItemCopyMatching(q as CFDictionary, &result)
        if code == errSecItemNotFound { return nil }
        guard code == errSecSuccess else { throw failure(code) }
        guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
            throw failure(errSecDecode)
        }
        return value
    }
    static func save(_ account: String, password: String) throws {
        let q = query(account)
        let values = [kSecValueData as String: Data(password.utf8)]
        var code = SecItemUpdate(q as CFDictionary, values as CFDictionary)
        if code == errSecItemNotFound {
            var item = q
            item[kSecValueData as String] = Data(password.utf8)
            item[kSecAttrLabel as String] = "Ath10k Connectivity Wi-Fi"
            code = SecItemAdd(item as CFDictionary, nil)
        }
        guard code == errSecSuccess else { throw failure(code) }
    }
    static func remove(_ account: String) throws {
        let code = SecItemDelete(query(account) as CFDictionary)
        guard code == errSecSuccess || code == errSecItemNotFound else { throw failure(code) }
    }
    private static func failure(_ code: OSStatus) -> NSError {
        NSError(domain: NSOSStatusErrorDomain, code: Int(code), userInfo:
            [NSLocalizedDescriptionKey: L10n.format("Keychain: %ld. Verifique a autorização de acesso do app.", Int(code))])
    }
}
