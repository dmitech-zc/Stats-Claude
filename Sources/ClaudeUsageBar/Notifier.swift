import Foundation
import UserNotifications

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let d = UserDefaults.standard
    private var sent: [String] {
        get { d.stringArray(forKey: "notifiedKeys") ?? [] }
        set { d.set(Array(newValue.suffix(60)), forKey: "notifiedKeys") }
    }

    /// UNUserNotificationCenter падает, если процесс запущен не из .app-бандла.
    private var canUseUN: Bool { Bundle.main.bundleIdentifier != nil }

    func setup() {
        guard canUseUN else { return }
        let c = UNUserNotificationCenter.current()
        c.delegate = self
        c.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func send(_ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        guard canUseUN else { Self.osascript(title, body); return }
        UNUserNotificationCenter.current().add(req) { error in
            if error != nil { Self.osascript(title, body) }
        }
    }

    private static func osascript(_ title: String, _ body: String) {
        do {
            // Запасной путь, если уведомления для приложения запрещены/недоступны.
            let esc = { (s: String) in s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", "display notification \"\(esc(body))\" with title \"\(esc(title))\""]
            try? p.run()
        }
    }

    // Показывать баннер, даже если панель открыта.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    /// Сравнивает новый снимок с предыдущим и отправляет нужные уведомления.
    func process(prev: UsageSnapshot?, new: UsageSnapshot, settings: Settings) {
        guard settings.notifyEnabled else { return }
        var sent = self.sent
        for id in ["five_hour", "seven_day"] {
            guard let l = new.limit(id) else { continue }
            let name = id == "five_hour" ? tr("5-hour limit", "5-часовой лимит") : tr("Weekly limit", "Недельный лимит")
            let window = l.resetsAt.map { Int($0.timeIntervalSince1970 / 3600) } ?? 0

            // Пороги: шлём только самый высокий из впервые пересечённых.
            for th in [settings.critAt, settings.warnAt].sorted(by: >) where l.percent >= Double(th) {
                let key = "\(id)|\(th)|\(window)"
                if !sent.contains(key) {
                    let reset = l.resetsAt.map { tr(" Resets at \(Fmt.resetShort($0)).", " Сброс в \(Fmt.resetShort($0)).") } ?? ""
                    send("Claude: \(name) \(Int(l.percent.rounded()))%", tr("\(Int(l.percent.rounded()))% used.\(reset)", "Израсходовано \(Int(l.percent.rounded()))%.\(reset)"))
                    // Пометить этот и все нижние пороги, чтобы не прислать их следом.
                    for lower in [settings.critAt, settings.warnAt] where lower <= th { sent.append("\(id)|\(lower)|\(window)") }
                }
                break
            }

            // Сброс окна: дата сброса сдвинулась вперёд, а использование упало.
            if settings.notifyReset, let p = prev?.limit(id), let pr = p.resetsAt,
               pr <= new.fetchedAt.addingTimeInterval(60), p.percent >= 1, l.percent < p.percent {
                send(tr("Claude: \(name) reset", "Claude: \(name) сброшен"), id == "five_hour" ? tr("You're back to full capacity.", "Можно снова работать в полную силу.") : tr("New week — the limit is back to zero.", "Новая неделя — лимит обнулился."))
            }
        }
        self.sent = sent
    }
}

enum Fmt {
    static func resetShort(_ date: Date, now: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.dateFormat = date.timeIntervalSince(now) > 20 * 3600 ? "EE, d MMM, HH:mm" : "HH:mm"
        return f.string(from: date)
    }

    static func duration(_ secs: TimeInterval) -> String {
        let s = max(0, Int(secs))
        let d = s / 86400, h = s % 86400 / 3600, m = s % 3600 / 60
        if d > 0 { return tr("\(d)d \(h)h", "\(d) д \(h) ч") }
        if h > 0 { return tr("\(h)h \(m)m", "\(h) ч \(m) мин") }
        return tr("\(m)m", "\(m) мин")
    }

    /// Компактно для строки меню: 2:40 или 3д5ч.
    static func compact(_ secs: TimeInterval) -> String {
        let s = max(0, Int(secs))
        let d = s / 86400, h = s % 86400 / 3600, m = s % 3600 / 60
        if d > 0 { return tr("\(d)d\(h)h", "\(d)д\(h)ч") }
        return String(format: "%d:%02d", h, m)
    }

    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }
}
