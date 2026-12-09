import SwiftUI

/// Tłumaczenia gry. Teksty są w Resources/translations.json, generowanym przez tools/translations.py.
/// Język: wybrany w ustawieniach albo język systemu; gdy nie jest obsługiwany – angielski.
final class L10n: @unchecked Sendable {
    static let shared = L10n()

    /// Obsługiwane języki (kod → nazwa w tym języku), w kolejności na liście wyboru.
    struct Language: Identifiable, Hashable {
        let code: String
        let name: String
        var id: String { code }
    }

    static let languages: [Language] = [
        ("en", "English"), ("de", "Deutsch"), ("fr", "Français"), ("es", "Español"), ("it", "Italiano"),
        ("pt", "Português"), ("nl", "Nederlands"), ("pl", "Polski"), ("sv", "Svenska"), ("cs", "Čeština"),
        ("uk", "Українська"), ("tr", "Türkçe"), ("ja", "日本語"), ("ko", "한국어"), ("zh", "简体中文")
    ].map { Language(code: $0.0, name: $0.1) }
    static let fallback = "en"
    static let preferenceKey = "blocknova.language"

    private let lock = NSLock()
    private let tables: [String: [String: String]]
    private var current: String

    private init() {
        if let url = Bundle.main.url(forResource: "translations", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([String: [String: String]].self, from: data) {
            tables = decoded
        } else {
            tables = [:]
        }
        current = Self.resolve(UserDefaults.standard.string(forKey: Self.preferenceKey) ?? "")
    }

    /// Kod języka, który faktycznie jest używany.
    var code: String {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    /// Zmienia język. Pusty kod = język systemu.
    func setPreference(_ choice: String) {
        UserDefaults.standard.set(choice, forKey: Self.preferenceKey)
        let resolved = Self.resolve(choice)
        lock.lock(); current = resolved; lock.unlock()
    }

    var preference: String { UserDefaults.standard.string(forKey: Self.preferenceKey) ?? "" }

    func text(_ key: String) -> String {
        let lang = code
        return tables[lang]?[key] ?? tables[Self.fallback]?[key] ?? key
    }

    static func resolve(_ choice: String) -> String {
        let codes = Set(languages.map { $0.code })
        if codes.contains(choice) { return choice }
        for id in Locale.preferredLanguages {
            let base = id.split(separator: "-").first.map { String($0).lowercased() } ?? ""
            if codes.contains(base) { return base }
        }
        return fallback
    }
}

/// Przetłumaczony tekst. Argumenty wstawiane są w miejsca {nazwa}; liczby całkowite formatowane wg regionu.
func tr(_ key: String, _ args: [String: Any] = [:]) -> String {
    var s = L10n.shared.text(key)
    for (name, value) in args {
        let text: String
        if let i = value as? Int { text = i.formatted() } else { text = "\(value)" }
        s = s.replacingOccurrences(of: "{\(name)}", with: text)
    }
    return s
}

/// Obserwowany język – zmiana przebudowuje cały interfejs.
@MainActor
final class LanguageStore: ObservableObject {
    static let shared = LanguageStore()

    @Published private(set) var code: String = L10n.shared.code
    @Published private(set) var preference: String = L10n.shared.preference

    var locale: Locale { Locale(identifier: code == "zh" ? "zh-Hans" : code) }

    func choose(_ choice: String) {
        L10n.shared.setPreference(choice)
        preference = choice
        code = L10n.shared.code
    }
}
