import Foundation

@main
struct LocalizationSmoke {
    static func main() {
        precondition(CommandLine.arguments.count == 2)
        let appURL = URL(fileURLWithPath: CommandLine.arguments[1])
        guard let app = Bundle(url: appURL) else { fatalError("App bundle unavailable") }
        let expected = ["en": "Networks", "pt-BR": "Redes", "es": "Redes"]
        for language in L10n.supportedLanguages {
            precondition(app.localizations.contains(language), "Missing bundle language: \(language)")
            let strings = L10n.bundle(for: language, in: app)
            precondition(L10n.text("Redes", in: strings) == expected[language])
            let arbitrarySSID = "Rede oculta %n %@ café \"测试\""
            let title = L10n.formatted("Esquecer %@?", arguments: [arbitrarySSID], in: strings)
            precondition(title.contains(arbitrarySSID), "SSID modified by localization")
            let radio = L10n.formatted("Canal %ld · %ld MHz · %ld fluxo(s)", arguments: [112, 80, 2], in: strings)
            precondition(radio.contains("112") && radio.contains("80"))
            precondition(L10n.text("Internet não verificada", in: strings) != "Internet não verificada" || language == "pt-BR")
        }
        let fallback = L10n.bundle(for: "unsupported-language", in: app)
        precondition(L10n.text("Redes", in: fallback) == "Networks")
        for (preference, expectedLanguage) in [("en-GB", "en"), ("pt-BR", "pt-BR"), ("es-MX", "es")] {
            let preferred = Bundle.preferredLocalizations(from: L10n.supportedLanguages, forPreferences: [preference])
            precondition(preferred.first == expectedLanguage)
        }
        print("PASS: native Swift Bundle lookup, regional matching, format arguments, literal SSIDs and English fallback.")
    }
}
