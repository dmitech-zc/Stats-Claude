import Foundation

struct UsageLimit: Identifiable, Equatable {
    let id: String          // ключ из API: five_hour, seven_day, scoped_fable ...
    let title: String
    let short: String       // подпись для строки меню
    let percent: Double     // 0...100
    let resetsAt: Date?
}

struct BreakdownRow: Identifiable {
    var id: String { key }
    let key: String
    let name: String
    let share: Double           // доля в недельном расходе, %
    let percentOfLimit: Double  // сколько процентов недельного лимита
}

struct Money {
    let amount: Double
    let currency: String
    var formatted: String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = currency
        return f.string(from: NSNumber(value: amount)) ?? "\(amount) \(currency)"
    }
}

struct ExtraUsage {
    let enabled: Bool
    let used: Money?
    let limit: Money?
    let percent: Double?
}

struct UsageSnapshot {
    let limits: [UsageLimit]
    let breakdown: [BreakdownRow]
    let extra: ExtraUsage?
    let plan: String?
    let fetchedAt: Date

    func limit(_ id: String) -> UsageLimit? { limits.first { $0.id == id } }
}

enum UsageError: LocalizedError {
    case http(Int, String, retryAfter: TimeInterval?)

    var isRateLimited: Bool { if case .http(429, _, _) = self { return true }; return false }
    var retryAfter: TimeInterval? { if case .http(_, _, let r) = self { return r }; return nil }

    var errorDescription: String? {
        switch self {
        case .http(429, _, _): return tr("Too many requests (429), will retry later.", "Слишком много запросов (429), повторю позже.")
        case .http(let c, let m, _): return tr("API error \(c): \(m)", "Ошибка API \(c): \(m)")
        }
    }
}

enum UsageService {
    static let url = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    /// Порядок и названия известных лимитов; неизвестные показываются после них.
    private static var known: [(key: String, title: String, short: String)] { [
        ("five_hour", tr("5-hour limit", "5-часовой лимит"), tr("5h", "5ч")),
        ("seven_day", tr("Weekly limit", "Недельный лимит"), tr("7d", "7д")),
        ("seven_day_opus", tr("Week · Opus", "Неделя · Opus"), "Op"),
        ("seven_day_sonnet", tr("Week · Sonnet", "Неделя · Sonnet"), "So"),
        ("seven_day_oauth_apps", tr("Week · OAuth apps", "Неделя · OAuth-приложения"), "App"),
    ] }

    static func fetch() async throws -> UsageSnapshot {
        var creds = try await CredentialStore.valid()
        var (data, resp) = try await get(token: creds.accessToken)
        if resp?.statusCode == 401 {
            creds = try await CredentialStore.valid(forceRefresh: true)
            (data, resp) = try await get(token: creds.accessToken)
        }
        let code = resp?.statusCode ?? 0
        guard code == 200 else {
            let msg = String(decoding: data.prefix(200), as: UTF8.self)
            let retry = (resp?.value(forHTTPHeaderField: "Retry-After")).flatMap(TimeInterval.init)
            throw UsageError.http(code, msg, retryAfter: retry)
        }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UsageError.http(code, tr("unexpected response", "непонятный ответ"), retryAfter: nil)
        }
        return UsageSnapshot(
            limits: parseLimits(root),
            breakdown: parseBreakdown(root),
            extra: parseExtra(root),
            plan: creds.subscriptionType,
            fetchedAt: Date()
        )
    }

    private static func get(token: String) async throws -> (Data, HTTPURLResponse?) {
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("ClaudeUsageBar/1.1", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        return (data, resp as? HTTPURLResponse)
    }

    // MARK: Parsing

    static func parseLimits(_ root: [String: Any]) -> [UsageLimit] {
        var result: [UsageLimit] = []
        for (key, value) in root {
            guard let obj = value as? [String: Any],
                  let util = (obj["utilization"] as? NSNumber)?.doubleValue,
                  obj["resets_at"] != nil else { continue }   // extra_usage тоже имеет utilization
            let meta = known.first { $0.key == key }
            result.append(UsageLimit(
                id: key,
                title: meta?.title ?? key.replacingOccurrences(of: "_", with: " ").capitalized,
                short: meta?.short ?? String(key.prefix(3)),
                percent: util,
                resetsAt: (obj["resets_at"] as? String).flatMap(parseDate)
            ))
        }
        // Недельные лимиты по отдельным моделям приходят в массиве `limits` (kind = weekly_scoped).
        for item in root["limits"] as? [[String: Any]] ?? [] {
            guard item["kind"] as? String == "weekly_scoped",
                  let pct = (item["percent"] as? NSNumber)?.doubleValue,
                  let model = ((item["scope"] as? [String: Any])?["model"] as? [String: Any])?["display_name"] as? String
            else { continue }
            let id = "scoped_" + model.lowercased()
            guard !result.contains(where: { $0.id == id }) else { continue }
            result.append(UsageLimit(
                id: id, title: tr("Week · \(model)", "Неделя · \(model)"), short: String(model.prefix(2)),
                percent: pct, resetsAt: (item["resets_at"] as? String).flatMap(parseDate)
            ))
        }
        let order = known.map(\.key)
        return result.sorted {
            (order.firstIndex(of: $0.id) ?? 99, $0.id) < (order.firstIndex(of: $1.id) ?? 99, $1.id)
        }
    }

    private static var sourceNames: [String: String] { ["claude_code": "Claude Code", "chat": tr("Chats", "Чаты"), "cowork": "Cowork", "other": tr("Other", "Другое")] }

    static func parseBreakdown(_ root: [String: Any]) -> [BreakdownRow] {
        let rows = (root["seven_day_breakdown"] as? [String: Any])?["rows"] as? [[String: Any]] ?? []
        return rows.compactMap { r in
            guard let key = r["key"] as? String else { return nil }
            return BreakdownRow(
                key: key,
                name: sourceNames[key] ?? (r["display_name"] as? String ?? key),
                share: (r["percent"] as? NSNumber)?.doubleValue ?? 0,
                percentOfLimit: (r["percent_of_limit"] as? NSNumber)?.doubleValue ?? 0
            )
        }
    }

    private static func money(_ v: Any?) -> Money? {
        guard let o = v as? [String: Any],
              let minor = (o["amount_minor"] as? NSNumber)?.doubleValue else { return nil }
        let exp = (o["exponent"] as? NSNumber)?.intValue ?? 2
        return Money(amount: minor / pow(10, Double(exp)), currency: o["currency"] as? String ?? "USD")
    }

    static func parseExtra(_ root: [String: Any]) -> ExtraUsage? {
        let spend = root["spend"] as? [String: Any]
        let extra = root["extra_usage"] as? [String: Any]
        guard spend != nil || extra != nil else { return nil }
        let enabled = (spend?["enabled"] as? Bool) ?? (extra?["is_enabled"] as? Bool) ?? false
        return ExtraUsage(
            enabled: enabled,
            used: money(spend?["used"]),
            limit: money(spend?["limit"]),
            percent: (spend?["percent"] as? NSNumber)?.doubleValue
        )
    }

    static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}
