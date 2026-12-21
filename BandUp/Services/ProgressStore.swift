import Foundation
import Observation
import SwiftUI

/// Owns the user's progress in memory and saves changes through ProgressStorage (SwiftData).
@Observable
final class ProgressStore {
    private(set) var data = ProgressData()
    /// Shown once if the database had to be rebuilt.
    var storageNotice: String?

    @ObservationIgnored private let storage: ProgressStorage?
    @ObservationIgnored private var pendingSave: DispatchWorkItem?
    @ObservationIgnored private let documents: URL
    @ObservationIgnored let backupsURL: URL
    /// Demo mode is used for simulator screenshots: nothing is written or scheduled.
    @ObservationIgnored let demo: Bool

    init(demo: Bool = false, storage given: ProgressStorage? = nil, documents: URL? = nil) {
        self.demo = demo
        let docs = documents ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.documents = docs
        backupsURL = docs.appendingPathComponent("Backups", isDirectory: true)
        if demo { storage = nil; return }

        var damaged = false
        if let given {
            storage = given
        } else {
            let opened = SwiftDataStorage.open()
            damaged = opened.wasDamaged
            storage = opened.storage ?? JSONFileStorage(url: docs.appendingPathComponent("progress-fallback.json"))
        }
        if let saved = storage?.load() {
            data = saved
            weeklySnapshot()
        } else if let old = importVersion1() {
            data = old
            saveNow()
        } else if damaged, let backup = newestBackup() {
            data = backup
            saveNow()
            storageNotice = "The progress database was damaged, so BandUp restored your latest weekly backup."
        }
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

    /// Version 1 kept everything in Documents/progress.json. The file is renamed after the import, not deleted.
    private func importVersion1() -> ProgressData? {
        let file = documents.appendingPathComponent("progress.json")
        guard let raw = try? Data(contentsOf: file), let old = try? Self.decoder.decode(ProgressData.self, from: raw) else { return nil }
        let kept = documents.appendingPathComponent("progress-version1.json")
        if !FileManager.default.fileExists(atPath: kept.path) { try? FileManager.default.copyItem(at: file, to: kept) }
        return old
    }

    private func newestBackup() -> ProgressData? {
        backupFiles().lazy.compactMap { try? Data(contentsOf: $0) }.compactMap { try? Self.decoder.decode(ProgressData.self, from: $0) }.first
    }

    func update(_ change: (inout ProgressData) -> Void) {
        change(&data)
        scheduleSave()
    }

    private func scheduleSave() {
        guard storage != nil else { return }
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    func saveNow() {
        guard let storage else { return }
        pendingSave?.cancel()
        pendingSave = nil
        do {
            try storage.save(data)
        } catch {
            storageNotice = "Your last change couldn't be saved: \(error.localizedDescription)"
        }
    }

    private func backupFiles() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: backupsURL, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Keeps a weekly copy in Documents/Backups (visible in the Files app). Keeps the newest 6.
    private func weeklySnapshot() {
        let fm = FileManager.default
        try? fm.createDirectory(at: backupsURL, withIntermediateDirectories: true)
        let files = backupFiles()
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        if files.first.map({ $0.lastPathComponent <= "BandUp-\(Day.key(weekAgo)).json" }) ?? true, let raw = try? Self.encoder.encode(data) {
            try? raw.write(to: backupsURL.appendingPathComponent("BandUp-\(Day.key(Date())).json"), options: .atomic)
        }
        for old in files.dropFirst(6) { try? fm.removeItem(at: old) }
    }

    func exportData() -> Data { (try? Self.encoder.encode(data)) ?? Data() }

    func importData(_ raw: Data) throws {
        data = try Self.decoder.decode(ProgressData.self, from: raw)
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
        Reminders.reschedule(settings: data.settings, week: data.week, todayCompleted: today.completed, streakSafe: today.keepsStreak, streak: streak)
    }

    // MARK: Plan

    var today: DayRecord { data.days[Day.key(Date())] ?? DayRecord() }
    var todayBatches: [Batch] { Batch.split(today.plan) }

    var daysToExam: Int? {
        guard data.settings.hasExamDate else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: data.settings.examDate)).day
    }

    var phase: StudyPhase { StudyPhase.forDaysToExam(daysToExam) }

    private func newWeek(_ catalog: PlanCatalog) -> WeekPlan {
        Planner.week(.init(start: Date(), dailyMinutes: data.settings.sessionMinutes, autoIncrease: data.settings.autoIncrease,
                           daysToExam: daysToExam, bands: bands, target: max(data.settings.minimumSkillBand, data.settings.targetBand),
                           lastUsed: data.lastUsedItems, openMistakes: openMistakes.count, catalog: catalog))
    }

