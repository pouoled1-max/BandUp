import Foundation
import SwiftData

/// A SwiftData row that mirrors one plain value from ProgressData.
protocol StoredEntity: PersistentModel {
    associatedtype Value: Equatable
    /// Stable identity used to match rows with values.
    var entityKey: String { get }
    var value: Value? { get }
    init(key: String, value: Value)
    func apply(_ value: Value)
}

enum Blob {
    static func encode<T: Encodable>(_ v: T) -> Data { (try? JSONEncoder().encode(v)) ?? Data() }
    static func decode<T: Decodable>(_ type: T.Type, _ d: Data) -> T? { try? JSONDecoder().decode(T.self, from: d) }
}

@Model
final class AttemptEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String
    var date: Date
    var skill: String
    var itemId: String
    var itemTitle: String
    var topic: String?
    var mode: String
    var correct: Int
    var total: Int
    var seconds: Int
    var byKind: Data
    var answers: Data

    init(key: String, value v: Attempt) {
        entityKey = key
        date = v.date; skill = v.skill.rawValue; itemId = v.itemId; itemTitle = v.itemTitle; topic = v.topic
        mode = v.mode.rawValue; correct = v.correct; total = v.total; seconds = v.seconds
        byKind = Blob.encode(v.byKind); answers = Blob.encode(v.answers)
    }

    func apply(_ v: Attempt) {
        date = v.date; skill = v.skill.rawValue; itemId = v.itemId; itemTitle = v.itemTitle; topic = v.topic
        mode = v.mode.rawValue; correct = v.correct; total = v.total; seconds = v.seconds
        byKind = Blob.encode(v.byKind); answers = Blob.encode(v.answers)
    }

    var value: Attempt? {
        guard let id = UUID(uuidString: entityKey), let s = Skill(rawValue: skill) else { return nil }
        return Attempt(id: id, date: date, skill: s, itemId: itemId, itemTitle: itemTitle, mode: PracticeMode(rawValue: mode) ?? .practice,
                       correct: correct, total: total, seconds: seconds, byKind: Blob.decode([String: KindScore].self, byKind) ?? [:],
                       answers: Blob.decode([String: String].self, answers) ?? [:], topic: topic)
    }
}

@Model
final class MistakeEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String
    var date: Date
    var skill: String
    var itemId: String
    var questionId: String
    var kind: String
    var yourAnswer: String
    var reviewed: Bool

    init(key: String, value v: Mistake) {
        entityKey = key
        date = v.date; skill = v.skill.rawValue; itemId = v.itemId; questionId = v.questionId
        kind = v.kind; yourAnswer = v.yourAnswer; reviewed = v.reviewed
    }

    func apply(_ v: Mistake) {
        date = v.date; skill = v.skill.rawValue; itemId = v.itemId; questionId = v.questionId
        kind = v.kind; yourAnswer = v.yourAnswer; reviewed = v.reviewed
    }

    var value: Mistake? {
        guard let id = UUID(uuidString: entityKey), let s = Skill(rawValue: skill) else { return nil }
        return Mistake(id: id, date: date, skill: s, itemId: itemId, questionId: questionId, kind: kind, yourAnswer: yourAnswer, reviewed: reviewed)
    }
}

@Model
final class BandScoreEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String
    var date: Date
    var skill: String
    var itemId: String
    var itemTitle: String
    var band: Double
    var source: String?

    init(key: String, value v: ManualScore) {
        entityKey = key
        date = v.date; skill = v.skill.rawValue; itemId = v.itemId; itemTitle = v.itemTitle; band = v.band; source = v.source?.rawValue
    }

    func apply(_ v: ManualScore) {
        date = v.date; skill = v.skill.rawValue; itemId = v.itemId; itemTitle = v.itemTitle; band = v.band; source = v.source?.rawValue
    }

    var value: ManualScore? {
        guard let id = UUID(uuidString: entityKey), let s = Skill(rawValue: skill) else { return nil }
        return ManualScore(id: id, date: date, skill: s, itemId: itemId, itemTitle: itemTitle, band: band, source: source.flatMap(BandSource.init))
    }
}

@Model
final class DraftEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String   // writing task id
    var text: String
    var updated: Date
    var secondsUsed: Int

    init(key: String, value v: WritingDraft) {
        entityKey = key
        text = v.text; updated = v.updated; secondsUsed = v.secondsUsed
    }

    func apply(_ v: WritingDraft) { text = v.text; updated = v.updated; secondsUsed = v.secondsUsed }
    var value: WritingDraft? { WritingDraft(text: text, updated: updated, secondsUsed: secondsUsed) }
}

