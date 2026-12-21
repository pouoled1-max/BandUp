import XCTest
@testable import BandUp

final class PlannerTests: XCTestCase {
    private func input(minutes: Int = 30, days: Int? = 700, bands: [Skill: Double] = [:], auto: Bool = true, used: [String: Date] = [:]) -> Planner.Input {
        .init(start: Fixture.day("2026-12-22"), dailyMinutes: minutes, autoIncrease: auto, daysToExam: days, bands: bands, target: 8,
              lastUsed: used, openMistakes: 4, catalog: Fixture.catalog, calendar: Fixture.calendar)
    }

    func testBatchLengths() {
        XCTAssertEqual(Planner.batchLengths(dailyMinutes: 15), [15])
        XCTAssertEqual(Planner.batchLengths(dailyMinutes: 30), [30])
        XCTAssertEqual(Planner.batchLengths(dailyMinutes: 40), [40])
        XCTAssertEqual(Planner.batchLengths(dailyMinutes: 60), [30, 30])
        XCTAssertEqual(Planner.batchLengths(dailyMinutes: 90), [30, 30, 30])
        for m in stride(from: 30, through: 120, by: 5) {
            XCTAssertTrue(Planner.batchLengths(dailyMinutes: m).allSatisfy { (30...40).contains($0) }, "\(m)")
        }
    }

    func testPhasesGetHeavier() {
        XCTAssertEqual(StudyPhase.forDaysToExam(700), .foundation)
        XCTAssertEqual(StudyPhase.forDaysToExam(nil), .foundation)
        XCTAssertEqual(StudyPhase.forDaysToExam(200), .build)
        XCTAssertEqual(StudyPhase.forDaysToExam(60), .intensive)
        XCTAssertEqual(Planner.minutes(daily: 30, phase: .foundation, autoIncrease: true), 30)
        XCTAssertEqual(Planner.minutes(daily: 30, phase: .intensive, autoIncrease: true), 60)
        XCTAssertEqual(Planner.minutes(daily: 30, phase: .intensive, autoIncrease: false), 30)
        XCTAssertEqual(Planner.minutes(daily: 90, phase: .intensive, autoIncrease: true), 120)
    }

    func testWeekHasSevenDaysAndFitsTheTime() {
        for minutes in [15, 30, 40, 60, 90] {
            let week = Planner.week(input(minutes: minutes))
            XCTAssertEqual(week.days.count, 7)
            XCTAssertEqual(week.days.first?.key, "2026-12-22")
            XCTAssertEqual(week.days.last?.key, "2026-12-28")
            let lengths = Planner.batchLengths(dailyMinutes: minutes)
            for day in week.days {
                XCTAssertEqual(day.batches.count, lengths.count)
                for (b, length) in zip(day.batches, lengths) {
                    XCTAssertLessThanOrEqual(b.minutes, length)
                    XCTAssertGreaterThanOrEqual(b.minutes, min(length, 30) - 10, "\(minutes): \(b)")
                }
            }
        }
    }

