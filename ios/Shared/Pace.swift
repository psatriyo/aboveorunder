import Foundation

// The same rules as the web app's core script. Percentages run from 0 to 100.

enum LimitWindow: String, Codable, CaseIterable, Identifiable {
    case week, fiveHours, month

    var id: String { rawValue }

    /// How old a reading may be before the verdict counts as out of date.
    var staleAfter: TimeInterval { self == .fiveHours ? 3600 : 86400 }

    /// What the budget is counted in.
    var budgetUnit: TimeInterval { self == .fiveHours ? 3600 : 86400 }
}

struct Reading: Codable, Equatable {
    var date: Date
    var used: Int
}

struct Limit: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var window = LimitWindow.week
    /// A reset moment for weekly limits, the start of the window for 5-hour ones. Unused for monthly.
    var anchor: Date?
    /// Monthly limits: day of the month and minutes past midnight.
    var monthDay: Int?
    var monthMinutes: Int?
    var used: Int?
    var updatedAt: Date?
    var showsRemaining = false
    var readings: [Reading] = []

    /// The window containing `now`, or nil when the reset isn't known or a 5-hour window has ended.
    func cycle(at now: Date, calendar: Calendar = .current) -> DateInterval? {
        switch window {
        case .week:
            guard let anchor else { return nil }
            let week: TimeInterval = 7 * 86400
            let start = anchor.addingTimeInterval((now.timeIntervalSince(anchor) / week).rounded(.down) * week)
            return DateInterval(start: start, duration: week)
        case .fiveHours:
            guard let anchor, now >= anchor, now < anchor.addingTimeInterval(5 * 3600) else { return nil }
            return DateInterval(start: anchor, duration: 5 * 3600)
        case .month:
            guard let monthDay, let monthMinutes else { return nil }
            func reset(_ offset: Int) -> Date? {
                guard let thisMonth = calendar.dateInterval(of: .month, for: now)?.start,
                      let month = calendar.date(byAdding: .month, value: offset, to: thisMonth),
                      let days = calendar.range(of: .day, in: .month, for: month)?.count else { return nil }
                var parts = calendar.dateComponents([.year, .month], from: month)
                parts.day = min(monthDay, days)
                parts.hour = monthMinutes / 60
                parts.minute = monthMinutes % 60
                return calendar.date(from: parts)
            }
            guard let current = reset(0) else { return nil }
            guard let start = current <= now ? current : reset(-1),
                  let end = current <= now ? reset(1) : current else { return nil }
            return DateInterval(start: start, end: end)
        }
    }

    /// A reading taken before the current window began says nothing about this window.
    func currentUsed(at now: Date) -> Int? {
        guard let used else { return nil }
        if let updatedAt, let cycle = cycle(at: now), updatedAt < cycle.start { return nil }
        return used
    }

    func isStale(at now: Date) -> Bool {
        guard let updatedAt else { return true }
        return now.timeIntervalSince(updatedAt) > window.staleAfter
    }

    /// Changes within 10 minutes are one adjustment, so they replace the last reading.
    mutating func record(_ value: Int, at now: Date) {
        let clamped = min(max(value, 0), 100)
        used = clamped
        updatedAt = now
        if let last = readings.last, now.timeIntervalSince(last.date) < 600 { readings.removeLast() }
        readings.append(Reading(date: now, used: clamped))
        readings = Array(readings.suffix(300))
    }

    mutating func startWindow(at now: Date, calendar: Calendar = .current) {
        switch window {
        case .week:
            anchor = now
            used = nil
            updatedAt = nil
        case .fiveHours:
            anchor = now
            record(0, at: now)
        case .month:
            monthDay = calendar.component(.day, from: now)
            monthMinutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
            used = nil
            updatedAt = nil
        }
    }
}

enum PaceStatus: String {
    case early, under, even, slight, over, limit
}

