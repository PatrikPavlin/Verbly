import AppKit
import SwiftUI

/// Settings > Stats: time saved, words, speed, streak, a chart, top apps and the share card.
struct StatsSettingsView: View {
    @ObservedObject var store: StatsStore

    @AppStorage(SettingsKey.typingSpeed) private var typingSpeed = DictationStats.defaultTypingSpeed
    @AppStorage(SettingsKey.countStats) private var countStats = true
    @State private var range: DictationStats.Range = .month
    @State private var confirmReset = false
    /// What a share button just did, shown under the buttons.
    @State private var shareMessage: String?

    private static let shownApps = 5

    var body: some View {
        Group {
            if store.stats.isEmpty {
                emptyCard
            } else {
                Picker("Range", selection: $range) {
                    ForEach(DictationStats.Range.allCases) { range in
                        Text(range.title).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .onChange(of: range) { shareMessage = nil }

                let sum = store.stats.summary(range)
                if sum.words == 0 {
                    SettingsCard {
                        note("Nothing dictated in the \(range.title.lowercased()).", symbol: "moon.zzz")
                    }
                } else {
                    numbers(sum)
                    StatsChart(bars: store.stats.bars(range))
                    if !sum.apps.isEmpty { topApps(sum) }
                    shareCard
                }
            }
            if let error = store.saveError {
                ErrorNote(text: error)
            }
            options
            PrivacyNote(text: "Only numbers and app names are kept, on your Mac. Never what you said.")
        }
    }

    // MARK: Numbers

    private var emptyCard: some View {
        SettingsCard {
            note(countStats
                 ? "No stats yet. Dictate something, and your words and the time you saved show up here."
                 : "Stats are off. Turn on Count my dictations to start.",
                 symbol: "chart.bar")
        }
    }

    private func note(_ text: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(Theme.tertiaryText)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
    }

    @ViewBuilder
    private func numbers(_ sum: DictationStats.Summary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Time saved")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
            Text(DictationStats.format(seconds: sum.secondsSaved(typingSpeed: typingSpeed)))
                .font(.system(size: 44, weight: .bold))
                .tracking(-1)
            Text("compared with typing \(typingSpeed) words a minute")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .insetCard()
        .accessibilityElement(children: .combine)

        let streak = store.stats.currentStreak()
        HStack(spacing: 10) {
            StatTile(title: "Words", value: DictationStats.format(sum.words),
                     caption: "in \(DictationStats.format(sum.dictations)) \(sum.dictations == 1 ? "dictation" : "dictations")")
            StatTile(title: "Speaking speed", value: sum.speakingSpeed.map(DictationStats.format) ?? "–",
                     caption: "words a minute")
            StatTile(title: "Streak", value: DictationStats.days(streak),
                     caption: "best: \(DictationStats.days(store.stats.longestStreak()))")
        }
    }

    // MARK: Top apps

    @ViewBuilder
    private func topApps(_ sum: DictationStats.Summary) -> some View {
        SectionLabel("Top apps")
        SettingsCard {
            ForEach(Array(sum.apps.prefix(Self.shownApps).enumerated()), id: \.element.id) { index, app in
                if index > 0 { CardDivider() }
                AppRow(app: app, share: Double(app.words) / Double(max(1, sum.apps[0].words)))
            }
        }
    }

    // MARK: Share card

    @ViewBuilder
    private var shareCard: some View {
        let content = ShareCardContent(stats: store.stats, range: range, typingSpeed: typingSpeed)
        SectionLabel("Share card")
        ShareCardPreview(content: content)
        HStack(spacing: 8) {
            Button {
                show(ShareCardExport.copy(content), "Copied. Paste it anywhere with Cmd+V.")
            } label: {
                Label("Copy Image", systemImage: "doc.on.doc")
            }
            .buttonStyle(.softProminent)
            Button {
                ShareCardExport.save(content) { shareMessage = $0 }
            } label: {
                Label("Save Image…", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.soft)
            Spacer(minLength: 0)
            Button("Post on X") {
                show(ShareCardExport.post(content, to: .x),
                     "The card is copied. Paste it into your post on X with Cmd+V.")
            }
            .buttonStyle(.soft)
            Button("Post on Reddit") {
                show(ShareCardExport.post(content, to: .reddit),
                     "The card is copied. Paste it into your Reddit post with Cmd+V, or save the image and upload it.")
            }
            .buttonStyle(.soft)
        }
        Footnote(shareMessage ?? "App names are never on the card. Nothing is posted until you do it yourself.")
    }

    private func show(_ worked: Bool, _ message: String) {
        shareMessage = worked ? message : ShareCardExport.failed
    }

    // MARK: Options

    @ViewBuilder
    private var options: some View {
        SectionLabel("Options")
        SettingsCard {
            SettingRow("Your typing speed",
                       caption: "Time saved is how long typing the same words would take, minus the time you spoke and waited. Most people type about 50 words a minute.") {
                Picker("Your typing speed", selection: $typingSpeed) {
                    ForEach(DictationStats.typingSpeeds, id: \.self) { speed in
                        Text("\(speed) words a minute").tag(speed)
                    }
                }
                .compactMenuPicker()
            }
            CardDivider()
            ToggleRow("Count my dictations",
                      caption: "Dictations and translations count. Voice edits do not.",
                      isOn: $countStats)
            if !store.stats.isEmpty {
                CardDivider()
                SettingRow("Start over") {
                    Button("Reset Stats…") { confirmReset = true }
                        .buttonStyle(.softDestructive)
                }
                .confirmationDialog("Reset all stats?", isPresented: $confirmReset) {
                    Button("Reset Stats", role: .destructive) {
                        store.reset()
                        shareMessage = nil
                    }
                } message: {
                    Text("Your words, time saved and streak go back to zero. This cannot be undone.")
                }
            }
        }
    }
}

// MARK: Parts

private struct StatTile: View {
    let title: String
    let value: String
    let caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(.system(size: 22, weight: .semibold))
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
        }
        .lineLimit(1)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .insetCard()
        .accessibilityElement(children: .combine)
    }
}

/// Words per day as bars. Point at a bar to read its number.
private struct StatsChart: View {
    let bars: [DictationStats.Bar]
    @State private var hovered: Date?

