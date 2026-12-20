import Foundation
import Observation
import SwiftUI

/// Owns the user's progress and saves it to Documents/progress.json.
@Observable
final class ProgressStore {
    private(set) var data = ProgressData()
    /// In demo mode (simulator screenshots) nothing is written to disk.
    @ObservationIgnored private var demo = false
    @ObservationIgnored private var pendingSave: DispatchWorkItem?

    @ObservationIgnored let fileURL: URL
    @ObservationIgnored let backupsURL: URL

    init(demo: Bool = false) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("progress.json")
        backupsURL = docs.appendingPathComponent("Backups", isDirectory: true)
        self.demo = demo
        if !demo { load() }
    }

    // MARK: Persistence

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private func load() {
        guard let raw = try? Data(contentsOf: fileURL) else { return }
        if let decoded = try? Self.decoder.decode(ProgressData.self, from: raw) {
            data = decoded
            weeklySnapshot()
        } else {
            // Keep the unreadable file instead of overwriting it.
            let stamp = Int(Date().timeIntervalSince1970)
            try? FileManager.default.copyItem(at: fileURL, to: fileURL.deletingLastPathComponent().appendingPathComponent("progress-unreadable-\(stamp).json"))
        }
    }

    func update(_ change: (inout ProgressData) -> Void) {
        change(&data)
        scheduleSave()
    }

    private func scheduleSave() {
        guard !demo else { return }
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    func saveNow() {
        guard !demo else { return }
        pendingSave?.cancel()
        pendingSave = nil
        if let raw = try? Self.encoder.encode(data) {
            try? raw.write(to: fileURL, options: .atomic)
        }
    }

    /// Keeps a weekly copy in Documents/Backups (visible in the Files app). Keeps the newest 6.
    private func weeklySnapshot() {
        let fm = FileManager.default
        try? fm.createDirectory(at: backupsURL, withIntermediateDirectories: true)
        let files = ((try? fm.contentsOfDirectory(at: backupsURL, includingPropertiesForKeys: [.creationDateKey])) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let newest = files.first.flatMap { try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate }
        if newest == nil || newest! < weekAgo, let raw = try? Self.encoder.encode(data) {
            let name = "BandUp-\(Day.key(Date())).json"
            try? raw.write(to: backupsURL.appendingPathComponent(name), options: .atomic)
        }
        for old in files.dropFirst(6) { try? fm.removeItem(at: old) }
    }

    func exportData() -> Data { (try? Self.encoder.encode(data)) ?? Data() }

    func importData(_ raw: Data) throws {
        let decoded = try Self.decoder.decode(ProgressData.self, from: raw)
        data = decoded
        saveNow()
    }

    func markExported() { update { $0.lastExport = Date() } }

    // MARK: Settings

    var settings: AppSettings { data.settings }

    func setting<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { self.data.settings[keyPath: keyPath] },
            set: { value in
                self.update { $0.settings[keyPath: keyPath] = value }
                self.refreshReminders()
            }
        )
    }

    func refreshReminders() {
        guard !demo else { return }
        Reminders.reschedule(settings: data.settings, todayCompleted: today.completed)
    }

    // MARK: Days and streak

    var today: DayRecord { data.days[Day.key(Date())] ?? DayRecord() }

    func ensureTodayPlan(content: ContentStore) {
        let key = Day.key(Date())
        if let day = data.days[key], !day.plan.isEmpty { return }
        let plan = Planner.plan(for: Date(), data: data, content: content)
        update { d in
            var day = d.days[key] ?? DayRecord()
            day.plan = plan
            d.days[key] = day
        }
    }

    /// Rebuilds today's plan, keeping what is already done (after changing session length).
    func rebuildTodayPlan(content: ContentStore) {
        let key = Day.key(Date())
        let plan = Planner.plan(for: Date(), data: data, content: content)
        update { d in
            var day = d.days[key] ?? DayRecord()
            let doneKinds = Set(day.plan.filter { day.done.contains($0.id) }.map(\.kind))
            day.plan = plan
            day.done = plan.filter { doneKinds.contains($0.kind) }.map(\.id)
            day.completed = !plan.isEmpty && day.done.count == plan.count
            d.days[key] = day
        }
    }

    func addTime(_ seconds: Int) {
        guard seconds > 0 else { return }
        let key = Day.key(Date())
        update { d in
            var day = d.days[key] ?? DayRecord()
            day.seconds += seconds
            d.days[key] = day
        }
    }

    /// Marks today's step of this kind as done (any item of that kind counts).
    func complete(_ kind: StepKind) {
        let key = Day.key(Date())
        var justCompleted = false
        update { d in
            var day = d.days[key] ?? DayRecord()
            if let step = day.plan.first(where: { $0.kind == kind }), !day.done.contains(step.id) {
                day.done.append(step.id)
            }
            if !day.completed, !day.plan.isEmpty, day.plan.allSatisfy({ day.done.contains($0.id) }) {
                day.completed = true
                justCompleted = true
            }
            d.days[key] = day
        }
        if justCompleted { refreshReminders() }
    }

    func isDone(_ step: PlanStep) -> Bool { today.done.contains(step.id) }

    var streak: Int {
        var count = 0
        var date = Date()
        if !(data.days[Day.key(date)]?.completed ?? false) {
            date = Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
        }
        while data.days[Day.key(date)]?.completed == true {
            count += 1
            date = Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
        }
        return count
    }

    var totalMinutes: Int { data.days.values.reduce(0) { $0 + $1.seconds } / 60 }

    var daysToExam: Int? {
        guard data.settings.hasExamDate else { return nil }
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.startOfDay(for: data.settings.examDate)
        return Calendar.current.dateComponents([.day], from: start, to: end).day
    }

    func markUsed(_ itemId: String) {
        update { $0.lastUsedItems[itemId] = Date() }
    }

    // MARK: Attempts (Reading / Listening)

    @discardableResult
    func recordAttempt(set: QuestionSet, skill: Skill, mode: PracticeMode, answers: [String: String], seconds: Int) -> Attempt {
        var correct = 0
        var byKind: [String: KindScore] = [:]
        var newMistakes: [Mistake] = []
        for group in set.groups {
            for q in group.questions {
                let given = answers[q.id] ?? ""
                let ok = Grader.isCorrect(given, question: q, group: group)
                var ks = byKind[group.kind] ?? KindScore(correct: 0, total: 0)
                ks.total += 1
                if ok { correct += 1; ks.correct += 1 }
                byKind[group.kind] = ks
                if !ok {
                    newMistakes.append(Mistake(id: UUID(), date: Date(), skill: skill, itemId: set.id, questionId: q.id,
                                               kind: group.kind, yourAnswer: given, reviewed: false))
                }
            }
        }
        let attempt = Attempt(id: UUID(), date: Date(), skill: skill, itemId: set.id, itemTitle: set.title, mode: mode,
                              correct: correct, total: set.questions.count, seconds: seconds, byKind: byKind, answers: answers)
        update { d in
            d.attempts.append(attempt)
            // Replace older open mistakes for the same questions.
            let ids = Set(newMistakes.map(\.questionId))
            d.mistakes.removeAll { ids.contains($0.questionId) && !$0.reviewed }
            d.mistakes.append(contentsOf: newMistakes)
            d.lastUsedItems[set.id] = Date()
        }
        addTime(seconds)
        complete(skill == .listening ? .listening : .reading)
        return attempt
    }

    func attempts(for itemId: String) -> [Attempt] {
        data.attempts.filter { $0.itemId == itemId }.sorted { $0.date > $1.date }
    }

    func best(for itemId: String) -> Attempt? {
        data.attempts.filter { $0.itemId == itemId }.max { $0.percent < $1.percent }
    }

    var openMistakes: [Mistake] { data.mistakes.filter { !$0.reviewed }.sorted { $0.date > $1.date } }

    func setReviewed(_ mistake: Mistake) {
        update { d in
            if let i = d.mistakes.firstIndex(where: { $0.id == mistake.id }) { d.mistakes[i].reviewed = true }
        }
    }

    // MARK: Writing / Speaking

    func logBand(skill: Skill, itemId: String, title: String, band: Double) {
        update { d in
            d.manualScores.append(ManualScore(id: UUID(), date: Date(), skill: skill, itemId: itemId, itemTitle: title, band: band))
        }
    }

    func draft(_ taskId: String) -> WritingDraft? { data.drafts[taskId] }

    func saveDraft(_ taskId: String, text: String, seconds: Int) {
        update { $0.drafts[taskId] = WritingDraft(text: text, updated: Date(), secondsUsed: seconds) }
    }

    func clearDraft(_ taskId: String) { update { $0.drafts[taskId] = nil } }

    // MARK: Band estimates

    func estimate(_ skill: Skill) -> Double? {
        switch skill {
        case .listening, .reading:
            var correct = 0, total = 0
            for a in data.attempts.filter({ $0.skill == skill }).sorted(by: { $0.date > $1.date }) {
                correct += a.correct
                total += a.total
                if total >= 40 { break }
            }
            guard total >= 10 else { return nil }
            return Bands.scaledBand(skill: skill, correct: correct, total: total)
        case .writing, .speaking:
            let recent = data.manualScores.filter { $0.skill == skill }.sorted { $0.date > $1.date }.prefix(3)
            guard !recent.isEmpty else { return nil }
            return Bands.roundHalf(recent.map(\.band).reduce(0, +) / Double(recent.count))
        }
    }

    var overallEstimate: Double? {
        let bands = Skill.allCases.compactMap { estimate($0) }
        guard bands.count == 4 else { return nil }
        return Bands.overall(bands)
    }

    struct BandPoint: Identifiable {
        let id = UUID()
        let date: Date
        let skill: Skill
        let band: Double
    }

    var bandHistory: [BandPoint] {
        let a = data.attempts.map { BandPoint(date: $0.date, skill: $0.skill, band: $0.band) }
        let m = data.manualScores.map { BandPoint(date: $0.date, skill: $0.skill, band: $0.band) }
        return (a + m).sorted { $0.date < $1.date }
    }

    struct KindStat: Identifiable {
        var id: String { "\(skill.rawValue)-\(kind)" }
        let skill: Skill
        let kind: String
        let correct: Int
        let total: Int
        var accuracy: Double { total == 0 ? 0 : Double(correct) / Double(total) }
    }

    /// Accuracy per question type over the last 180 days, weakest first.
    var kindStats: [KindStat] {
        let since = Calendar.current.date(byAdding: .day, value: -180, to: Date()) ?? .distantPast
        var merged: [String: (Skill, String, Int, Int)] = [:]
        for a in data.attempts where a.date >= since {
            for (kind, s) in a.byKind {
                let key = "\(a.skill.rawValue)|\(kind)"
                let cur = merged[key] ?? (a.skill, kind, 0, 0)
                merged[key] = (cur.0, cur.1, cur.2 + s.correct, cur.3 + s.total)
            }
        }
        return merged.values
            .map { KindStat(skill: $0.0, kind: $0.1, correct: $0.2, total: $0.3) }
            .sorted { $0.accuracy == $1.accuracy ? $0.total > $1.total : $0.accuracy < $1.accuracy }
    }

    /// Recent accuracy (last 5 attempts) — used by the planner to find the weaker skill.
    func recentAccuracy(_ skill: Skill) -> Double? {
        let recent = data.attempts.filter { $0.skill == skill }.sorted { $0.date > $1.date }.prefix(5)
        let total = recent.reduce(0) { $0 + $1.total }
        guard total > 0 else { return nil }
        return Double(recent.reduce(0) { $0 + $1.correct }) / Double(total)
    }

    // MARK: Words (spaced repetition)

    enum Grade { case again, good, easy }

    /// Days until the next review for each box.
    static let intervals = [0, 1, 3, 7, 14, 30, 60, 120]

    func dueCardIds(now: Date = Date()) -> [String] {
        data.cards.filter { $0.value.due <= now }.sorted { $0.value.due < $1.value.due }.map(\.key)
    }

    func newCardIds(content: ContentStore) -> [String] {
        let remaining = max(0, data.settings.newWordsPerDay - today.newWords)
        guard remaining > 0 else { return [] }
        let custom = data.customWords.map(\.id).filter { data.cards[$0] == nil }
        let bank = content.vocab.map(\.id).filter { data.cards[$0] == nil }
        return Array((custom + bank).prefix(remaining))
    }

    func review(_ id: String, grade: Grade) {
        let now = Date()
        let key = Day.key(now)
        update { d in
            let existing = d.cards[id]
            let isNew = existing == nil
            var card = existing ?? CardState(box: 0, due: now, reviews: 0, lapses: 0)
            card.reviews += 1
            switch grade {
            case .again:
                card.lapses += isNew ? 0 : 1
                card.box = isNew ? 0 : max(1, card.box - 2)
                card.due = now.addingTimeInterval(60)  // comes back in this session
            case .good:
                card.box = min(Self.intervals.count - 1, card.box + 1)
                card.due = Day.start(byAdding: Self.intervals[card.box], to: now)
            case .easy:
                card.box = min(Self.intervals.count - 1, card.box + 2)
                card.due = Day.start(byAdding: Self.intervals[card.box], to: now)
            }
            d.cards[id] = card
            if isNew {
                var day = d.days[key] ?? DayRecord()
                day.newWords += 1
                d.days[key] = day
            }
        }
    }

    var learnedCount: Int { data.cards.values.filter { $0.box >= 3 }.count }

    func addCustomWord(_ word: String, context: String) {
        let clean = word.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !clean.isEmpty, clean.count < 40 else { return }
        update { d in
            guard !d.customWords.contains(where: { $0.word.lowercased() == clean.lowercased() }) else { return }
            d.customWords.append(CustomWord(word: clean, context: context, added: Date()))
        }
    }

    func removeCustomWord(_ w: CustomWord) {
        update { d in
            d.customWords.removeAll { $0.id == w.id }
            d.cards[w.id] = nil
        }
    }

    // MARK: Highlights

    func highlights(_ passageId: String) -> [NSRange] {
        (data.highlights[passageId] ?? []).compactMap { $0.count == 2 ? NSRange(location: $0[0], length: $0[1]) : nil }
    }

    func addHighlight(_ range: NSRange, passageId: String) {
        guard range.length > 0 else { return }
        update { $0.highlights[passageId, default: []].append([range.location, range.length]) }
    }

    func clearHighlights(_ passageId: String) { update { $0.highlights[passageId] = nil } }

    // MARK: Demo data (simulator screenshots only)

    func seedDemo(content: ContentStore) {
        var d = ProgressData()
        d.settings.onboarded = true
        d.settings.hasExamDate = true
        d.settings.examDate = Calendar.current.date(byAdding: .day, value: 142, to: Date()) ?? Date()
        let cal = Calendar.current
        for offset in 1...9 {
            let date = cal.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            d.days[Day.key(date)] = DayRecord(plan: [], done: [], seconds: 1500 + offset * 60, newWords: 8, completed: true)
        }
        let scores: [(Skill, Int, Int, Int)] = [(.listening, 6, 10, 12), (.reading, 8, 13, 10), (.listening, 7, 10, 8), (.reading, 9, 13, 5),
                                                 (.listening, 8, 10, 3), (.reading, 10, 13, 2)]
        for (skill, c, t, ago) in scores {
            let set: QuestionSet? = skill == .listening ? content.listening.first : content.reading.first
            guard let set else { continue }
            var byKind: [String: KindScore] = [:]
            for (i, g) in set.groups.enumerated() {
                let n = g.questions.count
                byKind[g.kind] = KindScore(correct: max(0, n - (i % 3)), total: n)
            }
            d.attempts.append(Attempt(id: UUID(), date: cal.date(byAdding: .day, value: -ago, to: Date()) ?? Date(), skill: skill,
                                      itemId: set.id, itemTitle: set.title, mode: .practice, correct: c, total: t,
                                      seconds: 900, byKind: byKind, answers: [:]))
        }
        d.manualScores.append(ManualScore(id: UUID(), date: cal.date(byAdding: .day, value: -4, to: Date()) ?? Date(), skill: .writing, itemId: "demo", itemTitle: "Task 2", band: 6.5))
        d.manualScores.append(ManualScore(id: UUID(), date: cal.date(byAdding: .day, value: -2, to: Date()) ?? Date(), skill: .speaking, itemId: "demo", itemTitle: "Part 2", band: 7.0))
        for w in content.vocab.prefix(24) {
            d.cards[w.id] = CardState(box: Int.random(in: 1...4), due: Date().addingTimeInterval(-60), reviews: 3, lapses: 0)
        }
        if let p = content.reading.first, let q = p.questions.first {
            d.mistakes.append(Mistake(id: UUID(), date: Date(), skill: .reading, itemId: p.id, questionId: q.id, kind: p.groups[0].kind, yourAnswer: "FALSE", reviewed: false))
        }
        data = d
        ensureTodayPlan(content: content)
        if let first = data.days[Day.key(Date())]?.plan.first {
            update { $0.days[Day.key(Date())]?.done = [first.id] }
        }
    }
}

// MARK: - Dates

enum Day {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date) -> String { formatter.string(from: date) }

    static func start(byAdding days: Int, to date: Date) -> Date {
        let start = Calendar.current.startOfDay(for: date)
        return Calendar.current.date(byAdding: .day, value: days, to: start) ?? start
    }

    /// Stable day counter used to rotate the daily plan.
    static func index(_ date: Date) -> Int {
        let ref = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2024, month: 1, day: 1).date ?? Date(timeIntervalSince1970: 0)
        return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: ref), to: Calendar.current.startOfDay(for: date)).day ?? 0
    }
}
