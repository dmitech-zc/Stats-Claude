import Charts
import SwiftUI

func limitColor(_ pct: Double) -> Color {
    switch pct {
    case ..<60: return .green
    case ..<85: return .orange
    default: return .red
    }
}

struct PanelView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var settings: Settings
    @ObservedObject var stats: LocalStats

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(tr("Claude limits", "Лимиты Claude")).font(.headline)
                if let plan = store.snapshot?.plan {
                    Text(plan.capitalized)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.18)))
                }
                Spacer()
                Button { store.refresh(); stats.scan() } label: {
                    if store.isLoading { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") }
                }
                .buttonStyle(.borderless)
                .keyboardShortcut("r")
                .help(tr("Refresh (⌘R)", "Обновить (⌘R)"))
            }

            Picker("", selection: $settings.panelTab) {
                Text(tr("Limits", "Лимиты")).tag("limits")
                Text(tr("History", "История")).tag("history")
                Text(tr("Tokens", "Токены")).tag("tokens")
                Text(tr("Settings", "Настройки")).tag("settings")
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch settings.panelTab {
            case "history": HistoryTab(store: store, settings: settings)
            case "tokens": TokensTab(stats: stats, settings: settings)
            case "settings": SettingsTab(store: store, settings: settings)
            default: LimitsTab(store: store)
            }

            Divider()
            HStack {
                Button(tr("Open claude.ai/usage", "Открыть claude.ai/usage")) { store.openUsagePage() }
                    .buttonStyle(.link)
                    .font(.caption)
                Spacer()
                Text("⌥⌘U").font(.caption).foregroundStyle(.tertiary)
                Button(tr("Quit", "Выход")) { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
                    .font(.caption)
            }
        }
        .padding(16)
        .frame(width: 360)
    }
}

// MARK: - Лимиты

struct LimitsTab: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.needsLogin {
                VStack(alignment: .leading, spacing: 6) {
                    Label(tr("Claude Code is not signed in", "Claude Code не авторизован"), systemImage: "person.crop.circle.badge.exclamationmark")
                        .font(.subheadline.weight(.semibold))
                    Text(tr("The app uses the Claude Code CLI sign-in.", "Приложение берёт данные из входа Claude Code CLI."))
                        .font(.caption).foregroundStyle(.secondary)
                    Button(tr("Sign in to Claude Code", "Войти в Claude Code")) { store.openLogin() }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
            }

