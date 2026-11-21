import AppKit
import Foundation
import ServiceManagement

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshot: UsageSnapshot?
    @Published private(set) var error: String?
    @Published private(set) var needsLogin = false
    @Published private(set) var isLoading = false
    @Published private(set) var nextRefresh: Date?
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    let settings: Settings
    let history = HistoryStore()
    let notifier = Notifier()
    let localStats = LocalStats()

    private var timer: Timer?
    private var statsTimer: Timer?
    private var backoff: TimeInterval = 0
    private var wakeObserver: NSObjectProtocol?

    init(settings: Settings) {
        self.settings = settings
        notifier.setup()
        refresh()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 5_000_000_000) // ждём сеть после сна
                self?.refresh()
                self?.localStats.scan()
            }
        }
        // Локальная статистика: первый проход чуть позже старта, потом раз в 10 минут.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.localStats.scan() }
        statsTimer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.localStats.scan() }
        }
    }

    // MARK: Refresh

    func refresh() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let s = try await Task.detached { try await UsageService.fetch() }.value
                let prev = snapshot
                snapshot = s
                error = nil
                needsLogin = false
                backoff = 0
                history.add(s)
                notifier.process(prev: prev, new: s, settings: settings)
                schedule(after: Self.interval(for: s))
            } catch let e as UsageError where e.isRateLimited {
                backoff = min(1800, max(e.retryAfter ?? 0, backoff == 0 ? 120 : backoff * 2))
                error = tr("API rate limit (429). Retrying in \(Fmt.duration(backoff)).", "Лимит запросов к API (429). Повтор через \(Fmt.duration(backoff)).")
                schedule(after: backoff)
            } catch let e as CredentialsError {
                switch e {
                case .notFound, .refreshFailed: needsLogin = true
                default: break
                }
                error = e.localizedDescription
                schedule(after: 600)
            } catch {
                self.error = error.localizedDescription
                schedule(after: 120)
            }
            isLoading = false
        }
    }

    /// Обновить, если данные старше `maxAge` (при открытии панели).
    func refreshIfStale(maxAge: TimeInterval = 60) {
        guard let s = snapshot else { refresh(); return }
        if Date().timeIntervalSince(s.fetchedAt) > maxAge { refresh() }
    }

    /// Чем ближе к лимиту, тем чаще опрос.
    static func interval(for s: UsageSnapshot) -> TimeInterval {
        let m = max(s.limit("five_hour")?.percent ?? 0, s.limit("seven_day")?.percent ?? 0)
        switch m {
        case 80...: return 120
        case 50...: return 300
        default: return 600
        }
    }

    private func schedule(after t: TimeInterval) {
        var delay = t
        // Проснуться сразу после сброса 5-часового окна — чтобы вовремя показать 0% и уведомить.
        if let r = snapshot?.limit("five_hour")?.resetsAt {
            let untilReset = r.timeIntervalSinceNow + 20
            if untilReset > 0, untilReset < delay { delay = untilReset }
        }
        timer?.invalidate()
        nextRefresh = Date().addingTimeInterval(delay)
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    // MARK: Actions

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            self.error = tr("Launch at login: \(error.localizedDescription)", "Автозапуск: \(error.localizedDescription)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Открывает Терминал с `claude auth login`.
    func openLogin() {
        let script = """
        tell application "Terminal"
            activate
            do script "claude auth login"
        end tell
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script]
        try? p.run()
    }

    func openUsagePage() {
        NSWorkspace.shared.open(URL(string: "https://claude.ai/settings/usage")!)
    }

    // MARK: Derived

    var maxPercent: Double {
        max(snapshot?.limit("five_hour")?.percent ?? 0, snapshot?.limit("seven_day")?.percent ?? 0)
    }

    func pace(for l: UsageLimit) -> Pace? { Pace.compute(limit: l, samples: history.samples) }
}
