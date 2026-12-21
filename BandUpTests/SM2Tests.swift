import XCTest
@testable import BandUp

final class SM2Tests: XCTestCase {
    private let now = Fixture.day("2026-12-22").addingTimeInterval(15 * 3600)

    func testFirstReviewsFollowSM2() {
        var c = SM2.review(nil, grade: .good, now: now)
        XCTAssertEqual(c.interval, 1)
        XCTAssertEqual(c.ease, 2.5, accuracy: 0.001)
        XCTAssertEqual(Day.key(c.due), "2026-12-23")
        c = SM2.review(c, grade: .good, now: now)
        XCTAssertEqual(c.interval, 6)
        c = SM2.review(c, grade: .good, now: now)
        XCTAssertEqual(c.interval, 15)   // 6 x 2.5
        c = SM2.review(c, grade: .good, now: now)
        XCTAssertEqual(c.interval, 38)   // 15 x 2.5
    }

    func testEase() {
        XCTAssertEqual(SM2.newEase(2.5, grade: .easy), 2.6, accuracy: 0.001)
        XCTAssertEqual(SM2.newEase(2.5, grade: .good), 2.5, accuracy: 0.001)
        XCTAssertEqual(SM2.newEase(2.5, grade: .hard), 2.36, accuracy: 0.001)
        XCTAssertEqual(SM2.newEase(1.3, grade: .again), 1.3, accuracy: 0.001)
    }

    func testAgainResetsAndComesBackInTheRound() {
        let c = SM2.review(CardState(interval: 15, reps: 3, due: now), grade: .again, now: now)
        XCTAssertEqual(c.reps, 0)
        XCTAssertEqual(c.interval, 0)
        XCTAssertEqual(c.lapses, 1)
        XCTAssertEqual(c.due.timeIntervalSince(now), 60, accuracy: 1)
        XCTAssertEqual(SM2.review(c, grade: .good, now: now).interval, 1)
    }

    func testNewCardAgainIsNotALapse() {
        let c = SM2.review(nil, grade: .again, now: now)
        XCTAssertEqual(c.lapses, 0)
        XCTAssertEqual(c.ease, 2.5)
    }

    func testGradesAreOrderedAndIntervalsGrow() {
        var card: CardState?
        for _ in 0..<8 {
            let hard = SM2.nextInterval(card, grade: .hard), good = SM2.nextInterval(card, grade: .good), easy = SM2.nextInterval(card, grade: .easy)
            XCTAssertLessThanOrEqual(hard, good)
            XCTAssertLessThanOrEqual(good, easy)
            let before = card?.interval ?? 0
            card = SM2.review(card, grade: .good, now: now)
            XCTAssertTrue(card!.interval > before || card!.interval == SM2.maximumInterval)
        }
    }

    func testVersion1BoxesKeepTheirSpacing() throws {
        let json = #"{"box": 4, "due": "2026-12-25T00:00:00Z", "reviews": 9, "lapses": 1}"#
        let c = try ProgressStore.decoder.decode(CardState.self, from: Data(json.utf8))
        XCTAssertEqual(c.interval, 14)
        XCTAssertEqual(c.reps, 4)
        XCTAssertEqual(c.reviews, 9)
        XCTAssertEqual(SM2.nextInterval(c, grade: .good), 35)
        let again = try ProgressStore.decoder.decode(CardState.self, from: ProgressStore.encoder.encode(c))
        XCTAssertEqual(again, c)
    }
}