    private static let height: CGFloat = 96

    var body: some View {
        let most = max(1, bars.map(\.words).max() ?? 1)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(bars.contains { $0.start != $0.end } ? "Words" : "Words per day")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                Text(readout)
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(bars) { bar in
                    column(bar, most: most)
                }
            }
            .frame(height: Self.height)
            HStack {
                Text(bars.first.map { Self.day($0.start) } ?? "")
                Spacer()
                Text("Today")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(Theme.tertiaryText)
        }
        .padding(14)
        .insetCard()
    }

    /// The whole column reacts to the pointer, not only the bar, so short bars are easy to hit.
    private func column(_ bar: DictationStats.Bar, most: Int) -> some View {
        let height = bar.words == 0 ? 2 : max(4, CGFloat(bar.words) / CGFloat(most) * Self.height)
        let opacity = bar.words == 0 ? 0.14 : hovered == bar.id ? 1 : 0.72
        return UnevenRoundedRectangle(topLeadingRadius: bar.words == 0 ? 1 : 4, topTrailingRadius: bar.words == 0 ? 1 : 4,
                                      style: .continuous)
            .fill(Theme.ink.opacity(opacity))
            .frame(maxWidth: 28)
            .frame(height: height)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside {
                    hovered = bar.id
                } else if hovered == bar.id {
                    hovered = nil
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Self.dates(bar))
            .accessibilityValue(Self.words(bar.words))
    }

    /// The bar under the pointer, or the best one.
    private var readout: String {
        if let bar = bars.first(where: { $0.id == hovered }) {
            return "\(Self.dates(bar)): \(Self.words(bar.words))"
        }
        guard let best = bars.max(by: { $0.words < $1.words }) else { return "" }
        return "Best: \(Self.words(best.words)), \(Self.dates(best))"
    }

    private static func words(_ count: Int) -> String {
        "\(DictationStats.format(count)) \(count == 1 ? "word" : "words")"
    }

    private static func dates(_ bar: DictationStats.Bar) -> String {
        bar.start == bar.end ? day(bar.start) : "\(day(bar.start)) – \(day(bar.end))"
    }

    private static func day(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().locale(DictationStats.locale))
    }
}

/// An app's icon, name and words, with a thin bar compared with the top app.
private struct AppRow: View {
    let app: DictationStats.AppCount
    let share: Double

    var body: some View {
        HStack(spacing: 12) {
            icon
                .frame(width: 24, height: 24)
            Text(app.name)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .frame(width: 130, alignment: .leading)
            GeometryReader { area in
                Capsule()
                    .fill(Theme.ink.opacity(0.72))
                    .frame(width: max(4, area.size.width * share), height: 5)
                    .frame(maxHeight: .infinity)
            }
            Text(DictationStats.format(app.words))
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(Theme.secondaryText)
                .frame(minWidth: 48, alignment: .trailing)
        }
        .frame(height: 24)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .accessibilityElement()
        .accessibilityLabel(app.name)
        .accessibilityValue("\(DictationStats.format(app.words)) words")
    }

    @ViewBuilder
    private var icon: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .interpolation(.high)
        } else { // no longer installed
            Image(systemName: "app.dashed")
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(Theme.secondaryText)
        }
    }
}

/// The share card, made smaller to fit the page.
private struct ShareCardPreview: View {
    let content: ShareCardContent

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Color.clear
            .aspectRatio(ShareCardView.size, contentMode: .fit)
            .overlay {
                GeometryReader { area in
                    ShareCardView(content: content)
                        .scaleEffect(area.size.width / ShareCardView.size.width, anchor: .topLeading)
                        .frame(width: area.size.width, height: area.size.height, alignment: .topLeading)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 0.5))
            .accessibilityElement()
            .accessibilityLabel("Share card: \(content.headline) \(content.caption), \(content.range)")
    }
}
