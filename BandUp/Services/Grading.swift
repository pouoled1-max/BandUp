import Foundation

enum Grader {
    /// Lowercases, unifies punctuation, drops leading articles and currency symbols,
    /// so "The Library." and "library" match, and "£1,200" matches "1200".
    static func normalize(_ raw: String) -> String {
        var s = raw.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
        // 1,200 -> 1200
        s = s.replacingOccurrences(of: #"(?<=\d),(?=\d{3})"#, with: "", options: .regularExpression)
        // hyphens and slashes between words become spaces
        s = s.replacingOccurrences(of: "-", with: " ")
        // keep letters, digits, spaces, apostrophes, colons and dots inside numbers (9:30, 2.5)
        var out = ""
        for ch in s {
            if ch.isLetter || ch.isNumber || ch == " " || ch == "'" || ch == ":" || ch == "." {
                out.append(ch)
            } else {
                out.append(" ")
            }
        }
        // trailing / stray dots that are not decimals
        out = out.replacingOccurrences(of: #"\.(?!\d)"#, with: " ", options: .regularExpression)
        var words = out.split(separator: " ").map(String.init)
        while let first = words.first, ["the", "a", "an"].contains(first), words.count > 1 {
            words.removeFirst()
        }
        return words.joined(separator: " ")
    }

    /// Words that count towards "NO MORE THAN X WORDS" (numbers are free, as in the real test).
    /// A number written in words ("three hundred and fifty") is a number too.
    static func countedWords(_ raw: String) -> Int {
        let plain = raw.lowercased().split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "\n" }).map(String.init)
        if !plain.isEmpty, plain.allSatisfy(numberWords.contains) { return 0 }
        return tokensThatCount(raw)
    }

    private static let numberWords: Set<String> = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
        "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "thirty", "forty", "fifty", "sixty", "seventy",
        "eighty", "ninety", "hundred", "thousand", "million", "and"]

    private static func tokensThatCount(_ raw: String) -> Int {
        raw.split(whereSeparator: { $0 == " " || $0 == "\n" })
            .filter { token in !token.allSatisfy { $0.isNumber || $0 == ":" || $0 == "." || $0 == "," || $0 == "£" || $0 == "$" || $0 == "%" } }
            .count
    }

    static func isCorrect(_ answer: String, question: Question, group: QuestionGroup) -> Bool {
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        switch group.style {
        case .choice, .select:
            return question.answers.contains { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        case .text:
            if let limit = group.wordLimit, countedWords(trimmed) > limit { return false }
            let given = normalize(trimmed)
            return question.answers.contains { key in
                if normalize(key) == given { return true }
                // Phone and card numbers: any spacing is fine.
                let digits = key.filter(\.isNumber)
                return digits.count >= 7 && key.allSatisfy { $0.isNumber || $0 == " " } && trimmed.filter(\.isNumber) == digits
                    && trimmed.allSatisfy { $0.isNumber || " -()+".contains($0) }
            }
        }
    }

    /// What to show as "correct answer".
    static func displayAnswer(_ question: Question, group: QuestionGroup) -> String {
        guard let first = question.answers.first else { return "" }
        switch group.style {
        case .text:
            // Spelling variants of a number are accepted but not worth listing.
            if first.rangeOfCharacter(from: .decimalDigits) != nil { return first }
            return question.answers.prefix(2).joined(separator: " or ")
        case .choice, .select:
            if let opt = group.options(for: question).first(where: { $0.key == first }) { return opt.label }
            return first
        }
    }

    static func displayGiven(_ given: String, question: Question, group: QuestionGroup) -> String {
        if given.isEmpty { return "No answer" }
        if group.style == .text { return given }
        return group.options(for: question).first(where: { $0.key == given })?.label ?? given
    }
}

/// Scores a whole passage or recording.
enum Scorer {
    struct Result {
        var correct = 0
        var total = 0
        var byKind: [String: KindScore] = [:]
        var missed: [(question: Question, kind: String)] = []
    }