struct Pace: Equatable {
    var status: PaceStatus
    var used: Double
    /// Share of the window that has passed, counting only working days.
    var evenPace: Double
    var reset: Date
    /// Left per day (or hour), nil once less than one is left.
    var budget: Double?
    var projected: Double?
    /// When 100% would be reached at the current rate, if that is before the reset.
    var hitsLimitAt: Date?
    /// When even pace catches up with the usage, if it is above pace.
    var backOnPaceAt: Date?

    var difference: Double { used - evenPace }
    var remaining: Double { 100 - used }

    /// `daysOff` holds Calendar weekday numbers (1 = Sunday).
    init?(limit: Limit, now: Date, daysOff: Set<Int> = [], calendar: Calendar = .current) {
        guard let cycle = limit.cycle(at: now, calendar: calendar), let value = limit.currentUsed(at: now) else { return nil }
        var off = limit.window == .fiveHours ? [] : daysOff
        if WorkTime(daysOff: off, calendar: calendar).seconds(from: cycle.start, to: cycle.end) <= 0 { off = [] }
        let work = WorkTime(daysOff: off, calendar: calendar)
        let total = work.seconds(from: cycle.start, to: cycle.end)
        func share(_ date: Date) -> Double { work.seconds(from: cycle.start, to: date) / total * 100 }
        func moment(atShare share: Double) -> Date {
            work.date(after: share / 100 * total, from: cycle.start, limit: cycle.end)
        }

        used = Double(value)
        evenPace = share(now)
        reset = cycle.end
        let gap = used - evenPace

        if value >= 100 { status = .limit }
        else if evenPace < 2 && value <= 10 { status = .early }
        else if abs(gap) < 1 { status = .even }
        else if gap < 0 { status = .under }
        else { status = gap < 10 ? .slight : .over }

        let unitsLeft = work.seconds(from: now, to: cycle.end) / limit.window.budgetUnit
        budget = unitsLeft >= 1 ? (100 - used) / unitsLeft : nil
        backOnPaceAt = gap >= 1 && value < 100 ? moment(atShare: used) : nil

        // Project from the moment of the reading, so an old number doesn't look better as time passes.
        let readAt = min(max(limit.updatedAt ?? now, cycle.start), now)
        let readShare = share(readAt)
        guard readShare >= 2 else { return }
        var rate = used / readShare
        let earlier = limit.readings.first {
            $0.date >= cycle.start && $0.date < readAt && (3...25).contains(readShare - share($0.date))
        }
        if let earlier {
            let recent = max(0, used - Double(earlier.used)) / (readShare - share(earlier.date))
            rate = (rate + recent) / 2
        }
        let end = used + (100 - readShare) * rate
        projected = end
        if end > 100, value < 100 {
            hitsLimitAt = max(now, moment(atShare: readShare + (100 - used) / rate))
        }
    }
}

/// Time that doesn't fall on a day off, by the local calendar.
struct WorkTime {
    var daysOff: Set<Int>
    var calendar: Calendar = .current

    func seconds(from start: Date, to end: Date) -> TimeInterval {
        guard end > start else { return 0 }
        guard !daysOff.isEmpty else { return end.timeIntervalSince(start) }
        return days(from: start, to: end).reduce(0) { $0 + $1.duration }
    }

    func date(after work: TimeInterval, from start: Date, limit: Date) -> Date {
        guard !daysOff.isEmpty else { return min(start.addingTimeInterval(work), limit) }
        var left = work
        for day in days(from: start, to: limit) {
            if left <= day.duration { return day.start.addingTimeInterval(left) }
            left -= day.duration
        }
        return limit
    }

    private func days(from start: Date, to end: Date) -> [DateInterval] {
        var result: [DateInterval] = []
        var from = start
        while from < end, let day = calendar.dateInterval(of: .day, for: from) {
            let to = min(day.end, end)
            if !daysOff.contains(calendar.component(.weekday, from: from)) {
                result.append(DateInterval(start: from, end: to))
            }
            from = day.end
        }
        return result
    }
}
