import XCTest

final class PaceTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func weekly(daysIn: Double, used: Int, now: Date) -> Limit {
        Limit(anchor: now.addingTimeInterval(-daysIn * 86400), used: used, updatedAt: now)
    }

    func testWeeklyWindowRepeatsAndFiveHourWindowEnds() {
        let now = date(2026, 11, 24, 12)
        XCTAssertEqual(weekly(daysIn: 9, used: 0, now: now).cycle(at: now)?.start, now.addingTimeInterval(-2 * 86400))
        let short = Limit(window: .fiveHours, anchor: now)
        XCTAssertEqual(short.cycle(at: now)?.end, now.addingTimeInterval(5 * 3600))
        XCTAssertNil(short.cycle(at: now.addingTimeInterval(5 * 3600)))
        XCTAssertNil(Limit().cycle(at: now))
    }

    func testMonthlyWindowUsesTheLastDayOfShortMonths() {
        let limit = Limit(window: .month, monthDay: 31, monthMinutes: 540)
        let cycle = limit.cycle(at: date(2027, 2, 10), calendar: calendar)
        XCTAssertEqual(cycle?.start, date(2027, 1, 31, 9))
        XCTAssertEqual(cycle?.end, date(2027, 2, 28, 9))
    }

    func testStatuses() {
        let now = date(2026, 11, 24, 12)
        func status(_ used: Int, _ daysIn: Double = 3.5) -> PaceStatus? {
            Pace(limit: weekly(daysIn: daysIn, used: used, now: now), now: now)?.status
        }
        XCTAssertEqual(status(5, 0.04), .early)
        XCTAssertEqual(status(60, 0.04), .over)
        XCTAssertEqual(status(50), .even)
        XCTAssertEqual(status(40), .under)
        XCTAssertEqual(status(55), .slight)
        XCTAssertEqual(status(60), .over)
        XCTAssertEqual(status(100), .limit)
    }

    func testBudgetProjectionAndPause() throws {
        let now = date(2026, 11, 24, 12)
        let pace = try XCTUnwrap(Pace(limit: weekly(daysIn: 3.5, used: 60, now: now), now: now))
        XCTAssertEqual(try XCTUnwrap(pace.budget), 40 / 3.5, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(pace.projected), 120, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(pace.backOnPaceAt).timeIntervalSince(now), 0.7 * 86400, accuracy: 1)
        XCTAssertNil(Pace(limit: weekly(daysIn: 6.5, used: 90, now: now), now: now)?.budget)
    }

    func testOldNumbersDontCountAfterAReset() {
        let now = date(2026, 11, 24, 12)
        let limit = weekly(daysIn: 6, used: 80, now: now)
        XCTAssertNotNil(Pace(limit: limit, now: now))
        XCTAssertNil(Pace(limit: limit, now: now.addingTimeInterval(2 * 86400)))
    }

    func testAnOldReadingKeepsItsProjection() throws {
        let now = date(2026, 11, 24, 12)
        let limit = weekly(daysIn: 2, used: 40, now: now)
        let later = now.addingTimeInterval(2 * 86400)
        let projected = try XCTUnwrap(Pace(limit: limit, now: later)?.projected)
        XCTAssertEqual(projected, 140, accuracy: 1e-6)
        XCTAssertTrue(limit.isStale(at: later))
        XCTAssertFalse(limit.isStale(at: now))
    }

    func testDaysOffTakeNoPart() throws {
        let monday = date(2026, 11, 23)
        let friday = date(2026, 11, 28) // midnight after Friday
        var limit = Limit(anchor: monday, used: 98, updatedAt: friday)
        let pace = try XCTUnwrap(Pace(limit: limit, now: friday, daysOff: [1, 7], calendar: calendar))
        XCTAssertEqual(pace.evenPace, 100, accuracy: 1e-6)
        XCTAssertEqual(pace.status, .under)
        limit.used = 80
        limit.updatedAt = date(2026, 11, 25)
        let tuesday = try XCTUnwrap(Pace(limit: limit, now: date(2026, 11, 25), daysOff: [1, 7], calendar: calendar))
        XCTAssertEqual(tuesday.backOnPaceAt, date(2026, 11, 27))
    }

    func testQuickAdjustmentsAreOneReading() {
        let now = date(2026, 11, 24, 12)
        var limit = Limit()
        limit.record(10, at: now)
        limit.record(140, at: now.addingTimeInterval(60))
        XCTAssertEqual(limit.readings, [Reading(date: now.addingTimeInterval(60), used: 100)])
        limit.record(20, at: now.addingTimeInterval(3600))
        XCTAssertEqual(limit.readings.count, 2)
    }

    func testAgeIsCountedFromTheGivenMoment() {
        let now = date(2026, 11, 24, 12)
        XCTAssertEqual(age(of: now.addingTimeInterval(-50 * 3600), at: now), "2 days ago")
        XCTAssertEqual(age(of: now, at: now), "1 minute ago")
    }

    func testTightestLimitComesFirst() {
        let now = Date()
        let calm = weekly(daysIn: 4, used: 40, now: now)
        let tight = weekly(daysIn: 3, used: 70, now: now)
        let full = weekly(daysIn: 3, used: 100, now: now)
        XCTAssertEqual(Snapshot(limits: [Limit(), calm, tight, full]).sorted(at: now).map(\.used), [100, 70, 40, nil])
    }
}