    func testStepIdsAreUnique() {
        let ids = Planner.week(input(minutes: 90)).days.flatMap(\.steps).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testEverySkillAppearsEveryWeek() {
        for minutes in [15, 30, 60] {
            let kinds = Set(Planner.week(input(minutes: minutes)).days.flatMap(\.steps).map(\.kind))
            for k in [StepKind.listening, .reading, .writing, .speaking] { XCTAssertTrue(kinds.contains(k), "\(minutes) min: \(k)") }
        }
    }

    func testWeakestSkillLeadsMostOften() {
        let shares = Planner.skillShares(count: 7, bands: [.listening: 7.5, .reading: 7.5, .writing: 5.5, .speaking: 7], target: 8)
        XCTAssertEqual(shares.values.reduce(0, +), 7)
        XCTAssertTrue(shares.values.allSatisfy { $0 >= 1 })
        XCTAssertEqual(shares.max { $0.value < $1.value }?.key, .writing)
    }

    func testOrderAvoidsRepeats() {
        let order = Planner.order([.listening: 2, .reading: 2, .writing: 2, .speaking: 1])
        XCTAssertEqual(order.count, 7)
        for (a, b) in zip(order, order.dropFirst()) { XCTAssertNotEqual(a, b) }
    }

    func testNewMaterialComesFirst() {
        let used = Dictionary(uniqueKeysWithValues: (1...5).map { ("r\($0)", Fixture.day("2026-12-0\($0)")) })
        let reading = Planner.week(input(minutes: 90, used: used)).days.flatMap(\.steps).filter { $0.kind == .reading }.compactMap(\.itemId)
        XCTAssertEqual(reading.first, "r6")
        XCTAssertEqual(reading.dropFirst().first, "r1", "Then the one practised longest ago")
    }

    func testSameInputGivesSamePlan() { XCTAssertEqual(Planner.week(input()), Planner.week(input())) }

    func testWorksWithBundledContent() {
        var i = input(minutes: 60)
        i.catalog = ContentStore().catalog
        XCTAssertTrue(Planner.week(i).days.allSatisfy { !$0.steps.isEmpty })
    }

    func testRemindersFireAtTheSameMomentWithAHijriCalendar() {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = .current
        let now = Fixture.day("2026-12-22").addingTimeInterval(8 * 3600)
        func fires(_ calendar: Calendar) -> [Date?] {
            Reminders.plan(settings: AppSettings(), week: nil, todayCompleted: false, streakSafe: false, streak: 0, now: now, calendar: calendar).map(\.fire.date)
        }
        XCTAssertEqual(fires(hijri), fires(Fixture.calendar))
        XCTAssertEqual(fires(Fixture.calendar).first, Fixture.day("2026-12-22").addingTimeInterval(20 * 3600))
    }

    func testDayKeys() {
        XCTAssertEqual(Day.date("2026-12-22").map(Day.key), "2026-12-22")
        XCTAssertNil(Day.date("2026-13-40"))
        XCTAssertNil(Day.date("backup-2026-12-22"))
    }

    func testReminders() {
        var s = AppSettings()
        s.practiceTimes = [17 * 60, 20 * 60 + 30]
        let week = Planner.week(input(minutes: 60))
        let now = Fixture.day("2026-12-22").addingTimeInterval(18 * 3600)
        let open = Reminders.plan(settings: s, week: week, todayCompleted: false, streakSafe: false, streak: 5, now: now, calendar: Fixture.calendar)
        XCTAssertEqual(open.first?.id, "daily-2026-12-22-1", "17:00 has passed, so the next one is batch 2")
        XCTAssertTrue(open.contains { $0.id == "nudge-2026-12-22" })
        XCTAssertLessThanOrEqual(open.count, 60)
        let safe = Reminders.plan(settings: s, week: week, todayCompleted: false, streakSafe: true, streak: 5, now: now, calendar: Fixture.calendar)
        XCTAssertFalse(safe.contains { $0.id == "nudge-2026-12-22" })
        let done = Reminders.plan(settings: s, week: week, todayCompleted: true, streakSafe: true, streak: 5, now: now, calendar: Fixture.calendar)
        XCTAssertFalse(done.contains { $0.id.contains("2026-12-22") })
        let early = Fixture.day("2026-12-22").addingTimeInterval(8 * 3600)
        let first = Reminders.plan(settings: s, week: week, todayCompleted: false, streakSafe: true, streak: 5, doneToday: [0], now: early, calendar: Fixture.calendar)
        XCTAssertEqual(first.first?.id, "daily-2026-12-22-1", "Batch 1 was finished early, so only batch 2 gets a reminder")
        s.reminderEnabled = false
        XCTAssertTrue(Reminders.plan(settings: s, week: week, todayCompleted: false, streakSafe: false, streak: 0, now: now).isEmpty)
    }
}
