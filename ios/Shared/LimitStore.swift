import Foundation
import WidgetKit

/// What the app, the widget and Shortcuts share. Change `appGroup` here and in the two entitlements files together.
struct Snapshot: Codable, Equatable {
    var limits: [Limit] = []
    var daysOff: Set<Int> = []

    /// Tightest first: at the limit, then the furthest above even pace. Limits without a result come last.
    func sorted(at now: Date) -> [Limit] {
        limits.map { limit -> (Limit, Double) in
            guard let pace = Pace(limit: limit, now: now, daysOff: daysOff) else { return (limit, -.infinity) }
            return (limit, pace.status == .limit ? .infinity : pace.difference)
        }
        .sorted { $0.1 > $1.1 }
        .map(\.0)
    }
}

enum LimitStore {
    static let appGroup = "group.com.pyudi.aboveorunder"
    private static let key = "snapshot"

    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    static func load() -> Snapshot {
        guard let data = defaults.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return Snapshot() }
        return snapshot
    }

    static func save(_ snapshot: Snapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Changes one limit, starting from what is stored now. Returns the changed limit.
    @discardableResult
    static func update(_ id: UUID, _ change: (inout Limit) -> Void) -> Limit? {
        var snapshot = load()
        guard let index = snapshot.limits.firstIndex(where: { $0.id == id }) else { return nil }
        change(&snapshot.limits[index])
        save(snapshot)
        return snapshot.limits[index]
    }
}
