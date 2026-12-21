import Foundation

// The user's progress as plain values. Views and services work with these types.
// They are stored with SwiftData (see Storage/) and exported as JSON for backups.
// Every type decodes missing keys with defaults, so older backups keep loading after updates.

struct KindScore: Codable, Hashable {
    var correct: Int
    var total: Int
}

struct Attempt: Codable, Identifiable, Equatable {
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
    /// Subject of the passage or recording, for "weakest topics".
    var topic: String?

    var percent: Double { total == 0 ? 0 : Double(correct) / Double(total) }
    var band: Double { Bands.scaledBand(skill: skill, correct: correct, total: total) }
}

struct Mistake: Codable, Identifiable, Equatable {
    var id: UUID
    var date: Date
    var skill: Skill
    var itemId: String
    var questionId: String
    var kind: String
    var yourAnswer: String
    var reviewed: Bool
}

/// Where a Writing or Speaking band came from. Your own rating counts for less than outside marking.
enum BandSource: String, Codable {
    case marked, ai, selfRated
    var weight: Double { self == .selfRated ? 1 : 2 }
    var title: String {
        switch self {
        case .marked: return "Logged band"
        case .ai: return "AI estimate"
        case .selfRated: return "Self-rated"
        }
    }
}

struct ManualScore: Codable, Identifiable, Equatable {
    var id: UUID
    var date: Date
    var skill: Skill
    var itemId: String
    var itemTitle: String
    var band: Double
    var source: BandSource? = nil
}

struct WritingDraft: Codable, Equatable {
    var text: String
    var updated: Date
    var secondsUsed: Int
}

/// One finished version of an essay. Kept so you can compare versions.
struct WritingRevision: Codable, Identifiable, Equatable {
    var id: UUID
    var date: Date
    var taskId: String
    var taskTitle: String
    var text: String
    var seconds: Int
    var selfBands: [String: Double] = [:]
    var feedback: AIFeedback?

    var words: Int { WordCount.count(text) }
    var band: Double? {
        if let f = feedback { return f.overall }
        guard !selfBands.isEmpty else { return nil }
        return Bands.roundHalf(selfBands.values.reduce(0, +) / Double(selfBands.count))
    }
}

struct SpokenAnswer: Codable, Equatable {
    var question: String
    /// File name inside Documents/Recordings.
    var file: String?
    var seconds: Int
    var transcript: String?
}

struct SpeakingLog: Codable, Identifiable, Equatable {
    var id: UUID
    var date: Date
    var itemId: String
    var title: String
    var answers: [SpokenAnswer]
    var selfBands: [String: Double] = [:]
    var feedback: AIFeedback?

    var band: Double? {
        if let f = feedback { return f.overall }
        guard !selfBands.isEmpty else { return nil }
        return Bands.roundHalf(selfBands.values.reduce(0, +) / Double(selfBands.count))
    }
}

struct AIFeedback: Codable, Equatable {
    struct Criterion: Codable, Equatable, Identifiable {
        var name: String
        var band: Double
        var comment: String
        var id: String { name }
    }
    struct Correction: Codable, Equatable {
        var original: String
        var better: String
        var why: String
    }
    var overall: Double
    var criteria: [Criterion]
    var strengths: [String]
    var corrections: [Correction]
    var priorities: [String]
    var improved: String?
}

struct CustomWord: Codable, Identifiable, Hashable {
    var word: String
    var context: String
    var added: Date
    var meaning: String? = nil
    var id: String { "custom:" + word.lowercased() }
}

struct DayRecord: Codable, Equatable {
    var plan: [PlanStep] = []
    var done: [String] = []          // PlanStep ids
    var seconds: Int = 0             // time spent practising
    var newWords: Int = 0            // new cards introduced today
    var completed: Bool = false      // every batch finished

    func isBatchDone(_ batch: Batch) -> Bool { !batch.steps.isEmpty && batch.steps.allSatisfy { done.contains($0.id) } }
    var batchesDone: Int {
        let n = Batch.split(plan).filter(isBatchDone).count
        return n == 0 && completed ? 1 : n   // version 1 days
    }
    /// One finished batch is enough to keep the streak.
    var keepsStreak: Bool { completed || batchesDone > 0 }
}

struct AppSettings: Codable, Equatable {
    var onboarded = false
    /// 2 = finished the version 2 setup (placement check and weekly plan).
    var setupVersion = 0
    var reminderEnabled = true
    /// Practice times in minutes after midnight, one per batch.
    var practiceTimes: [Int] = [20 * 60]
    var streakNudge = true
    var sessionMinutes = 30
    /// Longer days as the exam gets closer.
    var autoIncrease = true
    var newWordsPerDay = 10
    var hasExamDate = false
    var examDate = Calendar.current.date(byAdding: .month, value: 24, to: Date()) ?? Date()
    var requiredBand = 6.0
    var targetBand = 8.0
    var minimumSkillBand = 7.5
    var pteScore: Int?
    var speechRate = 1.0
    var aiProvider: AIProvider = .claude
    var aiModel = AIProvider.claude.defaultModel
    var aiBaseURL = AIProvider.openAICompatible.defaultBaseURL
}