@Model
final class RevisionEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String
    var date: Date
    var taskId: String
    var taskTitle: String
    var text: String
    var seconds: Int
    var selfBands: Data
    var feedback: Data?

    init(key: String, value v: WritingRevision) {
        entityKey = key
        date = v.date; taskId = v.taskId; taskTitle = v.taskTitle; text = v.text; seconds = v.seconds
        selfBands = Blob.encode(v.selfBands); feedback = v.feedback.map { Blob.encode($0) }
    }

    func apply(_ v: WritingRevision) {
        date = v.date; taskId = v.taskId; taskTitle = v.taskTitle; text = v.text; seconds = v.seconds
        selfBands = Blob.encode(v.selfBands); feedback = v.feedback.map { Blob.encode($0) }
    }

    var value: WritingRevision? {
        guard let id = UUID(uuidString: entityKey) else { return nil }
        return WritingRevision(id: id, date: date, taskId: taskId, taskTitle: taskTitle, text: text, seconds: seconds,
                               selfBands: Blob.decode([String: Double].self, selfBands) ?? [:],
                               feedback: feedback.flatMap { Blob.decode(AIFeedback.self, $0) })
    }
}

@Model
final class SpeakingLogEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String
    var date: Date
    var itemId: String
    var title: String
    var answers: Data
    var selfBands: Data
    var feedback: Data?

    init(key: String, value v: SpeakingLog) {
        entityKey = key
        date = v.date; itemId = v.itemId; title = v.title
        answers = Blob.encode(v.answers); selfBands = Blob.encode(v.selfBands); feedback = v.feedback.map { Blob.encode($0) }
    }

    func apply(_ v: SpeakingLog) {
        date = v.date; itemId = v.itemId; title = v.title
        answers = Blob.encode(v.answers); selfBands = Blob.encode(v.selfBands); feedback = v.feedback.map { Blob.encode($0) }
    }

    var value: SpeakingLog? {
        guard let id = UUID(uuidString: entityKey) else { return nil }
        return SpeakingLog(id: id, date: date, itemId: itemId, title: title, answers: Blob.decode([SpokenAnswer].self, answers) ?? [],
                           selfBands: Blob.decode([String: Double].self, selfBands) ?? [:],
                           feedback: feedback.flatMap { Blob.decode(AIFeedback.self, $0) })
    }
}

@Model
final class CardEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String   // word id
    var ease: Double
    var interval: Int
    var reps: Int
    var due: Date
    var reviews: Int
    var lapses: Int

    init(key: String, value v: CardState) {
        entityKey = key
        ease = v.ease; interval = v.interval; reps = v.reps; due = v.due; reviews = v.reviews; lapses = v.lapses
    }

    func apply(_ v: CardState) {
        ease = v.ease; interval = v.interval; reps = v.reps; due = v.due; reviews = v.reviews; lapses = v.lapses
    }

    var value: CardState? { CardState(ease: ease, interval: interval, reps: reps, due: due, reviews: reviews, lapses: lapses) }
}

@Model
final class SavedWordEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String
    var word: String
    var context: String
    var added: Date
    var meaning: String?

    init(key: String, value v: CustomWord) {
        entityKey = key
        word = v.word; context = v.context; added = v.added; meaning = v.meaning
    }

    func apply(_ v: CustomWord) { word = v.word; context = v.context; added = v.added; meaning = v.meaning }
    var value: CustomWord? { CustomWord(word: word, context: context, added: added, meaning: meaning) }
}

@Model
final class DayEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String   // yyyy-MM-dd
    var plan: Data
    var done: Data
    var seconds: Int
    var newWords: Int
    var completed: Bool

    init(key: String, value v: DayRecord) {
        entityKey = key
        plan = Blob.encode(v.plan); done = Blob.encode(v.done); seconds = v.seconds; newWords = v.newWords; completed = v.completed
    }

    func apply(_ v: DayRecord) {
        plan = Blob.encode(v.plan); done = Blob.encode(v.done); seconds = v.seconds; newWords = v.newWords; completed = v.completed
    }

    var value: DayRecord? {
        DayRecord(plan: Blob.decode([PlanStep].self, plan) ?? [], done: Blob.decode([String].self, done) ?? [],
                  seconds: seconds, newWords: newWords, completed: completed)
    }
}

/// Small one-off values: settings, the weekly plan, starting bands, highlights.
@Model
final class StateEntity: StoredEntity {
    @Attribute(.unique) var entityKey: String
    var payload: Data

    init(key: String, value v: Data) { entityKey = key; payload = v }
    func apply(_ v: Data) { payload = v }
    var value: Data? { payload }
}
