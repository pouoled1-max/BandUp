import XCTest
@testable import BandUp

final class ScoringTests: XCTestCase {
    private func correct(_ given: String, _ answers: [String], limit: Int? = 2) -> Bool {
        let q = Fixture.question("q", answers)
        return Grader.isCorrect(given, question: q, group: Fixture.group(.text, limit: limit, [q]))
    }

    func testTypedAnswersIgnoreCaseArticlesAndSpaces() {
        XCTAssertTrue(correct("  The Library ", ["library"]))
        XCTAssertTrue(correct("WIND TOWER", ["wind tower"]))
        XCTAssertTrue(correct("wind-tower", ["wind tower"]))
    }

    func testTypedAnswersNeedExactSpelling() {
        XCTAssertFalse(correct("libary", ["library"]))
        XCTAssertFalse(correct("", ["library"]))
        XCTAssertFalse(correct("   ", ["library"]))
    }

    func testWordLimit() {
        XCTAssertFalse(correct("a small copper bowl", ["small copper bowl"], limit: 2))
        XCTAssertTrue(correct("three hundred and fifty", ["350", "three hundred and fifty"], limit: 2), "A number in words counts as a number")
        XCTAssertEqual(Grader.countedWords("14 July"), 1)
        XCTAssertEqual(Grader.countedWords("twenty-one"), 0)
        XCTAssertEqual(Grader.countedWords("two buses"), 2)
    }

    func testNumbersAndMoney() {
        XCTAssertTrue(correct("£1,200", ["1200"]))
        XCTAssertTrue(correct("9:40", ["9.40", "9:40"]))
    }

    func testPhoneNumbersAcceptAnySpacing() {
        XCTAssertTrue(correct("07943 51 62 80", ["07943 516 280"], limit: 1))
        XCTAssertTrue(correct("07943-516-280", ["07943 516 280"], limit: 1))
        XCTAssertFalse(correct("07943 516 281", ["07943 516 280"], limit: 1))
        XCTAssertFalse(correct("07943 516 28", ["07943 516 280"], limit: 1))
    }

    func testChoiceUsesKeys() {
        let options = ["A", "B", "C"].map { Option(key: $0, text: "Text \($0)") }
        let q = Fixture.question("q", ["B"], options: options)
        let g = Fixture.group(.choice, [q])
        XCTAssertTrue(Grader.isCorrect("B", question: q, group: g))
        XCTAssertFalse(Grader.isCorrect("A", question: q, group: g))
    }

    func testBandTables() {
        XCTAssertEqual(Bands.band(skill: .listening, rawOutOf40: 40), 9)
        XCTAssertEqual(Bands.band(skill: .listening, rawOutOf40: 32), 7.5)
        XCTAssertEqual(Bands.band(skill: .listening, rawOutOf40: 30), 7)
        XCTAssertEqual(Bands.band(skill: .reading, rawOutOf40: 33), 7.5)
        XCTAssertEqual(Bands.band(skill: .reading, rawOutOf40: 32), 7)
        XCTAssertEqual(Bands.scaledBand(skill: .reading, correct: 10, total: 13), Bands.band(skill: .reading, rawOutOf40: 31))
        XCTAssertEqual(Bands.scaledBand(skill: .reading, correct: 0, total: 0), 0)
    }

    func testOverallRounding() {
        XCTAssertEqual(Bands.overall([6.5, 6.5, 5, 7]), 6.5)    // 6.25 rounds up to 6.5
        XCTAssertEqual(Bands.overall([4, 3.5, 4, 4]), 4)        // 3.875 rounds up to 4
        XCTAssertEqual(Bands.overall([6.5, 6.5, 5.5, 6]), 6)    // 6.125 rounds down to 6
        XCTAssertEqual(Bands.overall([8, 8, 7.5, 7.5]), 8)      // 7.75 rounds up to 8
        XCTAssertNil(Bands.overall([]))
    }

    func testPlacement() {
        XCTAssertEqual(Placement.ieltsFromPTE(69), 7)
        XCTAssertEqual(Placement.ieltsFromPTE(83), 8)
        XCTAssertNil(Placement.ieltsFromPTE(5))
        XCTAssertEqual(Placement.band(correct: 5, total: 5), 7.5)
        XCTAssertEqual(Placement.band(correct: 0, total: 5), 4.5)
        XCTAssertEqual(Placement.combine(check: 6, pte: 7), 6.5)
        XCTAssertEqual(Placement.combine(check: nil, pte: 7), 7)
        XCTAssertNil(Placement.combine(check: nil, pte: nil))
    }

    /// Every answer key in the app must score full marks with the app's own grader.
    func testEveryBundledAnswerIsAccepted() throws {
        let content = ContentStore()
        XCTAssertNil(content.loadError)
        var sets: [QuestionSet] = content.listening
        sets += content.reading
        if let p = content.placement { sets += [p.listening, p.reading] as [QuestionSet] }
        for set in sets {
            for answerIndex in 0..<6 {
                var answers: [String: String] = [:]
                for q in set.questions { answers[q.id] = q.answers.indices.contains(answerIndex) ? q.answers[answerIndex] : q.answers[0] }
                let r = Scorer.score(set: set, answers: answers)
                XCTAssertEqual(r.correct, r.total, "\(set.id): \(r.missed.map(\.question.id))")
            }
        }
    }

    func testBundledContentMeetsTheMinimum() {
        let c = ContentStore()
        XCTAssertGreaterThanOrEqual(Set(c.listening.map { $0.test ?? 1 }).count, 3)
        XCTAssertGreaterThanOrEqual(c.reading.count, 3)
        XCTAssertGreaterThanOrEqual(c.writing.count, 10)
        XCTAssertTrue(c.writing.allSatisfy { $0.model != nil })
        XCTAssertGreaterThanOrEqual(c.speaking.part1.count + c.speaking.part2.count, 30)
        XCTAssertGreaterThanOrEqual(c.vocab.count, 200)
    }
}
