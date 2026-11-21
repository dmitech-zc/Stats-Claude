import Foundation

/// Пользовательские настройки (UserDefaults). ObservableObject вместо @AppStorage/@State,
/// т.к. в Command Line Tools нет плагина SwiftUI-макросов.
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    /// Что показывать в строке меню: both / five / week.
    @Published var barMode: String { didSet { d.set(barMode, forKey: "barMode") } }
    /// Стиль: text — иконка + проценты, rings — два кольца.
    @Published var barStyle: String { didSet { d.set(barStyle, forKey: "barStyle") } }
    @Published var colorize: Bool { didSet { d.set(colorize, forKey: "colorize") } }
    @Published var showCountdown: Bool { didSet { d.set(showCountdown, forKey: "showCountdown") } }

    @Published var notifyEnabled: Bool { didSet { d.set(notifyEnabled, forKey: "notifyEnabled") } }
    @Published var warnAt: Int { didSet { d.set(warnAt, forKey: "warnAt") } }
    @Published var critAt: Int { didSet { d.set(critAt, forKey: "critAt") } }
    @Published var notifyReset: Bool { didSet { d.set(notifyReset, forKey: "notifyReset") } }

    @Published var hotkeyEnabled: Bool { didSet { d.set(hotkeyEnabled, forKey: "hotkeyEnabled") } }
    /// Язык интерфейса: system / en / ru.
    @Published var language: String { didSet { d.set(language, forKey: "language"); L10n.apply(language) } }

    // Состояние панели
    @Published var panelTab: String { didSet { d.set(panelTab, forKey: "panelTab") } }
    @Published var historyRange: String { didSet { d.set(historyRange, forKey: "historyRange") } }
    @Published var tokensPeriod: String { didSet { d.set(tokensPeriod, forKey: "tokensPeriod") } }

    private init() {
        d.register(defaults: [
            "barMode": "both", "barStyle": "text", "colorize": true, "showCountdown": false,
            "notifyEnabled": true, "warnAt": 80, "critAt": 95, "notifyReset": true,
            "hotkeyEnabled": true, "language": "system",
            "panelTab": "limits", "historyRange": "day", "tokensPeriod": "today",
        ])
        barMode = d.string(forKey: "barMode")!
        barStyle = d.string(forKey: "barStyle")!
        colorize = d.bool(forKey: "colorize")
        showCountdown = d.bool(forKey: "showCountdown")
        notifyEnabled = d.bool(forKey: "notifyEnabled")
        warnAt = d.integer(forKey: "warnAt")
        critAt = d.integer(forKey: "critAt")
        notifyReset = d.bool(forKey: "notifyReset")
        hotkeyEnabled = d.bool(forKey: "hotkeyEnabled")
        language = d.string(forKey: "language")!
        panelTab = d.string(forKey: "panelTab")!
        historyRange = d.string(forKey: "historyRange")!
        tokensPeriod = d.string(forKey: "tokensPeriod")!
    }
}
