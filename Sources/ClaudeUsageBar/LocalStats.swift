import Foundation

/// Статистика токенов из локальных логов Claude Code (~/.claude/projects/**/*.jsonl)
/// и оценка стоимости по ценам API (по подписке эти деньги не списываются).
final class LocalStats: ObservableObject {
    struct Rec {
        let id: String
        let ts: Date
        let model: String
        let project: String
        let input, output, cacheW5, cacheW1h, cacheRead: Int
        let fast: Bool
        var tokens: Int { input + output + cacheW5 + cacheW1h + cacheRead }
        var cost: Double { Pricing.cost(self) }
    }

    struct Line: Identifiable { let id: String; let tokens: Int; let cost: Double }

    struct Summary {
        var cost = 0.0
        var input = 0, output = 0, cacheWrite = 0, cacheRead = 0
        var messages = 0
        var byModel: [Line] = []
        var byProject: [Line] = []
        var tokens: Int { input + output + cacheWrite + cacheRead }
    }

    struct Day: Identifiable { var id: Date { day }; let day: Date; let cost: Double }

    @Published private(set) var summaries: [String: Summary] = [:]   // today / week / month
    @Published private(set) var daily: [Day] = []                      // последние 14 дней
    @Published private(set) var scanning = false
    @Published private(set) var lastScan: Date?
    @Published private(set) var unknownModels: Set<String> = []

    private let queue = DispatchQueue(label: "ClaudeUsageBar.localstats", qos: .utility)
    private var files: [String: (offset: UInt64, recs: [Rec])] = [:]   // только на queue
    private let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
    private let horizon: TimeInterval = 31 * 86400

    func scanIfStale(maxAge: TimeInterval = 60) {
        if let l = lastScan, Date().timeIntervalSince(l) < maxAge { return }
        scan()
    }

    func scan() {
        guard !scanning else { return }
        scanning = true
        queue.async { [weak self] in
            guard let self else { return }
            let all = self.scanFiles()
            let (sums, days, unknown) = Self.aggregate(all)
            DispatchQueue.main.async {
                self.summaries = sums
                self.daily = days
                self.unknownModels = unknown
                self.lastScan = Date()
                self.scanning = false
            }
        }
    }

    // MARK: Scanning (queue)

    private func scanFiles() -> [Rec] {
        let cutoff = Date().addingTimeInterval(-horizon)
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        var seen = Set<String>()
        if let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) {
            for case let url as URL in en where url.pathExtension == "jsonl" {
                guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true,
                      let mtime = v.contentModificationDate, mtime >= cutoff else { continue }
                let path = url.path
                seen.insert(path)
                let size = UInt64(v.fileSize ?? 0)
                var st = files[path] ?? (0, [])
                if size < st.offset { st = (0, []) }            // файл перезаписан
                if size > st.offset, let (newRecs, consumed) = read(url, from: st.offset) {
                    st.recs.append(contentsOf: newRecs)
                    st.offset += consumed
                }
                files[path] = st
            }
        }
        for k in files.keys where !seen.contains(k) { files[k] = nil }

        // Дедупликация: одно сообщение API пишется в лог несколькими строками.
        var ids = Set<String>()
        var out: [Rec] = []
        for (_, st) in files {
            for r in st.recs where r.ts >= cutoff && ids.insert(r.id).inserted { out.append(r) }
        }
        return out
    }

    private static let needle = Array(#""type":"assistant""#.utf8)
    private static let needle2 = Array(#""usage""#.utf8)
    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// Читает файл с позиции `offset`, разбирает только целые строки. Возвращает записи и сколько байт обработано.
    private func read(_ url: URL, from offset: UInt64) -> ([Rec], UInt64)? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        try? fh.seek(toOffset: offset)
        guard let data = try? fh.readToEnd(), !data.isEmpty else { return nil }
        var recs: [Rec] = []
        var consumed = 0
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { return }
            let n = raw.count
            var start = 0
            Self.needle.withUnsafeBytes { n1 in
                Self.needle2.withUnsafeBytes { n2 in
                    while start < n {
                        guard let nl = memchr(base + start, 0x0A, n - start) else { break }
                        let end = base.distance(to: UnsafeRawPointer(nl))
                        let len = end - start
                        if len > 0,
                           memmem(base + start, len, n1.baseAddress, n1.count) != nil,
                           memmem(base + start, len, n2.baseAddress, n2.count) != nil,
                           let rec = parse(Data(bytes: base + start, count: len)) {
                            recs.append(rec)
                        }
                        start = end + 1
                    }
                }
            }
            consumed = start
        }
        return (recs, UInt64(consumed))
    }

    private func parse(_ line: Data) -> Rec? {
        guard let d = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              d["type"] as? String == "assistant",
              let m = d["message"] as? [String: Any],
              let model = m["model"] as? String, model.hasPrefix("claude"),
              let u = m["usage"] as? [String: Any],
              let tsStr = d["timestamp"] as? String, let ts = iso.date(from: tsStr) else { return nil }
        func i(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
        var w5 = i(u["cache_creation_input_tokens"]), w1h = 0
        if let cc = u["cache_creation"] as? [String: Any] {
            w5 = i(cc["ephemeral_5m_input_tokens"])
            w1h = i(cc["ephemeral_1h_input_tokens"])
        }
        let cwd = d["cwd"] as? String ?? ""
        let project = cwd == "/" || cwd.isEmpty ? "/" : (cwd as NSString).lastPathComponent
        let id = (m["id"] as? String ?? UUID().uuidString) + ":" + (d["requestId"] as? String ?? "")
        return Rec(id: id, ts: ts, model: model, project: project,
                   input: i(u["input_tokens"]), output: i(u["output_tokens"]),
                   cacheW5: w5, cacheW1h: w1h, cacheRead: i(u["cache_read_input_tokens"]),
                   fast: u["speed"] as? String == "fast")
    }

    // MARK: Aggregation

    private static func aggregate(_ recs: [Rec]) -> ([String: Summary], [Day], Set<String>) {
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        let starts: [String: Date] = [
            "today": today,
            "week": cal.date(byAdding: .day, value: -6, to: today)!,
            "month": cal.date(byAdding: .day, value: -29, to: today)!,
        ]
        var result: [String: Summary] = [:]
        for (key, start) in starts {
            var s = Summary()
            var models: [String: (Int, Double)] = [:], projects: [String: (Int, Double)] = [:]
            for r in recs where r.ts >= start {
                let c = r.cost
                s.cost += c
                s.input += r.input; s.output += r.output
                s.cacheWrite += r.cacheW5 + r.cacheW1h; s.cacheRead += r.cacheRead
                s.messages += 1
                let mn = Pricing.pretty(r.model)
                models[mn, default: (0, 0)].0 += r.tokens; models[mn, default: (0, 0)].1 += c
                projects[r.project, default: (0, 0)].0 += r.tokens; projects[r.project, default: (0, 0)].1 += c
            }
            s.byModel = models.map { Line(id: $0.key, tokens: $0.value.0, cost: $0.value.1) }.sorted { $0.cost > $1.cost }
            s.byProject = projects.map { Line(id: $0.key, tokens: $0.value.0, cost: $0.value.1) }.sorted { $0.cost > $1.cost }
            result[key] = s
        }
        var perDay: [Date: Double] = [:]
        for r in recs { perDay[cal.startOfDay(for: r.ts), default: 0] += r.cost }
        let days = (0..<14).reversed().map { off -> Day in
            let d = cal.date(byAdding: .day, value: -off, to: today)!
            return Day(day: d, cost: perDay[d] ?? 0)
        }
        let unknown = Set(recs.map(\.model).filter { Pricing.price(for: $0) == nil })
        return (result, days, unknown)
    }
}

