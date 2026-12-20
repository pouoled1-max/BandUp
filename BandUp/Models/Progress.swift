import Foundation

// Everything the app remembers lives in one JSON file (see ProgressStore).
// Every type decodes missing keys with defaults, so older backups keep loading after updates.

struct KindScore: Codable, Hashable {
    var correct: Int
    var total: Int
}

struct Attempt: Codable, Identifiable {
    var id: UUID
    var date: Date
    var skill: Skill
    var itemId: String
    var itemTitle: String
    var mode: PracticeMode
    var correct: Int
    var total: Int
    var seconds: Int
    var byKind: [String: KindScore]
    /// questionId -> what the user answered
    var answers: [String: String]

    var percent: Double { total == 0 ? 0 : Double(correct) / Double(total) }
    var band: Double { Bands.scaledBand(skill: skill, correct: correct, total: total) }
}

struct Mistake: Codable, Identifiable {
    var id: UUID
    var date: Date
    var skill: Skill
    var itemId: String
    var questionId: String
    var kind: String
    var yourAnswer: String
    var reviewed: Bool
}

/// Band the user logs for Writing / Speaking after getting feedback.
struct ManualScore: Codable, Identifiable {
    var id: UUID
    var date: Date
    var skill: Skill
    var itemId: String
    var itemTitle: String
    var band: Double
}

struct WritingDraft: Codable {
    var text: String
    var updated: Date
    var secondsUsed: Int
}

struct CardState: Codable {
    var box: Int
    var due: Date
    var reviews: Int
    var lapses: Int
}

struct CustomWord: Codable, Identifiable, Hashable {
    var word: String
    var context: String
    var added: Date
    var id: String { "custom:" + word.lowercased() }
}

enum StepKind: String, Codable, CaseIterable {
    case words, listening, reading, writing, speaking

    var icon: String {
        switch self {
        case .words: return "rectangle.stack"
        case .listening: return Skill.listening.icon
        case .reading: return Skill.reading.icon
        case .writing: return Skill.writing.icon
        case .speaking: return Skill.speaking.icon
        }
    }
}

struct PlanStep: Codable, Identifiable, Hashable {
    var id: String
    var kind: StepKind
    var title: String
    var detail: String
    var minutes: Int
    /// Content id to open (passage, part, task, topic, card). nil for Words.
    var itemId: String?
}

struct DayRecord: Codable {
    var plan: [PlanStep] = []
    var done: [String] = []          // PlanStep ids
    var seconds: Int = 0             // time spent practising
    var newWords: Int = 0            // new cards introduced today
    var completed: Bool = false
}

struct AppSettings: Codable, Equatable {
    var onboarded = false
    var reminderEnabled = true
    var reminderHour = 20
    var reminderMinute = 0
    var streakNudge = true
    var sessionMinutes = 30
    var newWordsPerDay = 10
    var hasExamDate = false
    var examDate = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()
    var targetBand = 8.0
    var speechRate = 1.0
}

struct ProgressData: Codable {
    var version = 1
    var attempts: [Attempt] = []
    var mistakes: [Mistake] = []
    var manualScores: [ManualScore] = []
    var drafts: [String: WritingDraft] = [:]
    var cards: [String: CardState] = [:]
    var customWords: [CustomWord] = []
    var days: [String: DayRecord] = [:]
    var highlights: [String: [[Int]]] = [:]
    var settings = AppSettings()
    var lastExport: Date?
    /// itemId -> last time it was practised (used to rotate content)
    var lastUsedItems: [String: Date] = [:]
}

// MARK: - Tolerant decoding

extension DayRecord {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plan = try c.decodeIfPresent([PlanStep].self, forKey: .plan) ?? []
        done = try c.decodeIfPresent([String].self, forKey: .done) ?? []
        seconds = try c.decodeIfPresent(Int.self, forKey: .seconds) ?? 0
        newWords = try c.decodeIfPresent(Int.self, forKey: .newWords) ?? 0
        completed = try c.decodeIfPresent(Bool.self, forKey: .completed) ?? false
    }
}

extension AppSettings {
    init(from decoder: Decoder) throws {
        let d = AppSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? d.onboarded
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? d.reminderEnabled
        reminderHour = try c.decodeIfPresent(Int.self, forKey: .reminderHour) ?? d.reminderHour
        reminderMinute = try c.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? d.reminderMinute
        streakNudge = try c.decodeIfPresent(Bool.self, forKey: .streakNudge) ?? d.streakNudge
        sessionMinutes = try c.decodeIfPresent(Int.self, forKey: .sessionMinutes) ?? d.sessionMinutes
        newWordsPerDay = try c.decodeIfPresent(Int.self, forKey: .newWordsPerDay) ?? d.newWordsPerDay
        hasExamDate = try c.decodeIfPresent(Bool.self, forKey: .hasExamDate) ?? d.hasExamDate
        examDate = try c.decodeIfPresent(Date.self, forKey: .examDate) ?? d.examDate
        targetBand = try c.decodeIfPresent(Double.self, forKey: .targetBand) ?? d.targetBand
        speechRate = try c.decodeIfPresent(Double.self, forKey: .speechRate) ?? d.speechRate
    }
}

extension ProgressData {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        attempts = try c.decodeIfPresent([Attempt].self, forKey: .attempts) ?? []
        mistakes = try c.decodeIfPresent([Mistake].self, forKey: .mistakes) ?? []
        manualScores = try c.decodeIfPresent([ManualScore].self, forKey: .manualScores) ?? []
        drafts = try c.decodeIfPresent([String: WritingDraft].self, forKey: .drafts) ?? [:]
        cards = try c.decodeIfPresent([String: CardState].self, forKey: .cards) ?? [:]
        customWords = try c.decodeIfPresent([CustomWord].self, forKey: .customWords) ?? []
        days = try c.decodeIfPresent([String: DayRecord].self, forKey: .days) ?? [:]
        highlights = try c.decodeIfPresent([String: [[Int]]].self, forKey: .highlights) ?? [:]
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        lastExport = try c.decodeIfPresent(Date.self, forKey: .lastExport)
        lastUsedItems = try c.decodeIfPresent([String: Date].self, forKey: .lastUsedItems) ?? [:]
    }
}