    static func score(set: QuestionSet, answers: [String: String]) -> Result {
        var r = Result()
        for group in set.groups {
            for q in group.questions {
                let ok = Grader.isCorrect(answers[q.id] ?? "", question: q, group: group)
                var ks = r.byKind[group.kind] ?? KindScore(correct: 0, total: 0)
                ks.total += 1
                r.total += 1
                if ok { ks.correct += 1; r.correct += 1 } else { r.missed.append((q, group.kind)) }
                r.byKind[group.kind] = ks
            }
        }
        return r
    }
}

/// Rough starting bands from the placement check and an earlier PTE Academic score.
enum Placement {
    /// Five questions can only give a rough idea, so the result stays between 4.5 and 7.5.
    static func band(correct: Int, total: Int) -> Double {
        guard total > 0 else { return 5 }
        switch Double(correct) / Double(total) {
        case 0.99...: return 7.5
        case 0.8..<0.99: return 6.5
        case 0.6..<0.8: return 6
        case 0.4..<0.6: return 5.5
        case 0.2..<0.4: return 5
        default: return 4.5
        }
    }

    /// Overall comparison published by the IELTS partners (PTE Academic to IELTS Academic).
    private static let pte: [(Double, Double)] = [(88.1, 8.5), (82.3, 8), (74.6, 7.5), (66.3, 7), (58.5, 6.5), (51.6, 6), (45.4, 5.5), (40.8, 5)]

    static func ieltsFromPTE(_ score: Int) -> Double? {
        guard (10...90).contains(score) else { return nil }
        return pte.first { Double(score) >= $0.0 }?.1 ?? 4.5
    }

    /// A full earlier test says more than five questions, so the two are averaged when both exist.
    static func combine(check: Double?, pte: Double?) -> Double? {
        switch (check, pte) {
        case let (c?, p?): return Bands.roundHalf((c + p) / 2)
        case let (c?, nil): return c
        case let (nil, p?): return p
        default: return nil
        }
    }
}

enum Bands {
    // Raw score (out of 40) to band, using the widely published IELTS conversion tables.
    // Results for shorter sets are scaled to 40 first, so they are estimates.
    private static let listening: [(Int, Double)] = [
        (39, 9.0), (37, 8.5), (35, 8.0), (32, 7.5), (30, 7.0), (26, 6.5), (23, 6.0),
        (18, 5.5), (16, 5.0), (13, 4.5), (10, 4.0), (8, 3.5), (6, 3.0), (4, 2.5), (0, 0)
    ]
    private static let academicReading: [(Int, Double)] = [
        (39, 9.0), (37, 8.5), (35, 8.0), (33, 7.5), (30, 7.0), (27, 6.5), (23, 6.0),
        (19, 5.5), (15, 5.0), (13, 4.5), (10, 4.0), (8, 3.5), (6, 3.0), (4, 2.5), (0, 0)
    ]

    static func band(skill: Skill, rawOutOf40 raw: Int) -> Double {
        let table = skill == .listening ? listening : academicReading
        return table.first { raw >= $0.0 }?.1 ?? 0
    }

    static func scaledBand(skill: Skill, correct: Int, total: Int) -> Double {
        guard total > 0 else { return 0 }
        let raw = Int((Double(correct) / Double(total) * 40).rounded())
        return band(skill: skill, rawOutOf40: raw)
    }

    /// IELTS overall rounding: .25 rounds up to .5, .75 rounds up to the next band.
    static func overall(_ bands: [Double]) -> Double? {
        guard !bands.isEmpty else { return nil }
        let avg = bands.reduce(0, +) / Double(bands.count)
        let whole = avg.rounded(.down)
        let f = avg - whole
        if f < 0.25 { return whole }
        if f < 0.75 { return whole + 0.5 }
        return whole + 1
    }

    static func roundHalf(_ x: Double) -> Double { (x * 2).rounded() / 2 }

    static func format(_ band: Double?) -> String {
        guard let band, band > 0 else { return "–" }
        return String(format: "%.1f", band)
    }

    static let scale: [Double] = stride(from: 4.0, through: 9.0, by: 0.5).map { $0 }
}