/// Цены API за 1M токенов (input, output, cache read). Запись в кэш: 5 мин = 1.25× input, 1 ч = 2× input.
/// Источник — справочник Claude API, ноябрь 2026. Порядок важен: более специфичные префиксы раньше.
enum Pricing {
    struct Price { let input, output, cacheRead: Double }

    private static let table: [(String, Price)] = [
        ("claude-fable-5-2", Price(input: 8, output: 40, cacheRead: 0.20)),
        ("claude-mythos-5-2", Price(input: 8, output: 40, cacheRead: 0.20)),
        ("claude-fable-5-1", Price(input: 10, output: 50, cacheRead: 0.25)),
        ("claude-mythos-5-1", Price(input: 10, output: 50, cacheRead: 0.25)),
        ("claude-fable-5", Price(input: 10, output: 50, cacheRead: 1.0)),
        ("claude-mythos-5", Price(input: 10, output: 50, cacheRead: 1.0)),
        ("claude-opus-5-5", Price(input: 4, output: 20, cacheRead: 0.20)),
        ("claude-opus-5", Price(input: 5, output: 25, cacheRead: 0.50)),
        ("claude-opus-4-5", Price(input: 5, output: 25, cacheRead: 0.50)),
        ("claude-opus-4-6", Price(input: 5, output: 25, cacheRead: 0.50)),
        ("claude-opus-4-7", Price(input: 5, output: 25, cacheRead: 0.50)),
        ("claude-opus-4-8", Price(input: 5, output: 25, cacheRead: 0.50)),
        ("claude-opus-4", Price(input: 15, output: 75, cacheRead: 1.50)),
        ("claude-sonnet-5-5", Price(input: 2, output: 10, cacheRead: 0.10)),
        ("claude-sonnet-5", Price(input: 2, output: 10, cacheRead: 0.20)),
        ("claude-sonnet-4", Price(input: 3, output: 15, cacheRead: 0.30)),
        ("claude-haiku-5-5", Price(input: 0.10, output: 0.50, cacheRead: 0.01)),
        ("claude-haiku-4-5", Price(input: 1, output: 5, cacheRead: 0.10)),
    ]

    static func price(for model: String) -> Price? {
        let m = model.lowercased()
        return table.first { m.hasPrefix($0.0) }?.1
    }

    static func cost(_ r: LocalStats.Rec) -> Double {
        guard let p = price(for: r.model) else { return 0 }
        var c = Double(r.input) * p.input + Double(r.output) * p.output
            + Double(r.cacheW5) * p.input * 1.25 + Double(r.cacheW1h) * p.input * 2
            + Double(r.cacheRead) * p.cacheRead
        c /= 1_000_000
        return r.fast ? c * 2 : c
    }

    /// claude-opus-5-5 → Opus 5.5
    static func pretty(_ model: String) -> String {
        var parts = model.replacingOccurrences(of: "claude-", with: "").split(separator: "-").map(String.init)
        if let last = parts.last, last.count == 8, Int(last) != nil { parts.removeLast() }
        guard let family = parts.first else { return model }
        let ver = parts.dropFirst().joined(separator: ".")
        return ver.isEmpty ? family.capitalized : "\(family.capitalized) \(ver)"
    }

    static func usd(_ v: Double) -> String {
        v >= 100 ? String(format: "$%.0f", v) : String(format: "$%.2f", v)
    }

    static func tokens(_ n: Int) -> String {
        switch n {
        case 1_000_000_000...: return String(format: "%.1fB", Double(n) / 1e9)
        case 1_000_000...: return String(format: "%.1fM", Double(n) / 1e6)
        case 1_000...: return String(format: "%.0fK", Double(n) / 1e3)
        default: return "\(n)"
        }
    }
}
