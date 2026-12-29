import SwiftUI

/// Usage over the elapsed part of the window, with a mark at even pace.
struct PaceBar: View {
    var pace: Pace
    var dimmed = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(dimmed ? Color.secondary : pace.status.color)
                    .frame(width: max(pace.used > 0 ? geometry.size.height : 0, width * pace.used / 100))
                Rectangle()
                    .fill(.primary)
                    .frame(width: 2)
                    .offset(x: min(max(width * pace.evenPace / 100 - 1, 0), width - 2))
            }
        }
        .frame(height: 10)
        .accessibilityElement()
        .accessibilityLabel(Text("Used \(percent(pace.used)), even pace \(percent(pace.evenPace))"))
    }
}

/// The content of the small and medium widgets.
struct PaceSummary: View {
    var limit: Limit?
    var pace: Pace?
    var now: Date
    var wide = false

    private var stale: Bool { limit?.isStale(at: now) ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(limit?.title ?? String(localized: "Above or Under"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let limit, let pace {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(percent(limit.showsRemaining ? pace.remaining : pace.used))
                        .font(.title2.bold().monospacedDigit())
                    if limit.showsRemaining {
                        Text("left").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(pace.status.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(stale ? Color.secondary : pace.status.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if wide {
                    Text(pace.advice(for: limit.window, now: now))
                        .font(.caption)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                PaceBar(pace: pace, dimmed: stale)
                footer(limit: limit, pace: pace)
            } else {
                Spacer(minLength: 0)
                Text(message)
                    .font(.subheadline.weight(.medium))
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var message: LocalizedStringKey {
        guard let limit else { return "Open the app to add a limit." }
        if limit.cycle(at: now) == nil { return limit.window == .fiveHours && limit.anchor != nil ? "This window has ended." : "Set your reset in the app." }
        return "New window. What does your provider show now?"
    }

    @ViewBuilder
    private func footer(limit: Limit, pace: Pace) -> some View {
        Group {
            if stale, let updatedAt = limit.updatedAt {
                Text("Updated \(age(of: updatedAt, at: now))")
                    .foregroundStyle(.orange)
            } else {
                Text("Resets in \(duration(pace.reset.timeIntervalSince(now)))")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption2)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}