            if let s = store.snapshot {
                TimelineView(.periodic(from: .now, by: 30)) { ctx in
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(s.limits) { l in
                            VStack(alignment: .leading, spacing: 5) {
                                LimitRow(limit: l, now: ctx.date)
                                if let p = store.pace(for: l) { PaceRow(limit: l, pace: p) }
                                if l.id == "seven_day", !s.breakdown.isEmpty { BreakdownView(rows: s.breakdown) }
                            }
                        }
                    }
                }
                if let e = s.extra { ExtraRow(extra: e) }
            } else if store.error == nil {
                HStack { ProgressView().controlSize(.small); Text(tr("Loading…", "Загрузка…")).foregroundStyle(.secondary) }
            }

            if let err = store.error {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 4) {
                if let t = store.snapshot?.fetchedAt { Text(tr("Updated at \(Fmt.time(t))", "Обновлено в \(Fmt.time(t))")) }
                if let n = store.nextRefresh { Text(tr("· next at \(Fmt.time(n))", "· следующее в \(Fmt.time(n))")) }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct LimitRow: View {
    let limit: UsageLimit
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(limit.title).font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Int(limit.percent.rounded()))%")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(limitColor(limit.percent))
            }
            // Своя полоса: системный ProgressView теряет цвет, когда окно неактивно.
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.1))
                    Capsule().fill(limitColor(limit.percent))
                        .frame(width: max(limit.percent > 0 ? 4 : 0, g.size.width * min(limit.percent, 100) / 100))
                }
            }
            .frame(height: 6)
            if let r = limit.resetsAt {
                Text(tr("Resets in \(Fmt.duration(r.timeIntervalSince(now))) · \(Fmt.resetShort(r, now: now))", "Сброс через \(Fmt.duration(r.timeIntervalSince(now))) · \(Fmt.resetShort(r, now: now))"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct PaceRow: View {
    let limit: UsageLimit
    let pace: Pace

    var body: some View {
        let diff = limit.percent - pace.evenPercent
        VStack(alignment: .leading, spacing: 2) {
            Text(diff >= 0
                 ? tr("Pace: \(Int(diff.rounded())) pts faster than even", "Темп: на \(Int(diff.rounded())) п.п. быстрее равномерного")
                 : tr("Pace: \(Int((-diff).rounded())) pts slower than even", "Темп: на \(Int((-diff).rounded())) п.п. медленнее равномерного"))
            if let ex = pace.exhaustAt, pace.runsOutBeforeReset {
                Label(limit.percent >= 100 ? tr("Limit reached", "Лимит исчерпан") : tr("At this pace it runs out at \(Fmt.resetShort(ex))", "При текущем темпе закончится в \(Fmt.resetShort(ex))"),
                      systemImage: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
            } else {
                Label(tr("At this pace it lasts until reset", "При текущем темпе хватит до сброса"), systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .help(pace.fromRecent ? tr("Pace from recent samples", "Темп по замерам за последнее время") : tr("Pace from the average since the window started", "Темп по среднему с начала окна"))
    }
}

struct BreakdownView: View {
    let rows: [BreakdownRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(tr("What the week is made of", "Из чего состоит неделя")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            ForEach(rows.filter { $0.share > 0 || $0.percentOfLimit > 0 }) { r in
                HStack(spacing: 6) {
                    Text(r.name).frame(width: 90, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(Color.accentColor.opacity(0.7))
                            .frame(width: max(2, g.size.width * r.share / 100))
                    }
                    .frame(height: 5)
                    Text(tr("\(Int(r.share.rounded()))% · \(Int(r.percentOfLimit.rounded()))% of lim.", "\(Int(r.share.rounded()))% · \(Int(r.percentOfLimit.rounded()))% лим."))
                        .monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 100, alignment: .trailing)
                }
                .font(.caption)
            }
        }
        .padding(.top, 2)
    }
}

struct ExtraRow: View {
    let extra: ExtraUsage

    var body: some View {
        HStack {
            Image(systemName: "creditcard")
            if extra.enabled {
                let used = extra.used?.formatted ?? "—"
                let limit = extra.limit.map { tr(" of \($0.formatted)", " из \($0.formatted)") } ?? ""
                Text("Extra usage: \(used)\(limit)")
                if let p = extra.percent { Spacer(); Text("\(Int(p.rounded()))%").monospacedDigit() }
            } else {
                Text(tr("Extra usage is off", "Extra usage выключен"))
            }
        }
        .font(.caption).foregroundStyle(.secondary)
    }
}

// MARK: - История

struct HistoryTab: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var settings: Settings

    private struct Point: Identifiable {
        let id = UUID()
        let t: Date
        let v: Double
        let series: String
    }

    var body: some View {
        let span: TimeInterval = settings.historyRange == "week" ? 7 * 86400 : 86400
        let from = Date().addingTimeInterval(-span)
        let samples = store.history.samples.filter { $0.t >= from }
        let points = samples.flatMap { s -> [Point] in
            [s.five.map { Point(t: s.t, v: $0, series: tr("5 hours", "5 часов")) },
             s.week.map { Point(t: s.t, v: $0, series: tr("Week", "Неделя")) }].compactMap { $0 }
        }

        VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $settings.historyRange) {
                Text(tr("24 hours", "24 часа")).tag("day")
                Text(tr("7 days", "7 дней")).tag("week")
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if samples.count < 2 {
                Text(tr("Collecting history: one sample per refresh (every 2–10 minutes). The chart appears after a few samples.", "История копится: замер при каждом обновлении (раз в 2–10 минут). График появится после нескольких замеров."))
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 160, alignment: .center)
            } else {
                Chart(points) { p in
                    LineMark(x: .value(tr("Time", "Время"), p.t), y: .value("%", p.v))
                        .foregroundStyle(by: .value(tr("Limit", "Лимит"), p.series))
                        .interpolationMethod(.stepEnd)
                }
                .chartYScale(domain: 0...100)
                .chartXScale(domain: from...Date())
                .chartForegroundStyleScale([tr("5 hours", "5 часов"): Color.blue, tr("Week", "Неделя"): Color.purple])
                .frame(height: 180)
                Text(tr("\(samples.count) samples. Kept for 14 days.", "Замеров: \(samples.count). Хранится 14 дней."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Токены

struct TokensTab: View {
    @ObservedObject var stats: LocalStats
    @ObservedObject var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $settings.tokensPeriod) {
                Text(tr("Today", "Сегодня")).tag("today")
                Text(tr("7 days", "7 дней")).tag("week")
                Text(tr("30 days", "30 дней")).tag("month")
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if let s = stats.summaries[settings.tokensPeriod] {
                HStack(alignment: .firstTextBaseline) {
                    Text(Pricing.usd(s.cost)).font(.title2.weight(.semibold)).monospacedDigit()
                    Text(tr("≈ at API prices", "≈ по ценам API")).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(tr("\(Pricing.tokens(s.tokens)) tok · \(s.messages) replies", "\(Pricing.tokens(s.tokens)) ток. · \(s.messages) отв."))
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                Text(tr("input \(Pricing.tokens(s.input)) · output \(Pricing.tokens(s.output)) · cache write \(Pricing.tokens(s.cacheWrite)) · cache read \(Pricing.tokens(s.cacheRead))", "вход \(Pricing.tokens(s.input)) · выход \(Pricing.tokens(s.output)) · кэш запись \(Pricing.tokens(s.cacheWrite)) · кэш чтение \(Pricing.tokens(s.cacheRead))"))
                    .font(.caption2).foregroundStyle(.secondary)

                if !s.byModel.isEmpty {
                    Section(tr("Models", "Модели")) { lines(s.byModel, limit: 5) }
                    Section(tr("Projects", "Проекты")) { lines(s.byProject, limit: 6) }
                }

                Text(tr("Last 14 days", "Последние 14 дней")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Chart(stats.daily) { d in
                    BarMark(x: .value(tr("Day", "День"), d.day, unit: .day), y: .value("$", d.cost))
                        .foregroundStyle(Color.accentColor.gradient)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 3)) {
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .frame(height: 90)
            }

            HStack(spacing: 6) {
                if stats.scanning {
                    ProgressView().controlSize(.small)
                    Text(tr("Reading Claude Code logs…", "Читаю логи Claude Code…"))
                } else if let l = stats.lastScan {
                    Text(tr("Logs read at \(Fmt.time(l)). Your subscription is not charged this amount.", "Логи прочитаны в \(Fmt.time(l)). Подписка эти деньги не списывает."))
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            if !stats.unknownModels.isEmpty {
                let unknownList = stats.unknownModels.sorted().joined(separator: ", ")
                Text(tr("No prices for: \(unknownList)", "Нет цен для: \(unknownList)"))
                    .font(.caption2).foregroundStyle(.orange)
            }
        }
        .onAppear { stats.scanIfStale() }
    }

    @ViewBuilder
    private func lines(_ items: [LocalStats.Line], limit: Int) -> some View {
        let total = max(items.reduce(0) { $0 + $1.cost }, 0.0001)
        VStack(spacing: 3) {
            ForEach(items.prefix(limit)) { l in
                HStack(spacing: 6) {
                    Text(l.id).lineLimit(1).truncationMode(.middle).frame(width: 120, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(Color.accentColor.opacity(0.6))
                            .frame(width: max(2, g.size.width * l.cost / total))
                    }
                    .frame(height: 5)
                    Text(Pricing.tokens(l.tokens)).foregroundStyle(.secondary).frame(width: 48, alignment: .trailing)
                    Text(Pricing.usd(l.cost)).frame(width: 56, alignment: .trailing)
                }
                .font(.caption).monospacedDigit()
            }
        }
    }
}

private struct Section<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            content
        }
    }
}

// MARK: - Настройки

struct SettingsTab: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            group(tr("Menu bar", "Строка меню")) {
                Picker(tr("Show", "Показывать"), selection: $settings.barMode) {
                    Text(tr("5h + week", "5ч + неделя")).tag("both")
                    Text(tr("5h", "5ч")).tag("five")
                    Text(tr("Week", "Неделя")).tag("week")
                }
                Picker(tr("Style", "Стиль"), selection: $settings.barStyle) {
                    Text(tr("Percent", "Проценты")).tag("text")
                    Text(tr("Rings", "Кольца")).tag("rings")
                }
                Toggle(tr("Color by usage (green → red)", "Цвет по заполнению (зелёный → красный)"), isOn: $settings.colorize)
                Toggle(tr("Time until 5h reset", "Время до сброса 5ч"), isOn: $settings.showCountdown)
            }

            group(tr("Notifications", "Уведомления")) {
                Toggle(tr("Warn about limits", "Предупреждать о лимитах"), isOn: $settings.notifyEnabled)
                Stepper(tr("First: \(settings.warnAt)%", "Первое: \(settings.warnAt)%"), value: $settings.warnAt, in: 50...95, step: 5)
                    .disabled(!settings.notifyEnabled)
                Stepper(tr("Second: \(settings.critAt)%", "Второе: \(settings.critAt)%"), value: $settings.critAt, in: 55...100, step: 5)
                    .disabled(!settings.notifyEnabled)
                Toggle(tr("Notify when a limit resets", "Сообщать о сбросе лимита"), isOn: $settings.notifyReset)
                    .disabled(!settings.notifyEnabled)
                Button(tr("Test notification", "Тестовое уведомление")) {
                    store.notifier.send("Claude Usage Bar", tr("Notifications work.", "Уведомления работают."))
                }
            }

            group(tr("Other", "Прочее")) {
                Picker(tr("Language", "Язык"), selection: $settings.language) {
                    Text(tr("System", "Системный")).tag("system")
                    Text("English").tag("en")
                    Text("Русский").tag("ru")
                }
                Toggle(tr("Hotkey ⌥⌘U", "Горячая клавиша ⌥⌘U"), isOn: $settings.hotkeyEnabled)
                Toggle(tr("Launch at login", "Запускать при входе"), isOn: Binding(
                    get: { store.launchAtLogin },
                    set: { store.setLaunchAtLogin($0) }
                ))
            }
        }
        .toggleStyle(.checkbox)
        .font(.callout)
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
    }
}