    /// Makes sure this week and today have a plan. Called when the app opens and when the day changes.
    func ensurePlan(_ catalog: PlanCatalog) {
        let key = Day.key(Date())
        if data.week?.day(key) == nil { let w = newWeek(catalog); update { $0.week = w } }
        if today.plan.isEmpty, let steps = data.week?.day(key)?.steps {
            update { $0.days[key, default: DayRecord()].plan = steps }
        }
    }

    /// New plan from today on (after changing goals or daily time). Work already done today still counts.
    func rebuildPlan(_ catalog: PlanCatalog) {
        let key = Day.key(Date())
        let week = newWeek(catalog)
        update { d in
            d.week = week
            var day = d.days[key] ?? DayRecord()
            var doneKinds = day.plan.filter { day.done.contains($0.id) }.map(\.kind)
            let steps = week.day(key)?.steps ?? []
            day.plan = steps
            day.done = steps.compactMap { step in
                guard let i = doneKinds.firstIndex(of: step.kind) else { return nil }
                doneKinds.remove(at: i)
                return step.id
            }
            day.completed = !steps.isEmpty && day.done.count == steps.count
            d.days[key] = day
        }
        refreshReminders()
    }

    func addTime(_ seconds: Int) {
        guard seconds > 0 else { return }
        update { $0.days[Day.key(Date()), default: DayRecord()].seconds += min(seconds, 3 * 3600) }
    }

    /// Marks a step of today's plan as done: the exact item if it is planned, otherwise the next open step of that kind.
    func complete(_ kind: StepKind, itemId: String? = nil) {
        let key = Day.key(Date())
        let before = today.batchesDone
        update { d in
            var day = d.days[key] ?? DayRecord()
            let open = day.plan.filter { $0.kind == kind && !day.done.contains($0.id) }
            if let step = open.first(where: { itemId != nil && $0.itemId == itemId }) ?? open.first { day.done.append(step.id) }
            if !day.plan.isEmpty, day.plan.allSatisfy({ day.done.contains($0.id) }) { day.completed = true }
            d.days[key] = day
        }
        if today.batchesDone != before { refreshReminders() }
    }

    func isDone(_ step: PlanStep) -> Bool { today.done.contains(step.id) }

    /// Days in a row with at least one finished batch. Today counts once it's done, and doesn't break the streak before that.
    var streak: Int {
        var count = 0
        var date = Date()
        if !(data.days[Day.key(date)]?.keepsStreak ?? false) { date = Day.start(byAdding: -1, to: date) }
        while data.days[Day.key(date)]?.keepsStreak == true {
            count += 1
            date = Day.start(byAdding: -1, to: date)
        }
        return count
    }

    var totalMinutes: Int { data.days.values.reduce(0) { $0 + $1.seconds } / 60 }
    var totalBatches: Int { data.days.values.reduce(0) { $0 + $1.batchesDone } }

    /// Finished and planned batches in the current seven-day plan.
    var weekProgress: (done: Int, planned: Int) {
        guard let week = data.week else { return (0, 0) }
        var done = 0, planned = 0
        for day in week.days {
            let record = data.days[day.key]
            done += record?.batchesDone ?? 0
            planned += max(record.map { Batch.split($0.plan).count } ?? 0, day.batches.count)
        }
        return (done, planned)
    }

    func markUsed(_ itemId: String) { update { $0.lastUsedItems[itemId] = Date() } }

    // MARK: Attempts (Reading / Listening)

    @discardableResult
    func recordAttempt(set: QuestionSet, skill: Skill, mode: PracticeMode, answers: [String: String], seconds: Int) -> Attempt {
        let result = Scorer.score(set: set, answers: answers)
        let attempt = Attempt(id: UUID(), date: Date(), skill: skill, itemId: set.id, itemTitle: set.title, mode: mode,
                              correct: result.correct, total: result.total, seconds: seconds, byKind: result.byKind,
                              answers: answers, topic: set.topicName)
        let missed = result.missed.map {
            Mistake(id: UUID(), date: Date(), skill: skill, itemId: set.id, questionId: $0.question.id,
                    kind: $0.kind, yourAnswer: answers[$0.question.id] ?? "", reviewed: false)
        }
        update { d in
            d.attempts.append(attempt)
            // Replace older open mistakes for this set, so a corrected answer leaves the list.
            d.mistakes.removeAll { $0.itemId == set.id && !$0.reviewed }
            d.mistakes.append(contentsOf: missed)
            d.lastUsedItems[set.id] = Date()
        }
        addTime(seconds)
        complete(skill == .listening ? .listening : .reading, itemId: set.id)
        return attempt
    }

