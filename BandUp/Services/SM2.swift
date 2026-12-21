import Foundation

/// Spaced repetition memory for one word (SM-2).
struct CardState: Codable, Equatable {
    /// How easy the word is for you. Starts at 2.5, never below 1.3.
    var ease: Double = 2.5
    /// Days between reviews.
    var interval: Int = 0
    /// Correct answers in a row.
    var reps: Int = 0
    var due: Date
    var reviews: Int = 0
    var lapses: Int = 0

    init(ease: Double = 2.5, interval: Int = 0, reps: Int = 0, due: Date, reviews: Int = 0, lapses: Int = 0) {
        self.ease = ease
        self.interval = interval
        self.reps = reps
        self.due = due
        self.reviews = reviews
        self.lapses = lapses
    }

    private enum Keys: String, CodingKey { case ease, interval, reps, due, reviews, lapses, box }

    /// Version 1 used eight fixed boxes. A box becomes the interval it stood for, so nothing is relearned from zero.
    static let oldBoxIntervals = [0, 1, 3, 7, 14, 30, 60, 120]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        due = try c.decode(Date.self, forKey: .due)
        reviews = try c.decodeIfPresent(Int.self, forKey: .reviews) ?? 0
        lapses = try c.decodeIfPresent(Int.self, forKey: .lapses) ?? 0
        if let box = try c.decodeIfPresent(Int.self, forKey: .box) {
            let safe = min(max(box, 0), Self.oldBoxIntervals.count - 1)
            interval = Self.oldBoxIntervals[safe]
            reps = safe
            ease = 2.5
        } else {
            ease = try c.decodeIfPresent(Double.self, forKey: .ease) ?? 2.5
            interval = try c.decodeIfPresent(Int.self, forKey: .interval) ?? 0
            reps = try c.decodeIfPresent(Int.self, forKey: .reps) ?? 0
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(ease, forKey: .ease)
        try c.encode(interval, forKey: .interval)
        try c.encode(reps, forKey: .reps)
        try c.encode(due, forKey: .due)
        try c.encode(reviews, forKey: .reviews)
        try c.encode(lapses, forKey: .lapses)
    }

    var isLearned: Bool { interval >= 7 }
}

enum SM2 {
    enum Grade: Int, CaseIterable {
        case again = 1, hard = 3, good = 4, easy = 5
        var title: String {
            switch self {
            case .again: return "Again"
            case .hard: return "Hard"
            case .good: return "Good"
            case .easy: return "Easy"
            }
        }
    }

    static let minimumEase = 1.3
    static let maximumInterval = 365

    static func newEase(_ ease: Double, grade: Grade) -> Double {
        let miss = Double(5 - grade.rawValue)
        return max(minimumEase, ease + 0.1 - miss * (0.08 + miss * 0.02))
    }

    /// Days until the next review if this grade is given. 0 means later in the same round.
    static func nextInterval(_ card: CardState?, grade: Grade) -> Int {
        guard grade != .again else { return 0 }
        let reps = card?.reps ?? 0
        let ease = newEase(card?.ease ?? 2.5, grade: grade)
        var days: Int
        switch reps {
        case 0: days = grade == .easy ? 4 : 1
        case 1: days = grade == .hard ? 3 : 6
        default: days = Int((Double(max(1, card?.interval ?? 1)) * ease).rounded())
        }
        if reps >= 2, grade == .hard { days = max(1, Int((Double(max(1, card?.interval ?? 1)) * 1.2).rounded())) }
        // A successful review never brings a word back sooner than the last gap.
        if reps >= 2 { days = max(days, (card?.interval ?? 0) + 1) }
        return min(days, maximumInterval)
    }

    static func review(_ card: CardState?, grade: Grade, now: Date, calendar: Calendar = .current) -> CardState {
        var next = card ?? CardState(due: now)
        let isNew = card == nil
        let days = nextInterval(card, grade: grade)
        next.reviews += 1
        // The first look at a new word is learning, not a lapse, so it doesn't lower the ease.
        if !(isNew && grade == .again) { next.ease = newEase(next.ease, grade: grade) }
        if grade == .again {
            if !isNew, next.reps > 0 { next.lapses += 1 }
            next.reps = 0
            next.interval = 0
            next.due = now.addingTimeInterval(60)
        } else {
            next.reps += 1
            next.interval = days
            let start = calendar.startOfDay(for: now)
            next.due = calendar.date(byAdding: .day, value: days, to: start) ?? now
        }
        return next
    }

    static func label(days: Int) -> String {
        switch days {
        case 0: return "this round"
        case 1: return "1 day"
        case 2..<30: return "\(days) days"
        case 30..<365: return "\(Int((Double(days) / 30).rounded())) mo"
        default: return "1 year"
        }
    }
}
