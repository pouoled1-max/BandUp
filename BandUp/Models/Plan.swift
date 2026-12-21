import Foundation

enum StepKind: String, Codable, CaseIterable {
    case words, listening, reading, writing, speaking, dictation, mistakes

    var icon: String {
        switch self {
        case .words: return "rectangle.stack"
        case .listening: return Skill.listening.icon
        case .reading: return Skill.reading.icon
        case .writing: return Skill.writing.icon
        case .speaking: return Skill.speaking.icon
        case .dictation: return "keyboard"
        case .mistakes: return "arrow.counterclockwise"
        }
    }
}

struct PlanStep: Codable, Identifiable, Hashable {
    var id: String
    var kind: StepKind
    var title: String
    var detail: String
    var minutes: Int
    /// Content id to open (passage, part, task, topic, card). nil for Words, Dictation and Mistakes.
    var itemId: String?
    /// Which batch of the day this belongs to (0, 1, 2...). Missing in version 1 data.
    var batch: Int? = nil

    var batchIndex: Int { batch ?? 0 }
}

/// A 30–40 minute block of practice, followed by a break.
struct Batch: Identifiable, Hashable {
    var index: Int
    var steps: [PlanStep]
    var id: Int { index }
    var minutes: Int { steps.reduce(0) { $0 + $1.minutes } }

    static func split(_ plan: [PlanStep]) -> [Batch] {
        Dictionary(grouping: plan, by: \.batchIndex)
            .map { Batch(index: $0.key, steps: $0.value) }
            .sorted { $0.index < $1.index }
    }

    /// "Reading and Words"
    var summary: String {
        var names: [String] = []
        for s in steps where s.kind != .words && s.kind != .mistakes && s.kind != .dictation {
            let name = s.kind.rawValue.capitalized
            if !names.contains(name) { names.append(name) }
        }
        if names.isEmpty { return "Words" }
        return names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }
}

struct DayPlan: Codable, Hashable, Identifiable {
    var key: String      // yyyy-MM-dd
    var steps: [PlanStep]
    var id: String { key }
    var batches: [Batch] { Batch.split(steps) }
    var minutes: Int { steps.reduce(0) { $0 + $1.minutes } }
}

struct WeekPlan: Codable, Hashable {
    var start: String    // key of the first day
    var phase: StudyPhase
    var days: [DayPlan]

    func day(_ key: String) -> DayPlan? { days.first { $0.key == key } }
}

/// Light now, heavier as the exam gets closer.
enum StudyPhase: String, Codable, CaseIterable {
    case foundation, build, intensive

    static func forDaysToExam(_ days: Int?) -> StudyPhase {
        guard let days, days >= 0 else { return .foundation }
        if days <= 90 { return .intensive }
        if days <= 270 { return .build }
        return .foundation
    }

    var title: String { rawValue.capitalized }

    var detail: String {
        switch self {
        case .foundation: return "Light daily practice to build the habit and your vocabulary."
        case .build: return "More full tasks and timed work on your weaker skills."
        case .intensive: return "Exam conditions and daily practice in every skill."
        }
    }

    /// Applied to the daily minutes when "increase as the exam gets closer" is on.
    var multiplier: Double {
        switch self {
        case .foundation: return 1
        case .build: return 1.5
        case .intensive: return 2
        }
    }
}

/// What the planner can choose from. Keeps it independent of the app bundle, so it can be unit tested.
struct PlanCatalog {
    struct Item: Hashable {
        let id: String
        let title: String
        let detail: String
    }
    var listening: [Item]
    var reading: [Item]
    var writing1: [Item]
    var writing2: [Item]
    var speaking1: [Item]
    var speaking2: [Item]
}
