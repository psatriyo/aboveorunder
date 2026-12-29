import SwiftUI

extension Limit {
    var title: String { name.isEmpty ? String(localized: "My limit") : name }
}

extension LimitWindow {
    var title: LocalizedStringKey {
        switch self {
        case .week: "Weekly"
        case .fiveHours: "5 hours"
        case .month: "Monthly"
        }
    }
}

extension PaceStatus {
    var title: String {
        switch self {
        case .early: String(localized: "Too early to tell")
        case .under: String(localized: "Under pace")
        case .even: String(localized: "On pace")
        case .slight: String(localized: "Slightly above")
        case .over: String(localized: "Above pace")
        case .limit: String(localized: "Limit reached")
        }
    }

    var color: Color {
        switch self {
        case .under: .green
        case .even, .early: .accentColor
        case .slight: .orange
        case .over, .limit: .red
        }
    }

    var symbol: String {
        switch self {
        case .under: "arrow.down"
        case .even, .early: "equal"
        case .slight, .over: "arrow.up"
        case .limit: "pause.fill"
        }
    }
}

func percent(_ value: Double, digits: Int = 0) -> String {
    (value / 100).formatted(.percent.precision(.fractionLength(digits)))
}

func duration(_ seconds: TimeInterval) -> String {
    let formatter = DateComponentsFormatter()
    formatter.unitsStyle = .abbreviated
    formatter.allowedUnits = seconds >= 86400 ? [.day, .hour] : [.hour, .minute]
    return formatter.string(from: max(60, seconds)) ?? ""
}

/// "2 days ago", counted from `now` rather than from when the text is drawn, as widgets are drawn ahead of time.
func age(of date: Date, at now: Date) -> String {
    let formatter = RelativeDateTimeFormatter()
    return formatter.localizedString(for: min(date, now.addingTimeInterval(-60)), relativeTo: now)
}

extension Pace {
    /// The advice first: what can be used, or how long to pause.
    func advice(for window: LimitWindow, now: Date) -> String {
        if status == .limit {
            return String(localized: "Your usage comes back in \(duration(reset.timeIntervalSince(now))).")
        }
        if status == .early { return String(localized: "The window has only just started.") }
        if let backOnPaceAt {
            return String(localized: "Pause for about \(duration(backOnPaceAt.timeIntervalSince(now))) to get back on pace.")
        }
        guard let budget else {
            return String(localized: "You can use the remaining \(percent(remaining)) before the reset.")
        }
        let amount = percent(budget, digits: budget < 9.95 ? 1 : 0)
        return window == .fiveHours
            ? String(localized: "You can use about \(amount) an hour.")
            : String(localized: "You can use about \(amount) a day.")
    }
}
