import Foundation

/// Last seven days in numbers, with one recommendation for the next seven.
struct WeeklyReport: Equatable {
    struct SkillLine: Equatable, Identifiable {
        var skill: Skill
        var activities: Int
        var accuracy: Double?
        var previousAccuracy: Double?
        var id: String { skill.rawValue }
    }
    struct Recommendation: Equatable {
        var title: String
        var detail: String
        var skill: Skill?
    }

    var start: Date
    var end: Date
    var minutes: Int
    var batchesDone: Int
    var batchesPlanned: Int
    var activeDays: Int
    var skills: [SkillLine]
    var weakestKind: String?
    var weakestKindAccuracy: Double?
    var recommendation: Recommendation

    static func make(data: ProgressData, bands: [Skill: Double], now: Date = Date(), calendar: Calendar = .current) -> WeeklyReport {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let previousStart = calendar.date(byAdding: .day, value: -7, to: start) ?? start
        let keys = (0..<7).map { Day.key(calendar.date(byAdding: .day, value: $0, to: start) ?? start) }
        let days = keys.compactMap { data.days[$0] }
        let missedDays = keys.filter { data.days[$0] == nil }

        func attempts(_ skill: Skill, from: Date, to: Date?) -> [Attempt] {
            data.attempts.filter { a in a.skill == skill && a.date >= from && a.date < (to ?? .distantFuture) }
        }
        func accuracy(_ list: [Attempt]) -> Double? {
            let total = list.reduce(0) { $0 + $1.total }
            return total == 0 ? nil : Double(list.reduce(0) { $0 + $1.correct }) / Double(total)
        }
        let lines = Skill.allCases.map { skill -> SkillLine in
            switch skill {
            case .listening, .reading:
                let this = attempts(skill, from: start, to: nil)
                return SkillLine(skill: skill, activities: this.count, accuracy: accuracy(this),
                                 previousAccuracy: accuracy(attempts(skill, from: previousStart, to: start)))
            case .writing:
                return SkillLine(skill: skill, activities: data.revisions.filter { $0.date >= start }.count)
            case .speaking:
                return SkillLine(skill: skill, activities: data.speakingLogs.filter { $0.date >= start }.count)
            }
        }

        var kinds: [String: KindScore] = [:]
        for a in data.attempts where a.date >= previousStart {
            for (k, s) in a.byKind {
                let old = kinds[k] ?? KindScore(correct: 0, total: 0)
                kinds[k] = KindScore(correct: old.correct + s.correct, total: old.total + s.total)
            }
        }
        var weakest: (String, Double)?
        for (kind, score) in kinds.sorted(by: { $0.key < $1.key }) where score.total >= 5 {
            let value = Double(score.correct) / Double(score.total)
            if weakest == nil || value < weakest!.1 { weakest = (kind, value) }
        }

        var done = 0, planned = 0
        for day in days {
            done += day.batchesDone
            planned += max(day.batchesDone, Batch.split(day.plan).count)
        }
        // Days when the app wasn't opened were planned too.
        for key in missedDays { planned += data.week?.day(key)?.batches.count ?? 0 }
        let due = data.cards.values.filter { $0.due <= now }.count

        return WeeklyReport(
            start: start, end: today,
            minutes: days.reduce(0) { $0 + $1.seconds } / 60,
            batchesDone: done, batchesPlanned: planned,
            activeDays: days.filter { $0.seconds > 0 || $0.keepsStreak }.count,
            skills: lines, weakestKind: weakest?.0, weakestKindAccuracy: weakest?.1,
            recommendation: recommend(done: done, planned: planned, lines: lines, weakest: weakest, dueCards: due,
                                      bands: bands, goal: data.settings.minimumSkillBand, dailyMinutes: data.settings.sessionMinutes))
    }

    /// One recommendation only: consistency first, then missing skills, then the weakest question type.
    static func recommend(done: Int, planned: Int, lines: [SkillLine], weakest: (String, Double)?, dueCards: Int,
                          bands: [Skill: Double], goal: Double, dailyMinutes: Int) -> Recommendation {
        if done == 0 {
            return Recommendation(title: "Start with one short batch",
                                  detail: "Finish a single batch on three days next week. A small habit you keep is worth more than a big plan you skip.", skill: nil)
        }
        if planned >= 4, Double(done) / Double(planned) < 0.5 {
            return Recommendation(title: "Make the plan easier to keep",
                                  detail: "You finished \(done) of \(planned) batches. \(dailyMinutes > 30 ? "Lower your daily time in Settings until you finish most days, then build it up again." : "Move your practice time to an hour when you are usually free.")", skill: nil)
        }
        let missing = lines.filter { $0.activities == 0 }.map(\.skill)
        if let skill = missing.min(by: { (bands[$0] ?? 0) < (bands[$1] ?? 0) }) {
            return Recommendation(title: "Bring \(skill.title) back",
                                  detail: "You didn't practise \(skill.title) this week, and your goal needs \(Bands.format(goal)) in every skill. Do two \(skill.title) tasks next week.", skill: skill)
        }
        if let (kind, accuracy) = weakest, accuracy < 0.7 {
            return Recommendation(title: "Work on \(kind)",
                                  detail: "You got \(Int((accuracy * 100).rounded()))% of these right. \(Technique.tip(for: kind))", skill: nil)
        }
        if dueCards > 40 {
            return Recommendation(title: "Catch up on words",
                                  detail: "\(dueCards) words are waiting. Review for five minutes a day and pause new words until the pile is gone.", skill: nil)
        }
        let lowest = bands.sorted { $0.key.rawValue < $1.key.rawValue }.min { $0.value < $1.value }
        if let lowest, lowest.value < goal {
            let skill = lowest.key, band = lowest.value
            return Recommendation(title: "Push \(skill.title) towards \(Bands.format(goal))",
                                  detail: "It's your lowest skill at \(Bands.format(band)). Do one \(skill.title) task in timed mode next week and review every mistake.", skill: skill)
        }
        return Recommendation(title: "Practise under exam conditions",
                              detail: "Every skill is at your goal. Do one full test in timed mode next week to keep it there.", skill: nil)
    }
}

/// Short exam technique for each question type.
enum Technique {
    static func tip(for kind: String) -> String {
        switch kind {
        case "True / False / Not Given", "Yes / No / Not Given":
            return "Find the sentence first. If it says the opposite, choose FALSE or NO. If it says nothing about the point, choose NOT GIVEN."
        case "Matching Headings":
            return "Read the first two sentences and the last one of each paragraph, then choose the heading for the whole paragraph, not for one detail."
        case "Multiple Choice":
            return "Underline the key words, then rule options out. Wrong options often repeat words you heard or read."
        case "Matching":
            return "Read the list of options before the audio starts, and expect the same idea in different words."
        case "Map Labelling":
            return "Find the entrance and the compass first, then follow the directions with your finger."
        case "Form Completion", "Note Completion", "Sentence Completion", "Summary Completion", "Summary Completion (word list)":
            return "Predict the type of word before you answer: a number, a name, a noun or an adjective. Then check spelling and the word limit."
        default:
            return "Review each mistake and find the exact words that give the answer."
        }
    }
}
