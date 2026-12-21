import XCTest
@testable import BandUp

final class ServiceTests: XCTestCase {
    // MARK: Weekly report

    private func lines(_ missing: Skill? = nil) -> [WeeklyReport.SkillLine] {
        Skill.allCases.map { .init(skill: $0, activities: $0 == missing ? 0 : 2, accuracy: 0.8) }
    }
    private let strong: [Skill: Double] = [.listening: 8, .reading: 8, .writing: 7.5, .speaking: 7.5]

    private func title(done: Int = 7, planned: Int = 7, missing: Skill? = nil, weakest: (String, Double)? = nil, due: Int = 0, bands: [Skill: Double]? = nil) -> String {
        WeeklyReport.recommend(done: done, planned: planned, lines: lines(missing), weakest: weakest, dueCards: due, bands: bands ?? strong, goal: 7.5, dailyMinutes: 60).title
    }

    func testOneRecommendationInOrderOfImportance() {
        XCTAssertEqual(title(done: 0), "Start with one short batch")
        XCTAssertEqual(title(done: 2, missing: .writing), "Make the plan easier to keep")
        XCTAssertEqual(title(missing: .writing, weakest: ("Matching Headings", 0.4)), "Bring Writing back")
        XCTAssertEqual(title(weakest: ("Matching Headings", 0.4), due: 90), "Work on Matching Headings")
        XCTAssertEqual(title(weakest: ("Matching Headings", 0.9), due: 90), "Catch up on words")
        XCTAssertEqual(title(bands: [.listening: 8, .reading: 7, .writing: 6.5, .speaking: 7]), "Push Writing towards 7.5")
        XCTAssertEqual(title(), "Practise under exam conditions")
    }

    func testReportCountsTheLastSevenDays() {
        var d = ProgressData()
        let now = Fixture.day("2026-12-22").addingTimeInterval(3600 * 12)
        d.days["2026-12-16"] = DayRecord(seconds: 600, completed: true)
        d.days["2026-12-15"] = DayRecord(seconds: 6000, completed: true)
        d.days["2026-12-22"] = DayRecord(seconds: 1200, completed: true)
        let r = WeeklyReport.make(data: d, bands: [:], now: now, calendar: Fixture.calendar)
        XCTAssertEqual(r.minutes, 30)
        XCTAssertEqual(r.batchesDone, 2)
        XCTAssertEqual(r.activeDays, 2)
    }

    func testReportCountsPlannedDaysWithoutPractice() {
        var d = ProgressData()
        let step = PlanStep(id: "s", kind: .words, title: "Words", detail: "", minutes: 5, itemId: nil, batch: 0)
        d.week = WeekPlan(start: "2026-12-20", phase: .foundation, days: ["2026-12-20", "2026-12-21", "2026-12-22", "2026-12-23"].map { DayPlan(key: $0, steps: [step]) })
        d.days["2026-12-20"] = DayRecord(plan: [step], done: ["s"], completed: true)
        d.days["2026-12-22"] = DayRecord(plan: [step])
        let r = WeeklyReport.make(data: d, bands: [:], now: Fixture.day("2026-12-22").addingTimeInterval(3600), calendar: Fixture.calendar)
        XCTAssertEqual(r.batchesDone, 1)
        XCTAssertEqual(r.batchesPlanned, 3, "The skipped day counts, tomorrow doesn't")
    }

    // MARK: Essay checks

    func testEssayCheckerFindsCommonErrors() {
        let text = "Nowadays, many peoples use internet. In the other hand, it's more easier to find informations.\n\nAlthough it is cheap, but i prefer books."
        let titles = EssayChecker.check(text, task: 2).map(\.title)
        for t in ["Too short", "Paragraphs", "Irregular plural", "Fixed phrase", "Contractions", "Double comparative", "Uncountable noun", "Although ... but", "Small i"] {
            XCTAssertTrue(titles.contains(t), t)
        }
    }

    /// The model answers are good English, so the checker must not report errors in them.
    func testEssayCheckerIsQuietOnModelAnswers() {
        for t in ContentStore().writing {
            let fixes = EssayChecker.check(t.model ?? "", task: t.task).filter { $0.level == .fix }
            XCTAssertTrue(fixes.isEmpty, "\(t.id): \(fixes)")
        }
    }

    func testSpeechMetrics() {
        XCTAssertEqual(SpeechMetrics.wordsPerMinute(transcript: Array(repeating: "word", count: 60).joined(separator: " "), seconds: 30), 120)
        XCTAssertNil(SpeechMetrics.wordsPerMinute(transcript: "hi", seconds: 30))
        XCTAssertEqual(SpeechMetrics.fillerCount("Um, I think, uh, yes. Umbrella."), 2)
    }

