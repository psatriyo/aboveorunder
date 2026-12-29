import AppIntents
import SwiftUI
import WidgetKit

@main
struct AboveOrUnderWidgets: WidgetBundle {
    var body: some Widget { PaceWidget() }
}

struct ChooseLimitIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a limit"
    static let description = IntentDescription("Shows your tightest limit unless you choose one.")

    @Parameter(title: "Limit") var limit: LimitEntity?
}

struct PaceEntry: TimelineEntry {
    var date: Date
    var limit: Limit?
    var pace: Pace?
}

struct PaceProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PaceEntry { sample(at: Date()) }

    func snapshot(for configuration: ChooseLimitIntent, in context: Context) async -> PaceEntry {
        let entry = entry(for: configuration, at: Date(), in: LimitStore.load())
        return context.isPreview && entry.limit == nil ? sample(at: Date()) : entry
    }

    func timeline(for configuration: ChooseLimitIntent, in context: Context) async -> Timeline<PaceEntry> {
        let snapshot = LimitStore.load()
        let now = Date()
        let first = entry(for: configuration, at: now, in: snapshot)
        // Even pace moves with the clock: every 10 minutes for a 5-hour window, else every half hour.
        let step: TimeInterval = first.limit?.window == .fiveHours ? 600 : 1800
        var dates = (0..<24).map { now.addingTimeInterval(Double($0) * step) }
        // Also right at the reset, when the old number stops counting.
        if let end = first.limit?.cycle(at: now)?.end, let last = dates.last, end < last { dates.append(end) }
        return Timeline(entries: dates.sorted().map { entry(for: configuration, at: $0, in: snapshot) }, policy: .atEnd)
    }

    private func entry(for configuration: ChooseLimitIntent, at date: Date, in snapshot: Snapshot) -> PaceEntry {
        let chosen = configuration.limit.flatMap { wanted in snapshot.limits.first { $0.id == wanted.id } }
        let limit = chosen ?? snapshot.sorted(at: date).first
        return PaceEntry(date: date, limit: limit, pace: limit.flatMap { Pace(limit: $0, now: date, daysOff: snapshot.daysOff) })
    }

    private func sample(at now: Date) -> PaceEntry {
        let limit = Limit(name: "Claude", anchor: now.addingTimeInterval(-4 * 86400), used: 40, updatedAt: now)
        return PaceEntry(date: now, limit: limit, pace: Pace(limit: limit, now: now))
    }
}

struct PaceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PaceWidget", intent: ChooseLimitIntent.self, provider: PaceProvider()) { entry in
            PaceWidgetView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Usage pace")
        .description("See whether your AI usage is above or under an even pace.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct PaceWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: PaceEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: entry.pace?.used ?? 0, in: 0...100) {
                Image(systemName: entry.pace?.status.symbol ?? "questionmark")
            } currentValueLabel: {
                Text(entry.pace.map { Int($0.used).formatted() } ?? "–")
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text(entry.limit?.title ?? String(localized: "Above or Under")).font(.caption).lineLimit(1)
                Text(entry.pace?.status.title ?? "–").font(.headline).widgetAccentable()
                Gauge(value: entry.pace?.used ?? 0, in: 0...100) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
            }
        case .accessoryInline:
            Text(entry.pace.map { "\(percent($0.used)) · \($0.status.title)" } ?? "–")
        case .systemMedium:
            HStack(spacing: 14) {
                PaceSummary(limit: entry.limit, pace: entry.pace, now: entry.date, wide: true)
                if let limit = entry.limit, limit.cycle(at: entry.date) != nil { buttons(for: limit) }
            }
        default:
            PaceSummary(limit: entry.limit, pace: entry.pace, now: entry.date)
        }
    }

    /// Quick entry without opening the app. "More" always means more used.
    private func buttons(for limit: Limit) -> some View {
        VStack(spacing: 8) {
            ForEach([5, 1, -1], id: \.self) { change in
                Button(intent: AdjustUsageIntent(limitID: limit.id, change: change)) {
                    Text(change > 0 ? "+\(change)%" : "−\(-change)%")
                        .font(.subheadline.bold().monospacedDigit())
                        .frame(width: 44)
                }
                .accessibilityLabel(change > 0 ? Text("\(change)% more used") : Text("\(-change)% less used"))
            }
        }
        .tint(.accentColor)
    }
}
