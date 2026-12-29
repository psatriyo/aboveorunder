#if DEBUG
import SwiftUI

// Sample data for screenshots: launch with -demo, or -widgetGallery to see the widgets.
extension Snapshot {
    static func demo(at now: Date) -> Snapshot {
        func limit(_ name: String, _ window: LimitWindow, startedHoursAgo hours: Double, used: Int, updatedHoursAgo: Double = 0) -> Limit {
            let updated = now.addingTimeInterval(-updatedHoursAgo * 3600)
            return Limit(name: name, window: window, anchor: now.addingTimeInterval(-hours * 3600), used: used,
                         updatedAt: updated, readings: [Reading(date: updated, used: used)])
        }
        return Snapshot(limits: [
            limit("Claude, all models", .week, startedHoursAgo: 96, used: 40),
            limit("Claude, Fable", .week, startedHoursAgo: 72, used: 70),
            limit("Claude, 5-hour", .fiveHours, startedHoursAgo: 2, used: 45),
            limit("Codex", .week, startedHoursAgo: 100, used: 30, updatedHoursAgo: 50)
        ])
    }
}

struct WidgetGallery: View {
    var body: some View {
        let now = Date()
        let snapshot = Snapshot.demo(at: now)
        ScrollView {
            VStack(spacing: 16) {
                ForEach([0, 2], id: \.self) { index in
                    HStack(spacing: 16) {
                        card(snapshot.limits[index], now, wide: false)
                        card(snapshot.limits[index + 1], now, wide: false)
                    }
                }
                card(snapshot.limits[1], now, wide: true)
                card(nil, now, wide: true)
            }
            .padding(16)
        }
        .background(Color(.secondarySystemBackground))
    }

    private func card(_ limit: Limit?, _ now: Date, wide: Bool) -> some View {
        PaceSummary(limit: limit, pace: limit.flatMap { Pace(limit: $0, now: now) }, now: now, wide: wide)
            .padding(16)
            .frame(width: wide ? 338 : 158, height: 158)
            .background(.background, in: .rect(cornerRadius: 22))
    }
}
#endif
