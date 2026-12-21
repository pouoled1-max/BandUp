import Foundation

/// Builds the weekly plan. Pure and deterministic, so it can be tested without the app.
///
/// - Daily minutes are split into 30–40 minute batches with a break between them.
/// - Each batch has one main task. Every skill gets a turn, and skills further from the target get more turns.
/// - The rest of the batch is filled with short work: words, a quick speaking topic, dictation or mistakes.
enum Planner {
    static let breakMinutes = 10
    static let maximumDailyMinutes = 120

    struct Input {
        var start: Date
        var dailyMinutes: Int
        var autoIncrease: Bool = true
        var daysToExam: Int?
        /// Current band per skill. Missing skills are treated as average.
        var bands: [Skill: Double] = [:]
        var target: Double = 7.5
        var lastUsed: [String: Date] = [:]
        var openMistakes: Int = 0
        var catalog: PlanCatalog
        var calendar: Calendar = .current
    }

    // MARK: Batches

    /// 30 -> [30], 45 -> [40], 60 -> [30, 30], 90 -> [30, 30, 30]. Days under 30 minutes are one short batch.
    static func batchLengths(dailyMinutes: Int) -> [Int] {
        let minutes = min(max(dailyMinutes, 10), maximumDailyMinutes)
        if minutes < 30 { return [minutes] }
        let count = max(1, Int((Double(minutes) / 35).rounded()))
        let each = min(40, max(30, minutes / count))
        return Array(repeating: each, count: count)
    }

    static func minutes(daily: Int, phase: StudyPhase, autoIncrease: Bool) -> Int {
        guard autoIncrease else { return min(daily, maximumDailyMinutes) }
        return min(maximumDailyMinutes, Int((Double(daily) * phase.multiplier / 5).rounded()) * 5)
    }

    // MARK: Which skill leads each batch

    /// Shares `count` main tasks between the skills: one each if there is room, the rest by distance from the target.
    static func skillShares(count: Int, bands: [Skill: Double], target: Double) -> [Skill: Int] {
        var shares = Dictionary(uniqueKeysWithValues: Skill.allCases.map { ($0, 0) })
        let known = bands.values
        let average = known.isEmpty ? 6.5 : known.reduce(0, +) / Double(known.count)
        // Squared, so a skill that is far from the target clearly gets the most practice.
        func weight(_ s: Skill) -> Double {
            let gap = max(0.5, target - (bands[s] ?? average) + 0.5)
            return gap * gap
        }
        let ranked = Skill.allCases.sorted {
            let a = weight($0), b = weight($1)
            return a == b ? $0.rawValue < $1.rawValue : a > b
        }
        var left = count
        for s in ranked where left > 0 { shares[s] = 1; left -= 1 }
        guard left > 0 else { return shares }
        let total = ranked.reduce(0) { $0 + weight($1) }
        // Largest remainder method.
        var rest = left
        var fractions: [(skill: Skill, part: Double)] = []
        for s in ranked {
            let exact: Double = Double(left) * weight(s) / total
            let whole = Int(exact)
            shares[s, default: 0] += whole
            rest -= whole
            fractions.append((s, exact - Double(whole)))
        }
        for f in fractions.sorted(by: { $0.part > $1.part }) where rest > 0 {
            shares[f.skill, default: 0] += 1
            rest -= 1
        }
        return shares
    }

    /// Spreads the shares so the same skill doesn't lead twice in a row unless there is no other choice.
    static func order(_ shares: [Skill: Int]) -> [Skill] {
        var left = shares
        var out: [Skill] = []
        while left.values.contains(where: { $0 > 0 }) {
            let options = Skill.allCases.filter { (left[$0] ?? 0) > 0 }
            let allowed = options.filter { $0 != out.last }
            let pick = (allowed.isEmpty ? options : allowed).max { a, b in
                let x = left[a] ?? 0, y = left[b] ?? 0
                if x != y { return x < y }
                // Same number left: take the one used longest ago.
                return (out.lastIndex(of: a) ?? -1) > (out.lastIndex(of: b) ?? -1)
            }
            guard let pick else { break }
            out.append(pick)
            left[pick, default: 0] -= 1
        }
        return out
    }

    // MARK: Week

