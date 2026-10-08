import Foundation

// User-facing strings only. SSIDs, credential identifiers, XPC commands and
// driver error identifiers retain their original bytes and meaning.
enum L10n {
    static let supportedLanguages = ["en", "pt-BR", "es"]
    static let language: String = {
        if let inherited = ProcessInfo.processInfo.environment["ATH10K_APP_LANGUAGE"],
           supportedLanguages.contains(inherited) { return inherited }
        return Bundle.main.preferredLocalizations.first(where: supportedLanguages.contains) ?? "en"
    }()
    private static let resourceBundle = bundle(for: language)

    static func bundle(for language: String, in root: Bundle = .main) -> Bundle {
        let effective = supportedLanguages.contains(language) ? language : "en"
        guard let path = root.path(forResource: effective, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return root }
        return bundle
    }
    static func text(_ key: String, in bundle: Bundle? = nil) -> String {
        (bundle ?? resourceBundle).localizedString(forKey: key, value: nil, table: "Localizable")
    }
    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        formatted(key, arguments: arguments, in: resourceBundle)
    }
    static func formatted(_ key: String, arguments: [CVarArg], in bundle: Bundle) -> String {
        String(format: text(key, in: bundle), locale: Locale.current, arguments: arguments)
    }
}
