import Foundation

/// Builds the daily session. Deterministic for a given day and history:
/// - Words every day.
/// - Listening or Reading, the weaker skill gets 2 of every 3 days.
/// - Speaking alternates Part 1 and Part 2.
/// - Every third day is a Writing day.
enum Planner {
    static func plan(for date: Date, data: ProgressData, content: ContentStore) -> [PlanStep] {
        let key = Day.key(date)
        let index = Day.index(date)
        let minutes = data.settings.sessionMinutes
        var steps: [PlanStep] = []

        // 1. Words
        if !content.vocab.isEmpty || !data.customWords.isEmpty {
            steps.append(PlanStep(id: "\(key)-words", kind: .words, title: "Words",
                                  detail: "Review due cards and learn new ones", minutes: 5, itemId: nil))
        }

        // 2. Listening / Reading order, weakest first
        let order = receptiveOrder(index: index, data: data)
        let writingDay = index % 3 == 2

        func receptiveStep(_ skill: Skill) -> PlanStep? {
            switch skill {
            case .listening:
                guard let part = next(content.listening.map(\.id), data: data).flatMap(content.part) else { return nil }
                return PlanStep(id: "\(key)-listening", kind: .listening, title: "Listening · Part \(part.part)",
                                detail: part.title, minutes: 10, itemId: part.id)
            default:
                guard let p = next(content.reading.map(\.id), data: data).flatMap(content.passage) else { return nil }
                return PlanStep(id: "\(key)-reading", kind: .reading, title: "Reading passage",
                                detail: p.title, minutes: 20, itemId: p.id)
            }
        }

        func writingStep(task: Int) -> PlanStep? {
            let ids = content.writing.filter { $0.task == task }.map(\.id)
            guard let t = next(ids, data: data).flatMap(content.task) else { return nil }
            return PlanStep(id: "\(key)-writing", kind: .writing, title: "Writing · Task \(task)",
                            detail: t.topic, minutes: t.minutes, itemId: t.id)
        }

        func speakingStep() -> PlanStep? {
            if index % 2 == 0, let t = next(content.speaking.part1.map(\.id), data: data).flatMap(content.topic) {
                return PlanStep(id: "\(key)-speaking", kind: .speaking, title: "Speaking · Part 1",
                                detail: t.topic, minutes: 6, itemId: t.id)
            }
            if let c = next(content.speaking.part2.map(\.id), data: data).flatMap(content.card) {
                return PlanStep(id: "\(key)-speaking", kind: .speaking, title: "Speaking · Part 2 + 3",
                                detail: c.topic, minutes: 9, itemId: c.id)
            }
            return nil
        }

        switch minutes {
        case ..<20:
            // Short day: one main block, rotating.
            let rotation = index % 3
            if rotation == 0, let s = receptiveStep(order.0) { steps.append(s) }
            else if rotation == 1, let s = speakingStep() { steps.append(s) }
            else if let s = receptiveStep(.listening) { steps.append(s) }
        case ..<40:
            if writingDay, let w = writingStep(task: 1) { steps.append(w) }
            else if let s = receptiveStep(order.0) { steps.append(s) }
            if let s = speakingStep() { steps.append(s) }
        default:
            if writingDay, let w = writingStep(task: 2) {
                steps.append(w)
            } else {
                if let s = receptiveStep(order.0) { steps.append(s) }
                if let s = receptiveStep(order.1) { steps.append(s) }
            }
            if let s = speakingStep() { steps.append(s) }
        }
        return steps
    }

    /// (first, second). The weaker skill comes first on 2 of every 3 days.
    private static func receptiveOrder(index: Int, data: ProgressData) -> (Skill, Skill) {
        let l = accuracy(.listening, data: data)
        let r = accuracy(.reading, data: data)
        var weaker: Skill? = nil
        if let l, let r, abs(l - r) >= 0.08 { weaker = l < r ? .listening : .reading }
        if let weaker {
            let other: Skill = weaker == .listening ? .reading : .listening
            return index % 3 == 1 ? (other, weaker) : (weaker, other)
        }
        return index % 2 == 0 ? (.listening, .reading) : (.reading, .listening)
    }

    private static func accuracy(_ skill: Skill, data: ProgressData) -> Double? {
        let recent = data.attempts.filter { $0.skill == skill }.sorted { $0.date > $1.date }.prefix(5)
        let total = recent.reduce(0) { $0 + $1.total }
        guard total > 0 else { return nil }
        return Double(recent.reduce(0) { $0 + $1.correct }) / Double(total)
    }

    /// First item never practised, otherwise the one practised longest ago.
    private static func next(_ ids: [String], data: ProgressData) -> String? {
        if let fresh = ids.first(where: { data.lastUsedItems[$0] == nil }) { return fresh }
        return ids.min { (data.lastUsedItems[$0] ?? .distantPast) < (data.lastUsedItems[$1] ?? .distantPast) }
    }
}
