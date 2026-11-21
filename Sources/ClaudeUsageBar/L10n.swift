import Foundation

/// Простая двуязычная локализация: строки пишутся парами прямо в коде.
/// Язык: настройка "language" (system / en / ru); system — по первому языку macOS.
enum L10n {
    private(set) static var isRussian = resolve(UserDefaults.standard.string(forKey: "language") ?? "system")

    static func apply(_ setting: String) { isRussian = resolve(setting) }

    private static func resolve(_ setting: String) -> Bool {
        switch setting {
        case "ru": return true
        case "en": return false
        default: return Locale.preferredLanguages.first?.hasPrefix("ru") ?? false
        }
    }

    static var locale: Locale { Locale(identifier: isRussian ? "ru_RU" : "en_US") }
}

func tr(_ en: String, _ ru: String) -> String { L10n.isRussian ? ru : en }