    func testTranscriptKeepsWhatWasSaidBeforeAPause() {
        func join(_ results: [(String, Bool)]) -> String {
            var j = TranscriptJoiner()
            for (text, ends) in results { j.add(text, endsUtterance: ends) }
            return j.text
        }
        XCTAssertEqual(join([("I", false), ("I study", false), ("I study medicine in Riyadh.", false)]), "I study medicine in Riyadh.")
        XCTAssertEqual(join([("I study medicine in Riyadh.", true), ("I", false), ("I like it.", true)]), "I study medicine in Riyadh. I like it.", "Starts again after a marked end")
        XCTAssertEqual(join([("I study medicine in Riyadh.", false), ("It", false), ("It is hard.", false), ("", true)]), "I study medicine in Riyadh. It is hard.", "Starts again without a mark, and an empty final result")
        XCTAssertEqual(join([("I study medicine.", true), ("I study medicine. It is hard.", true)]), "I study medicine. It is hard.", "One growing text")
        XCTAssertEqual(join([("I study medicine in Riyadh.", true), ("It is hard.", false), ("I study medicine in Riyadh. It is hard.", true)]), "I study medicine in Riyadh. It is hard.", "Full text at the end")
    }

    func testTextDiff() {
        XCTAssertEqual(TextDiff.additions(old: "the cat sat", new: "the black cat sat down"), [1, 4])
        XCTAssertTrue(TextDiff.additions(old: "same text", new: "same text").isEmpty)
    }

    // MARK: AI

    func testClaudeRequest() throws {
        let r = try AIClient.request(AIConfig(provider: .claude, model: "m", baseURL: "", key: "k"), prompt: "Hi")
        XCTAssertEqual(r.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(r.value(forHTTPHeaderField: "x-api-key"), "k")
        XCTAssertNotNil(r.value(forHTTPHeaderField: "anthropic-version"))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(r.httpBody)) as? [String: Any])
        XCTAssertEqual(body["model"] as? String, "m")
        XCTAssertNotNil(body["max_tokens"])
    }

    func testOpenAICompatibleRequest() throws {
        let r = try AIClient.request(AIConfig(provider: .openAICompatible, model: "m", baseURL: "https://example.com/v1/", key: "k"), prompt: "Hi")
        XCTAssertEqual(r.url?.absoluteString, "https://example.com/v1/chat/completions")
        XCTAssertEqual(r.value(forHTTPHeaderField: "authorization"), "Bearer k")
        XCTAssertThrowsError(try AIClient.request(AIConfig(provider: .openAICompatible, model: "m", baseURL: "http://example.com", key: "k"), prompt: "Hi"), "A key is never sent without https")
    }

    func testReplyParsing() throws {
        let claude = #"{"content": [{"type": "thinking", "thinking": "x"}, {"type": "text", "text": "Hello"}]}"#
        XCTAssertEqual(try AIClient.text(from: Data(claude.utf8), provider: .claude), "Hello")
        let other = #"{"choices": [{"message": {"role": "assistant", "content": "Hi"}}]}"#
        XCTAssertEqual(try AIClient.text(from: Data(other.utf8), provider: .openAICompatible), "Hi")
        XCTAssertThrowsError(try AIClient.text(from: Data("{}".utf8), provider: .claude))
    }

    func testFeedbackParsing() throws {
        let reply = """
        Here is the marking:
        ```json
        {"criteria": [{"name": "Task Response", "band": 6.5, "comment": "c"}, {"name": "Lexical Resource", "band": "7", "comment": ""}, {"name": "Grammar", "band": 12}],
         "strengths": ["s"], "corrections": [{"original": "a", "better": "b", "why": "w"}, {"original": "x", "better": "x"}], "priorities": ["p"], "improved": ""}
        ```
        """
        let f = try FeedbackParser.parse(reply, criteria: [])
        XCTAssertEqual(f.criteria.map(\.band), [6.5, 7, 9])
        XCTAssertEqual(f.overall, 7.5)
        XCTAssertEqual(f.corrections.count, 1)
        XCTAssertNil(f.improved)
        XCTAssertThrowsError(try FeedbackParser.parse("Sorry, I can't.", criteria: []))
    }

    // MARK: Quiz

    func testQuizSpreadsTheRightAnswer() {
        let bank = ContentStore().vocab
        var rng = SystemRandomNumberGenerator()
        let quiz = QuizBuilder.make(learning: Array(bank.prefix(5)), bank: bank, count: 12, using: &rng)
        XCTAssertEqual(quiz.count, 12)
        XCTAssertEqual(Dictionary(grouping: quiz, by: \.answer).mapValues(\.count), [0: 3, 1: 3, 2: 3, 3: 3])
        for q in quiz {
            XCTAssertEqual(q.options[q.answer], q.word.word)
            XCTAssertEqual(Set(q.options).count, 4)
        }
    }

    // MARK: Text tools

    func testWordAndSentencePicking() {
        let text = "Water is scarce. The well-known qanat isn't new." as NSString
        func word(_ i: Int) -> String? { WordTextView.Coordinator.wordRange(in: text, at: i).map(text.substring) }
        XCTAssertEqual(word(1), "Water")
        XCTAssertEqual(word(5), "Water", "Just after the last letter")
        XCTAssertEqual(word(24), "well-known")
        XCTAssertEqual(WordTextView.Coordinator.sentence(in: text, at: 24), "The well-known qanat isn't new.")
    }

    func testQuotesTakeTurns() {
        let c = ContentStore()
        let today = Fixture.day("2026-12-22")
        XCTAssertEqual(c.quote(for: today), c.quote(for: today.addingTimeInterval(3600 * 20)))
        XCTAssertNotEqual(c.quote(for: today)?.lang, c.quote(for: Day.start(byAdding: 1, to: today))?.lang)
    }
}