    func attempts(for itemId: String) -> [Attempt] { data.attempts.filter { $0.itemId == itemId }.sorted { $0.date > $1.date } }
    func best(for itemId: String) -> Attempt? { data.attempts.filter { $0.itemId == itemId }.max { $0.percent < $1.percent } }

    var openMistakes: [Mistake] { data.mistakes.filter { !$0.reviewed }.sorted { $0.date > $1.date } }

    func setReviewed(_ mistake: Mistake) {
        update { d in
            if let i = d.mistakes.firstIndex(where: { $0.id == mistake.id }) { d.mistakes[i].reviewed = true }
        }
        complete(.mistakes)
    }

    // MARK: Writing / Speaking

    /// One score per answer: marking it again replaces the earlier band.
    func setBand(id: UUID, skill: Skill, itemId: String, title: String, band: Double, source: BandSource) {
        update { d in
            let date = d.manualScores.first { $0.id == id }?.date ?? Date()
            d.manualScores.removeAll { $0.id == id }
            d.manualScores.append(ManualScore(id: id, date: date, skill: skill, itemId: itemId, itemTitle: title, band: band, source: source))
        }
    }

    func draft(_ taskId: String) -> WritingDraft? { data.drafts[taskId] }
    func saveDraft(_ taskId: String, text: String, seconds: Int) {
        update { $0.drafts[taskId] = WritingDraft(text: text, updated: Date(), secondsUsed: seconds) }
    }
    func clearDraft(_ taskId: String) { update { $0.drafts[taskId] = nil } }

    func revisions(_ taskId: String) -> [WritingRevision] { data.revisions.filter { $0.taskId == taskId }.sorted { $0.date > $1.date } }

    func save(_ revision: WritingRevision) {
        update { d in
            if let i = d.revisions.firstIndex(where: { $0.id == revision.id }) { d.revisions[i] = revision } else { d.revisions.append(revision) }
        }
    }

    func save(_ log: SpeakingLog) {
        update { d in
            if let i = d.speakingLogs.firstIndex(where: { $0.id == log.id }) { d.speakingLogs[i] = log } else { d.speakingLogs.append(log) }
        }
    }

    // MARK: Band estimates

    /// Listening and Reading use the last 40 questions. Writing and Speaking use the last four bands, where outside marking
    /// counts double. Before there is enough practice, the placement check is used.
    func estimate(_ skill: Skill) -> Double? {
        switch skill {
        case .listening, .reading:
            var correct = 0, total = 0
            for a in data.attempts.filter({ $0.skill == skill }).sorted(by: { $0.date > $1.date }) {
                correct += a.correct
                total += a.total
                if total >= 40 { break }
            }
            guard total >= 10 else { return data.baseline[skill.rawValue] }
            return Bands.scaledBand(skill: skill, correct: correct, total: total)
        case .writing, .speaking:
            let recent = data.manualScores.filter { $0.skill == skill }.sorted { $0.date > $1.date }.prefix(4)
            guard !recent.isEmpty else { return data.baseline[skill.rawValue] }
            var weight = 0.0, sum = 0.0
            for s in recent {
                let w = (s.source ?? .marked).weight
                weight += w
                sum += s.band * w
            }
            return Bands.roundHalf(sum / weight)
        }
    }

    var bands: [Skill: Double] {
        Dictionary(uniqueKeysWithValues: Skill.allCases.compactMap { s in estimate(s).map { (s, $0) } })
    }

    var weakestSkill: Skill? {
        bands.min { $0.value == $1.value ? $0.key.rawValue < $1.key.rawValue : $0.value < $1.value }?.key
    }

    var overallEstimate: Double? {
        let b = bands
        guard b.count == 4 else { return nil }
        return Bands.overall(Array(b.values))
    }

    struct BandPoint: Identifiable, Equatable {
        let id: UUID
        let date: Date
        let skill: Skill
        let band: Double
    }

    func bandHistory(_ skill: Skill) -> [BandPoint] {
        let a = data.attempts.filter { $0.skill == skill }.map { BandPoint(id: $0.id, date: $0.date, skill: skill, band: $0.band) }
        let m = data.manualScores.filter { $0.skill == skill }.map { BandPoint(id: $0.id, date: $0.date, skill: skill, band: $0.band) }
        return (a + m).sorted { $0.date < $1.date }
    }

