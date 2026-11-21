import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings.shared
    private var store: UsageStore!
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var bag = Set<AnyCancellable>()
    private var hotKey: HotKey?
    private var tick: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = UsageStore(settings: settings)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.imagePosition = .imageLeading

        let host = NSHostingController(rootView: PanelView(store: store, settings: settings, stats: store.localStats))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = false

        // Любое изменение данных или настроек → перерисовать строку меню.
        store.objectWillChange.map { _ in () }
            .merge(with: settings.objectWillChange.map { _ in () })
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.updateButton() }
            .store(in: &bag)
        settings.$hotkeyEnabled
            .sink { [weak self] on in self?.hotKey = on ? HotKey { self?.togglePopover() } : nil }
            .store(in: &bag)
        // Обратный отсчёт в строке меню.
        tick = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateButton() }
        }
        updateButton()
    }

    @objc func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
        store.refreshIfStale()
        if settings.panelTab == "tokens" { store.localStats.scanIfStale() }
    }

    private func updateButton() {
        // objectWillChange приходит до изменения — читаем состояние на следующем цикле.
        DispatchQueue.main.async { [self] in
            guard let button = statusItem.button else { return }
            let r = BarRenderer.render(store: store, settings: settings)
            button.image = r.image
            button.attributedTitle = r.title
            button.toolTip = r.tooltip
        }
    }
}

/// Отрисовка содержимого строки меню.
@MainActor
enum BarRenderer {
    struct Output { let image: NSImage?; let title: NSAttributedString; let tooltip: String }

    static func color(_ pct: Double) -> NSColor {
        switch pct {
        case ..<60: return .systemGreen
        case ..<85: return .systemOrange
        default: return .systemRed
        }
    }

    static func render(store: UsageStore, settings: Settings) -> Output {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        func plain(_ s: String) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: font]) }

        guard let s = store.snapshot else {
            let label = store.needsLogin ? tr(" Claude: sign in", " Claude: вход") : (store.error != nil ? " Claude ⚠︎" : " Claude …")
            return Output(image: symbol("gauge.with.dots.needle.0percent", color: nil), title: plain(label),
                          tooltip: store.error ?? tr("Loading…", "Загрузка…"))
        }
        let five = s.limit("five_hour"), week = s.limit("seven_day")
        let showFive = settings.barMode != "week", showWeek = settings.barMode != "five"
        let tooltip = [five.map { tr("5 hours: \(Int($0.percent.rounded()))%", "5 часов: \(Int($0.percent.rounded()))%") },
                       week.map { tr("Week: \(Int($0.percent.rounded()))%", "Неделя: \(Int($0.percent.rounded()))%") },
                       store.error].compactMap { $0 }.joined(separator: "\n")

        let title = NSMutableAttributedString()
        func countdown() {
            guard settings.showCountdown, let r = five?.resetsAt, r > Date() else { return }
            title.append(plain(" ⏱\(Fmt.compact(r.timeIntervalSinceNow))"))
        }

        if settings.barStyle == "rings" {
            let img = rings(five: showFive ? five?.percent : nil, week: showWeek ? week?.percent : nil,
                            colorize: settings.colorize)
            countdown()
            if store.error != nil { title.append(plain(" ⚠︎")) }
            return Output(image: img, title: title, tooltip: tooltip)
        }

        var parts: [(UsageLimit, String)] = []
        if showFive, let five { parts.append((five, tr("5h", "5ч"))) }
        if showWeek, let week { parts.append((week, tr("7d", "7д"))) }
        title.append(plain(" "))
        for (i, (l, label)) in parts.enumerated() {
            if i > 0 { title.append(plain(" · ")) }
            title.append(plain("\(label) "))
            var attrs: [NSAttributedString.Key: Any] = [.font: font]
            if settings.colorize && l.percent >= 60 { attrs[.foregroundColor] = color(l.percent) }
            title.append(NSAttributedString(string: "\(Int(l.percent.rounded()))%", attributes: attrs))
            if l.id == "five_hour" { countdown() }
        }
        if store.error != nil { title.append(plain(" ⚠︎")) }

        let m = store.maxPercent
        let name: String
        switch m {
        case ..<50: name = "gauge.with.dots.needle.0percent"
        case ..<80: name = "gauge.with.dots.needle.50percent"
        case ..<95: name = "gauge.with.dots.needle.67percent"
        default: name = "gauge.with.dots.needle.100percent"
        }
        return Output(image: symbol(name, color: settings.colorize ? color(m) : nil), title: title, tooltip: tooltip)
    }

    private static func symbol(_ name: String, color: NSColor?) -> NSImage? {
        guard var img = NSImage(systemSymbolName: name, accessibilityDescription: tr("Claude limits", "Лимиты Claude")) else { return nil }
        if let color, let c = img.withSymbolConfiguration(.init(paletteColors: [color])) {
            img = c
            img.isTemplate = false
        } else {
            img.isTemplate = true
        }
        return img
    }

    /// Два кольца: слева 5 часов, справа неделя.
    private static func rings(five: Double?, week: Double?, colorize: Bool) -> NSImage {
        let values = [five, week].compactMap { $0 }
        let count = max(1, values.count)
        let size = NSSize(width: CGFloat(count) * 17 + CGFloat(count - 1) * 2, height: 16)
        let img = NSImage(size: size, flipped: false) { _ in
            for (i, pct) in values.enumerated() {
                let c = NSPoint(x: 8.5 + CGFloat(i) * 19, y: 8)
                let r: CGFloat = 6.25
                let track = NSBezierPath()
                track.appendArc(withCenter: c, radius: r, startAngle: 0, endAngle: 360)
                track.lineWidth = 2.5
                NSColor.labelColor.withAlphaComponent(0.25).setStroke()
                track.stroke()
                let p = min(max(pct, 0), 100)
                guard p > 0 else { continue }
                let arc = NSBezierPath()
                arc.appendArc(withCenter: c, radius: r, startAngle: 90, endAngle: 90 - 360 * p / 100, clockwise: true)
                arc.lineWidth = 2.5
                arc.lineCapStyle = .round
                (colorize ? color(pct) : NSColor.labelColor).setStroke()
                arc.stroke()
            }
            return true
        }
        img.isTemplate = !colorize
        return img
    }
}