    static func week(_ input: Input) -> WeekPlan {
        let phase = StudyPhase.forDaysToExam(input.daysToExam)
        let daily = minutes(daily: input.dailyMinutes, phase: phase, autoIncrease: input.autoIncrease)
        let lengths = batchLengths(dailyMinutes: daily)
        let leads = order(skillShares(count: lengths.count * 7, bands: input.bands, target: input.target))
        var picker = Picker(lastUsed: input.lastUsed)
        var days: [DayPlan] = []
        var turns: [Skill: Int] = [:]
        var n = 0

        for d in 0..<7 {
            let date = input.calendar.date(byAdding: .day, value: d, to: input.calendar.startOfDay(for: input.start)) ?? input.start
            let key = Day.key(date)
            var steps: [PlanStep] = []
            for (b, length) in lengths.enumerated() {
                let lead = leads[n % max(1, leads.count)]
                let turn = turns[lead, default: 0]
                turns[lead] = turn + 1
                steps += batch(index: b, key: key, length: length, lead: lead, turn: turn, dayIndex: d, phase: phase,
                               input: input, picker: &picker)
                n += 1
            }
            days.append(DayPlan(key: key, steps: steps))
        }
        return WeekPlan(start: Day.key(input.start), phase: phase, days: days)
    }

    private static func batch(index: Int, key: String, length: Int, lead: Skill, turn: Int, dayIndex: Int, phase: StudyPhase,
                              input: Input, picker: inout Picker) -> [PlanStep] {
        let c = input.catalog
        var steps: [PlanStep] = []
        var left = length

        func add(_ kind: StepKind, _ title: String, _ detail: String, _ minutes: Int, _ item: String?) {
            steps.append(PlanStep(id: "\(key)-b\(index)-\(steps.count)-\(kind.rawValue)", kind: kind, title: title, detail: detail,
                                  minutes: minutes, itemId: item, batch: index))
            left -= minutes
        }

        // Words open the first batch of the day.
        if index == 0, length >= 20 { add(.words, "Words", "Review due cards and learn new ones", 5, nil) }

        // Main task
        switch lead {
        case .listening:
            let parts = left >= 30 ? 2 : 1
            for _ in 0..<parts {
                if let i = picker.next(c.listening) { add(.listening, "Listening · \(i.title)", i.detail, min(10, left), i.id) }
            }
        case .reading:
            if let i = picker.next(c.reading) { add(.reading, "Reading · \(i.title)", i.detail, min(20, left), i.id) }
        case .writing:
            // Task 2 carries more marks, so it leads on every second turn. It needs most of a batch.
            if turn % 2 == 1 || phase == .intensive, left >= 25, let i = picker.next(c.writing2) {
                add(.writing, "Writing · Task 2", i.detail, min(40, left), i.id)
            } else if let i = picker.next(c.writing1) {
                add(.writing, "Writing · Task 1", "\(i.title): \(i.detail)", min(20, left), i.id)
            }
        case .speaking:
            if let i = picker.next(c.speaking2) { add(.speaking, "Speaking · Parts 2 and 3", i.detail, min(12, left), i.id) }
        }

        // Fill what is left with short work, a different kind each time.
        var fillers: [StepKind] = [.speaking, .listening, .mistakes, .dictation]
        if (dayIndex + index) % 2 == 1 { fillers.swapAt(0, 1) }
        fillers.removeAll { kind in steps.contains { $0.kind == kind } }
        if input.openMistakes == 0 { fillers.removeAll { $0 == .mistakes } }
        for kind in fillers {
            switch kind {
            case .speaking where left >= 5:
                if let i = picker.next(c.speaking1) { add(.speaking, "Speaking · Part 1", i.detail, min(6, left), i.id) }
            case .listening where left >= 10:
                if let i = picker.next(c.listening) { add(.listening, "Listening · \(i.title)", i.detail, 10, i.id) }
            case .mistakes where left >= 5:
                add(.mistakes, "Mistakes", "Look again at questions you missed", 5, nil)
            case .dictation where left >= 5:
                add(.dictation, "Dictation", "Hear a sentence, type it exactly", 5, nil)
            default: break
            }
        }
        if steps.isEmpty { add(.words, "Words", "Review due cards and learn new ones", min(10, length), nil) }
        return steps
    }

    /// New items first, then the ones practised longest ago. Remembers what this week already used.
    private struct Picker {
        var lastUsed: [String: Date]
        private var clock: TimeInterval = 0

        init(lastUsed: [String: Date]) { self.lastUsed = lastUsed }

        mutating func next(_ items: [PlanCatalog.Item]) -> PlanCatalog.Item? {
            let pick = items.first { lastUsed[$0.id] == nil }
                ?? items.min { (lastUsed[$0.id] ?? .distantPast) < (lastUsed[$1.id] ?? .distantPast) }
            if let pick {
                clock += 1
                lastUsed[pick.id] = Date.distantFuture.addingTimeInterval(clock - 1_000_000)
            }
            return pick
        }
    }
}
