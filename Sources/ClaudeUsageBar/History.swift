import Foundation

/// Один замер лимитов; хранится локально для графика и прогноза темпа.
struct Sample: Codable {
    let t: Date
    let five: Double?
    let week: Double?
}

enum AppPaths {
    static var support: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("ClaudeUsageBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

final class HistoryStore {
    private(set) var samples: [Sample] = []
    private let url = AppPaths.support.appendingPathComponent("history.json")
    private let keep: TimeInterval = 14 * 86400

    init() {
        if let data = try? Data(contentsOf: url) {
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .secondsSince1970
            samples = (try? dec.decode([Sample].self, from: data)) ?? []
        }
    }

    func add(_ s: UsageSnapshot) {
        samples.append(Sample(t: s.fetchedAt, five: s.limit("five_hour")?.percent, week: s.limit("seven_day")?.percent))
        let cutoff = Date().addingTimeInterval(-keep)
        samples.removeAll { $0.t < cutoff }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        if let data = try? enc.encode(samples) { try? data.write(to: url, options: .atomic) }
    }
}

/// Прогноз расхода лимита.
struct Pace {
    /// Сколько процентов было бы израсходовано сейчас при равномерном расходе.
    let evenPercent: Double
    /// Когда лимит закончится при текущем темпе (nil — темп нулевой).
    let exhaustAt: Date?
    /// Закончится ли раньше сброса.
    var runsOutBeforeReset: Bool { exhaustAt.map { $0 < resetsAt } ?? false }
    let resetsAt: Date
    /// true — темп посчитан по недавним замерам, false — по среднему с начала окна.
    let fromRecent: Bool

    static func compute(limit: UsageLimit, samples: [Sample], now: Date = Date()) -> Pace? {
        let window: TimeInterval
        let lookback: TimeInterval, minSpan: TimeInterval
        let value: (Sample) -> Double?
        switch limit.id {
        case "five_hour": window = 5 * 3600; lookback = 45 * 60; minSpan = 10 * 60; value = { $0.five }
        case "seven_day": window = 7 * 86400; lookback = 12 * 3600; minSpan = 3600; value = { $0.week }
        default: return nil
        }
        guard let reset = limit.resetsAt, reset > now else { return nil }
        let start = reset.addingTimeInterval(-window)
        let elapsed = max(60, now.timeIntervalSince(start))
        let even = min(100, elapsed / window * 100)
        let pct = limit.percent

        // Недавний темп: самый ранний замер в окне lookback внутри текущего окна лимита.
        var rate: Double? = nil   // % в секунду
        var fromRecent = false
        if let oldest = samples.first(where: { $0.t >= max(start, now.addingTimeInterval(-lookback)) && value($0) != nil }),
           now.timeIntervalSince(oldest.t) >= minSpan, let v = value(oldest), pct >= v {
            rate = (pct - v) / now.timeIntervalSince(oldest.t)
            fromRecent = true
        }
        if rate == nil { rate = pct / elapsed }

        var exhaust: Date? = nil
        if let r = rate, r > 1e-7 {
            exhaust = pct >= 100 ? now : now.addingTimeInterval((100 - pct) / r)
        }
        return Pace(evenPercent: even, exhaustAt: exhaust, resetsAt: reset, fromRecent: fromRecent)
    }
}