struct ProgressData: Codable, Equatable {
    var version = 2
    var attempts: [Attempt] = []
    var mistakes: [Mistake] = []
    var manualScores: [ManualScore] = []
    var drafts: [String: WritingDraft] = [:]
    var revisions: [WritingRevision] = []
    var speakingLogs: [SpeakingLog] = []
    var cards: [String: CardState] = [:]
    var customWords: [CustomWord] = []
    var days: [String: DayRecord] = [:]
    var highlights: [String: [[Int]]] = [:]
    var settings = AppSettings()
    var week: WeekPlan?
    /// Skill -> starting band from the placement check or an earlier test.
    var baseline: [String: Double] = [:]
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
    private enum OldKeys: String, CodingKey { case reminderHour, reminderMinute }

    init(from decoder: Decoder) throws {
        let d = AppSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? d.onboarded
        setupVersion = try c.decodeIfPresent(Int.self, forKey: .setupVersion) ?? d.setupVersion
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? d.reminderEnabled
        if let times = try c.decodeIfPresent([Int].self, forKey: .practiceTimes), !times.isEmpty {
            practiceTimes = times
        } else {
            // Version 1 stored a single hour and minute.
            let old = try decoder.container(keyedBy: OldKeys.self)
            let hour = try old.decodeIfPresent(Int.self, forKey: .reminderHour) ?? 20
            let minute = try old.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? 0
            practiceTimes = [hour * 60 + minute]
        }
        streakNudge = try c.decodeIfPresent(Bool.self, forKey: .streakNudge) ?? d.streakNudge
        sessionMinutes = try c.decodeIfPresent(Int.self, forKey: .sessionMinutes) ?? d.sessionMinutes
        autoIncrease = try c.decodeIfPresent(Bool.self, forKey: .autoIncrease) ?? d.autoIncrease
        newWordsPerDay = try c.decodeIfPresent(Int.self, forKey: .newWordsPerDay) ?? d.newWordsPerDay
        hasExamDate = try c.decodeIfPresent(Bool.self, forKey: .hasExamDate) ?? d.hasExamDate
        examDate = try c.decodeIfPresent(Date.self, forKey: .examDate) ?? d.examDate
        requiredBand = try c.decodeIfPresent(Double.self, forKey: .requiredBand) ?? d.requiredBand
        targetBand = try c.decodeIfPresent(Double.self, forKey: .targetBand) ?? d.targetBand
        minimumSkillBand = try c.decodeIfPresent(Double.self, forKey: .minimumSkillBand) ?? d.minimumSkillBand
        pteScore = try c.decodeIfPresent(Int.self, forKey: .pteScore)
        speechRate = try c.decodeIfPresent(Double.self, forKey: .speechRate) ?? d.speechRate
        aiProvider = try c.decodeIfPresent(AIProvider.self, forKey: .aiProvider) ?? d.aiProvider
        aiModel = try c.decodeIfPresent(String.self, forKey: .aiModel) ?? d.aiModel
        aiBaseURL = try c.decodeIfPresent(String.self, forKey: .aiBaseURL) ?? d.aiBaseURL
    }
}

extension ProgressData {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = 2
        attempts = try c.decodeIfPresent([Attempt].self, forKey: .attempts) ?? []
        mistakes = try c.decodeIfPresent([Mistake].self, forKey: .mistakes) ?? []
        manualScores = try c.decodeIfPresent([ManualScore].self, forKey: .manualScores) ?? []
        drafts = try c.decodeIfPresent([String: WritingDraft].self, forKey: .drafts) ?? [:]
        revisions = try c.decodeIfPresent([WritingRevision].self, forKey: .revisions) ?? []
        speakingLogs = try c.decodeIfPresent([SpeakingLog].self, forKey: .speakingLogs) ?? []
        cards = try c.decodeIfPresent([String: CardState].self, forKey: .cards) ?? [:]
        customWords = try c.decodeIfPresent([CustomWord].self, forKey: .customWords) ?? []
        days = try c.decodeIfPresent([String: DayRecord].self, forKey: .days) ?? [:]
        highlights = try c.decodeIfPresent([String: [[Int]]].self, forKey: .highlights) ?? [:]
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        week = try c.decodeIfPresent(WeekPlan.self, forKey: .week)
        baseline = try c.decodeIfPresent([String: Double].self, forKey: .baseline) ?? [:]
        lastExport = try c.decodeIfPresent(Date.self, forKey: .lastExport)
        lastUsedItems = try c.decodeIfPresent([String: Date].self, forKey: .lastUsedItems) ?? [:]
    }
}

enum WordCount {
    static func count(_ text: String) -> Int { text.split(whereSeparator: { $0.isWhitespace }).count }
}