    struct Accuracy: Identifiable, Equatable {
        var id: String { "\(skill.rawValue)-\(name)" }
        let skill: Skill
        let name: String
        let correct: Int
        let total: Int
        var value: Double { total == 0 ? 0 : Double(correct) / Double(total) }
    }

    private var recentAttempts: [Attempt] {
        let since = Calendar.current.date(byAdding: .day, value: -180, to: Date()) ?? .distantPast
        return data.attempts.filter { $0.date >= since }
    }

    private func grouped(_ rows: [(Skill, String, KindScore)]) -> [Accuracy] {
        var merged: [String: Accuracy] = [:]
        for (skill, name, s) in rows {
            let id = "\(skill.rawValue)-\(name)"
            let old = merged[id]
            merged[id] = Accuracy(skill: skill, name: name, correct: (old?.correct ?? 0) + s.correct, total: (old?.total ?? 0) + s.total)
        }
        return merged.values.sorted { $0.value == $1.value ? $0.id < $1.id : $0.value < $1.value }
    }

    /// Weakest first, last 180 days.
    var accuracyByKind: [Accuracy] { grouped(recentAttempts.flatMap { a in a.byKind.map { (a.skill, $0.key, $0.value) } }) }
    var accuracyByTopic: [Accuracy] {
        grouped(recentAttempts.compactMap { a in a.topic.map { (a.skill, $0, KindScore(correct: a.correct, total: a.total)) } })
    }

    var weeklyReport: WeeklyReport { WeeklyReport.make(data: data, bands: bands) }

    // MARK: Words

    func dueCardIds(now: Date = Date()) -> [String] {
        data.cards.filter { $0.value.due <= now }.sorted { $0.value.due == $1.value.due ? $0.key < $1.key : $0.value.due < $1.value.due }.map(\.key)
    }

    func newCardIds(content: ContentStore) -> [String] {
        let remaining = max(0, data.settings.newWordsPerDay - today.newWords)
        guard remaining > 0 else { return [] }
        let custom = data.customWords.map(\.id).filter { data.cards[$0] == nil }
        let bank = content.vocab.map(\.id).filter { data.cards[$0] == nil }
        return Array((custom + bank).prefix(remaining))
    }

    func review(_ id: String, grade: SM2.Grade) {
        let now = Date()
        update { d in
            let isNew = d.cards[id] == nil
            d.cards[id] = SM2.review(d.cards[id], grade: grade, now: now)
            if isNew { d.days[Day.key(now), default: DayRecord()].newWords += 1 }
        }
    }

    /// A wrong quiz answer brings a learned word back today.
    func bringBack(_ id: String) {
        update { d in
            if var c = d.cards[id] { c.due = min(c.due, Date()); d.cards[id] = c }
        }
    }

    var learnedCount: Int { data.cards.values.filter(\.isLearned).count }

    enum SaveWordResult: Equatable { case added, alreadySaved, fromBank, invalid }

    /// Words from the bank go straight to your review pile. Other words are saved with the sentence they came from.
    @discardableResult
    func saveWord(_ raw: String, context: String, content: ContentStore) -> SaveWordResult {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !clean.isEmpty, clean.count < 40 else { return .invalid }
        if let bank = content.bankWord(matching: clean) {
            guard data.cards[bank.id] == nil else { return .alreadySaved }
            update { $0.cards[bank.id] = CardState(due: Date()) }
            return .fromBank
        }
        guard !data.customWords.contains(where: { $0.word.lowercased() == clean.lowercased() }) else { return .alreadySaved }
        update { $0.customWords.append(CustomWord(word: clean, context: context, added: Date())) }
        return .added
    }

    func setMeaning(_ meaning: String, for word: CustomWord) {
        update { d in
            if let i = d.customWords.firstIndex(where: { $0.id == word.id }) { d.customWords[i].meaning = meaning.isEmpty ? nil : meaning }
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

    /// Simulator screenshots only.
    func replaceForDemo(_ d: ProgressData) {
        guard demo else { return }
        data = d
    }
}

/// Used only if the SwiftData database can't be opened at all, so practice is never lost.
final class JSONFileStorage: ProgressStorage {
    private let url: URL
    init(url: URL) { self.url = url }
    func load() -> ProgressData? {
        (try? Data(contentsOf: url)).flatMap { try? ProgressStore.decoder.decode(ProgressData.self, from: $0) }
    }
    func save(_ data: ProgressData) throws {
        try ProgressStore.encoder.encode(data).write(to: url, options: .atomic)
    }
}
