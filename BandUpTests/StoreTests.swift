import XCTest
@testable import BandUp

final class StoreTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func sample() -> ProgressData {
        var d = ProgressData()
        d.settings.targetBand = 8.5
        d.settings.examDate = Date(timeIntervalSince1970: 1_900_000_000)   // backups keep whole seconds
        d.settings.practiceTimes = [600, 1200]
        d.attempts = [Attempt(id: UUID(), date: Date(timeIntervalSince1970: 1_000_000), skill: .reading, itemId: "r1", itemTitle: "T", mode: .test, correct: 9, total: 13,
                              seconds: 900, byKind: ["K": KindScore(correct: 9, total: 13)], answers: ["q": "TRUE"], topic: "History")]
        d.cards = ["analyse": CardState(ease: 2.36, interval: 6, reps: 2, due: Date(timeIntervalSince1970: 2_000_000), reviews: 3, lapses: 1)]
        d.drafts = ["w1": WritingDraft(text: "Hello", updated: Date(timeIntervalSince1970: 3_000_000), secondsUsed: 40)]
        let fb = AIFeedback(overall: 7, criteria: [.init(name: "Task Response", band: 7, comment: "ok")], strengths: ["a"], corrections: [], priorities: ["b"], improved: nil)
        d.revisions = [WritingRevision(id: UUID(), date: Date(timeIntervalSince1970: 4_000_000), taskId: "w1", taskTitle: "T", text: "Hello", seconds: 40, selfBands: ["A": 6], feedback: fb)]
        d.speakingLogs = [SpeakingLog(id: UUID(), date: Date(timeIntervalSince1970: 5_000_000), itemId: "p1", title: "P", answers: [SpokenAnswer(question: "Q", file: "a.m4a", seconds: 20, transcript: "hi")])]
        d.customWords = [CustomWord(word: "Qanat", context: "c", added: Date(timeIntervalSince1970: 6_000_000), meaning: "m")]
        d.days = ["2026-12-20": DayRecord(plan: [PlanStep(id: "s", kind: .words, title: "Words", detail: "", minutes: 5, itemId: nil, batch: 0)], done: ["s"], seconds: 300, newWords: 4, completed: true)]
        d.manualScores = [ManualScore(id: UUID(), date: Date(timeIntervalSince1970: 7_000_000), skill: .writing, itemId: "w1", itemTitle: "T", band: 6.5, source: .ai)]
        d.baseline = ["listening": 7]
        d.highlights = ["r1": [[3, 9]]]
        d.lastUsedItems = ["r1": Date(timeIntervalSince1970: 8_000_000)]
        return d
    }

    func testSwiftDataRoundTripAndUpdates() throws {
        let url = folder.appendingPathComponent("test.store")
        var d = sample()
        do {
            let s = try SwiftDataStorage(url: url)
            XCTAssertNil(s.load(), "A new database is empty")
            try s.save(d)
            d.cards["analyse"]?.interval = 15
            d.cards["benefit"] = CardState(due: Date(timeIntervalSince1970: 2_500_000))
            d.drafts = [:]
            d.settings.targetBand = 7.5
            try s.save(d)
        }
        let loaded = try XCTUnwrap(SwiftDataStorage(url: url).load())
        XCTAssertEqual(loaded, d)
    }

    func testVersion1FileIsImported() throws {
        let old = """
        {"version": 1, "attempts": [], "cards": {"analyse": {"box": 3, "due": "2026-12-20T00:00:00Z", "reviews": 4, "lapses": 0}},
         "customWords": [{"word": "sawdust", "context": "x", "added": "2026-12-20T10:00:00Z"}],
         "days": {"2026-12-20": {"plan": [{"id": "2026-12-20-words", "kind": "words", "title": "Words", "detail": "d", "minutes": 5}], "done": ["2026-12-20-words"], "seconds": 600, "newWords": 5, "completed": true}},
         "manualScores": [{"id": "7E2B3E0A-5C2F-4C59-9B7C-0E5C5E0C1A11", "date": "2026-12-20T10:00:00Z", "skill": "writing", "itemId": "w2-arts", "itemTitle": "Task 2", "band": 6.5}],
         "settings": {"onboarded": true, "reminderHour": 21, "reminderMinute": 15, "sessionMinutes": 45, "targetBand": 8.0, "speechRate": 0.9}}
        """
        try Data(old.utf8).write(to: folder.appendingPathComponent("progress.json"))
        let storage = try SwiftDataStorage(url: nil)
        let store = ProgressStore(storage: storage, documents: folder)
        XCTAssertEqual(store.settings.practiceTimes, [21 * 60 + 15])
        XCTAssertEqual(store.settings.sessionMinutes, 45)
        XCTAssertEqual(store.settings.setupVersion, 0, "The new setup is offered once")
        XCTAssertEqual(store.data.cards["analyse"]?.interval, 7)
        XCTAssertEqual(store.data.customWords.first?.word, "sawdust")
        XCTAssertEqual(store.data.days["2026-12-20"]?.keepsStreak, true)
        XCTAssertEqual(store.estimate(.writing), 6.5)
        XCTAssertEqual(storage.load(), store.data, "Imported into the database")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("progress-version1.json").path))
    }

    private func write(_ d: ProgressData, to name: String, written: Date) throws {
        let file = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try ProgressStore.encoder.encode(d).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: written], ofItemAtPath: file.path)
    }

    func testOldVersion1FileDoesNotReplaceNewerBackup() throws {
        let newer = sample()
        var old = newer
        old.settings.targetBand = 6
        try write(old, to: "progress.json", written: Date(timeIntervalSinceNow: -30 * 86_400))
        try write(newer, to: "Backups/BandUp-2026-12-20.json", written: Date(timeIntervalSinceNow: -86_400))
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        XCTAssertEqual(store.data, newer)
        XCTAssertNotNil(store.storageNotice)
    }

    func testFallbackFileIsPickedUpAgain() throws {
        let newest = sample()
        try write(ProgressData(), to: "progress.json", written: Date(timeIntervalSinceNow: -86_400))
        try write(newest, to: "progress-fallback.json", written: Date())
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        XCTAssertEqual(store.data, newest)
        XCTAssertNil(store.storageNotice)
    }

    func testDamagedDatabaseIsSetAside() throws {
        let url = folder.appendingPathComponent("Database/BandUp.store")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x5A, count: 20_000).write(to: url)
        do {
            let opened = SwiftDataStorage.open(url)
            XCTAssertTrue(opened.wasDamaged)
            try XCTUnwrap(opened.storage).save(sample())
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertTrue(names.contains { $0.hasPrefix("Database-damaged-") }, "The damaged file is kept")
        let again = SwiftDataStorage.open(url)
        XCTAssertFalse(again.wasDamaged)
        XCTAssertEqual(again.storage?.load()?.settings.targetBand, 8.5)
    }

    func testWeeklyCopiesLeaveOtherFilesAlone() throws {
        for day in 10...17 { try write(sample(), to: "Backups/BandUp-2024-01-\(day).json", written: Date(timeIntervalSinceNow: -86_400)) }
        try write(sample(), to: "Backups/BandUp-backup-2024-01-01.json", written: Date(timeIntervalSinceNow: -86_400))
        let storage = try SwiftDataStorage(url: nil)
        try storage.save(sample())
        _ = ProgressStore(storage: storage, documents: folder)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("Backups").path)
        XCTAssertTrue(names.contains("BandUp-\(Day.key(Date())).json"), "A new weekly copy is due")
        XCTAssertTrue(names.contains("BandUp-backup-2024-01-01.json"))
        XCTAssertFalse(names.contains("BandUp-2024-01-10.json"), "The oldest weekly copy goes")
    }

    func testBackupRoundTrip() throws {
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        let d = sample()
        try store.importData(try ProgressStore.encoder.encode(d))
        XCTAssertEqual(try ProgressStore.decoder.decode(ProgressData.self, from: store.exportData()), d)
        XCTAssertThrowsError(try store.importData(Data("nope".utf8)))
        XCTAssertThrowsError(try store.importData(Data(#"{"name": "another app"}"#.utf8)), "Any other JSON file")
        XCTAssertEqual(store.data, d, "A bad file changes nothing")
    }

    func testPlanCompletionAndStreak() throws {
        let content = ContentStore()
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        store.update { $0.settings.sessionMinutes = 60 }
        store.ensurePlan(content.catalog)
        XCTAssertEqual(store.todayBatches.count, 2)
        XCTAssertEqual(store.streak, 0)
        for s in store.todayBatches[0].steps { store.complete(s.kind, itemId: s.itemId) }
        XCTAssertGreaterThanOrEqual(store.today.batchesDone, 1)
        XCTAssertEqual(store.streak, 1, "One finished batch is enough")
        for s in store.today.plan { store.complete(s.kind, itemId: s.itemId) }
        XCTAssertTrue(store.today.completed)
        store.update { $0.days[Day.key(Day.start(byAdding: -1, to: Date()))] = DayRecord(completed: true) }
        XCTAssertEqual(store.streak, 2)
    }

    func testRebuildKeepsFinishedWork() throws {
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        let catalog = ContentStore().catalog
        store.ensurePlan(catalog)
        store.complete(.words)
        store.update { $0.settings.sessionMinutes = 60 }
        store.rebuildPlan(catalog)
        XCTAssertEqual(store.todayBatches.count, 2)
        XCTAssertTrue(store.today.plan.contains { $0.kind == .words && store.isDone($0) })
    }

    func testRebuildKeepsTodaysStreak() throws {
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        let words = PlanStep(id: "v1", kind: .words, title: "Words", detail: "", minutes: 5, itemId: nil)
        store.update { d in
            d.days[Day.key(Date())] = DayRecord(plan: [words], done: ["v1"], completed: true)
            d.settings.sessionMinutes = 60
        }
        XCTAssertEqual(store.streak, 1)
        store.rebuildPlan(Fixture.catalog)
        XCTAssertEqual(store.streak, 1)
        XCTAssertFalse(store.todayBatches.allSatisfy { store.today.isBatchDone($0) }, "The new plan is still open")
    }

    func testStepCountsBeforeTheNewDayHasItsPlan() throws {
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        store.ensurePlan(Fixture.catalog)
        store.update { $0.days = [:] }
        store.complete(.words)
        XCTAssertTrue(store.today.plan.contains { $0.kind == .words && store.isDone($0) })
    }

    func testTimeAwayIsNotPractice() throws {
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        store.leftApp(at: Date(timeIntervalSinceNow: -900))
        store.returnedToApp(at: Date(timeIntervalSinceNow: -300))
        store.addTime(1000)
        XCTAssertEqual(Double(store.today.seconds), 400, accuracy: 2)
        store.addTime(1000, onScreen: false)
        XCTAssertEqual(Double(store.today.seconds), 1400, accuracy: 2)
    }

    func testLateMarkingKeepsNewerResults() throws {
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        let early = SpeakingLog(id: UUID(), date: Date(), itemId: "p1", title: "P", answers: [SpokenAnswer(question: "Q", file: "a.m4a", seconds: 20, transcript: nil)])
        store.save(early)
        var ready = early
        ready.answers[0].transcript = "hello"
        ready.selfBands = ["Pronunciation": 7]
        store.save(ready)
        var marked = early
        marked.feedback = AIFeedback(overall: 7, criteria: [], strengths: [], corrections: [], priorities: [], improved: nil)
        store.save(marked)
        XCTAssertEqual(store.data.speakingLogs.count, 1)
        XCTAssertEqual(store.data.speakingLogs[0].answers[0].transcript, "hello")
        XCTAssertEqual(store.data.speakingLogs[0].selfBands, ["Pronunciation": 7])
        XCTAssertEqual(store.data.speakingLogs[0].feedback?.overall, 7)
    }

    func testWritingClockStopsWhileThePhoneIsLocked() throws {
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        let model = WritingModel(task: try XCTUnwrap(ContentStore().writing.first))
        model.load(store)
        let start = Date()
        for s in 1...4 { model.tick(start.addingTimeInterval(Double(s))) }
        model.tick(start.addingTimeInterval(3604))
        XCTAssertEqual(Double(model.used), 4, accuracy: 1)
        model.tick(start.addingTimeInterval(3605))
        XCTAssertEqual(Double(model.used), 5, accuracy: 1)
    }

    func testWidgetLinkKeepsAnActivityOpen() throws {
        let app = AppState()
        let link = try XCTUnwrap(URL(string: "bandup://today"))
        app.tab = .practice
        app.practicePath = [.reading("r1")]
        app.open(url: link)
        XCTAssertEqual(app.tab, .practice)
        XCTAssertEqual(app.practicePath, [.reading("r1")])
        app.practicePath = []
        app.open(url: link)
        XCTAssertEqual(app.tab, .today)
    }

    func testEstimatesWeighOutsideMarkingMore() throws {
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        store.update { $0.baseline = ["speaking": 6.5] }
        XCTAssertEqual(store.estimate(.speaking), 6.5)
        XCTAssertNil(store.estimate(.reading))
        store.setBand(id: UUID(), skill: .speaking, itemId: "a", title: "", band: 8, source: .selfRated)
        store.setBand(id: UUID(), skill: .speaking, itemId: "b", title: "", band: 6.5, source: .marked)
        XCTAssertEqual(store.estimate(.speaking), 7)   // (8 + 6.5 x 2) / 3
        let id = UUID()
        store.setBand(id: id, skill: .writing, itemId: "w", title: "", band: 6, source: .selfRated)
        store.setBand(id: id, skill: .writing, itemId: "w", title: "", band: 7, source: .ai)
        XCTAssertEqual(store.data.manualScores.filter { $0.id == id }.count, 1)
        XCTAssertEqual(store.estimate(.writing), 7)
    }

    func testSavingWords() throws {
        let content = ContentStore()
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        XCTAssertEqual(store.saveWord("analysed", context: "", content: content), .fromBank)
        XCTAssertNotNil(store.data.cards["analyse"])
        XCTAssertEqual(store.saveWord("Analyse", context: "", content: content), .alreadySaved)
        XCTAssertEqual(store.saveWord("qanat,", context: "A qanat is a tunnel.", content: content), .added)
        XCTAssertEqual(store.data.customWords.first?.word, "qanat")
        XCTAssertEqual(store.saveWord(" . ", context: "", content: content), .invalid)
    }

    func testMissedQuizWordJoinsTheReview() throws {
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        store.bringBack("analyse")
        XCTAssertEqual(store.dueCardIds(), ["analyse"])
    }

    func testWidgetSnapshot() throws {
        let content = ContentStore()
        let store = ProgressStore(storage: try SwiftDataStorage(url: nil), documents: folder)
        store.ensurePlan(content.catalog)
        let s = WidgetBridge.snapshot(progress: store, content: content)
        XCTAssertEqual(s.days.count, 7)
        XCTAssertEqual(s.day(Date())?.batches.count, 1)
        let sample = WidgetSnapshot.sample
        XCTAssertEqual(sample.liveStreak(on: Date()), 12)
        XCTAssertEqual(sample.liveStreak(on: Day.start(byAdding: 1, to: Date())), 12, "Still alive the next day")
        XCTAssertEqual(sample.liveStreak(on: Day.start(byAdding: 2, to: Date())), 0)
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(s)), s)
    }
}
