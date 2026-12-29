import Observation
import SwiftUI

@Observable
final class LimitsModel {
    private(set) var snapshot = Snapshot()
    var now = Date()

    static let maxLimits = 8

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") { LimitStore.save(.demo(at: Date())) }
        #endif
        reload()
    }

    func reload() {
        now = Date()
        snapshot = LimitStore.load()
    }

    func pace(for limit: Limit) -> Pace? {
        Pace(limit: limit, now: now, daysOff: snapshot.daysOff)
    }

    func limit(_ id: UUID) -> Limit? {
        snapshot.limits.first { $0.id == id }
    }

    /// Adds the limit, or replaces the settings of the one with the same id and keeps its readings.
    func save(_ limit: Limit, daysOff: Set<Int>) {
        var latest = LimitStore.load()
        if let index = latest.limits.firstIndex(where: { $0.id == limit.id }) {
            var merged = limit
            merged.used = latest.limits[index].used
            merged.updatedAt = latest.limits[index].updatedAt
            merged.readings = latest.limits[index].readings
            latest.limits[index] = merged
        } else if latest.limits.count < Self.maxLimits {
            latest.limits.append(limit)
        }
        latest.daysOff = daysOff
        LimitStore.save(latest)
        reload()
    }

    func delete(_ id: UUID) {
        var latest = LimitStore.load()
        latest.limits.removeAll { $0.id == id }
        LimitStore.save(latest)
        reload()
    }

    func record(_ used: Int, for id: UUID) {
        LimitStore.update(id) { $0.record(used, at: Date()) }
        reload()
    }

    func startWindow(for id: UUID) {
        LimitStore.update(id) { $0.startWindow(at: Date()) }
        reload()
    }
}
