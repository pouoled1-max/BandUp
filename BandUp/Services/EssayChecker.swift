import Foundation

/// Offline checks for essays: length, structure and errors that are common for Arabic speakers.
/// It finds patterns, not every mistake. It never gives a band.
enum EssayChecker {
    struct Finding: Identifiable, Equatable {
        enum Level { case fix, consider, good }
        var level: Level
        var title: String
        var detail: String
        var id: String { title + detail }
    }

    private struct Rule {
        let pattern: String
        let title: String
        let detail: String
    }

    private static let rules: [Rule] = [
        Rule(pattern: #"\b(informations|advices|equipments|furnitures|knowledges|homeworks|researches|evidences|softwares|luggages)\b"#, title: "Uncountable noun", detail: "These nouns have no plural. Write “information”, “advice”, “equipment”."),
        Rule(pattern: #"\b(peoples|childrens|mens|womens)\b(?!')"#, title: "Irregular plural", detail: "“People”, “children”, “men” and “women” are already plural."),
        Rule(pattern: #"\bmore (better|easier|harder|cheaper|bigger|faster|healthier|safer|stronger)\b"#, title: "Double comparative", detail: "Use “better” or “more useful”, never both forms together."),
        Rule(pattern: #"\b(discuss|discussed|discussing|mention|mentioned) about\b"#, title: "Extra preposition", detail: "“Discuss” and “mention” take no “about”: discuss the problem."),
        Rule(pattern: #"\bin the other hand\b"#, title: "Fixed phrase", detail: "The phrase is “on the other hand”."),
        Rule(pattern: #"\bin my point of view\b"#, title: "Fixed phrase", detail: "Write “from my point of view” or “in my view”."),
        Rule(pattern: #"\b(depend|depends|depended) (of|in|to)\b"#, title: "Wrong preposition", detail: "Something depends “on” something."),
        Rule(pattern: #"\b(consist|consists|consisted) from\b"#, title: "Wrong preposition", detail: "Something consists “of” parts."),
        Rule(pattern: #"\b(although|though)\b[^.!?]{3,120}, but\b"#, title: "Although ... but", detail: "Use one linking word. “Although it is expensive, it is worth it.”"),
        Rule(pattern: #"\b(he|she|it) (have|do|go|make|need|want|help|cause)\b"#, title: "Subject and verb", detail: "Check the ending after he, she or it: “it helps”, “she has”."),
        Rule(pattern: #"(?<!of )\b(people|children|they|we) (is|was|has)\b"#, title: "Subject and verb", detail: "Plural subjects take “are”, “were” and “have”."),
        Rule(pattern: #"\b(can|should|must|will|would|could|may|might) to\b"#, title: "Verb after a modal", detail: "No “to” after can, should, must or will: “should study”."),
        Rule(pattern: #"\ba (hour|honest|university student who are|apple|important|effective|increase|example|essay|idea|issue)\b"#, title: "a or an", detail: "Use “an” before a vowel sound: “an important reason”."),
        Rule(pattern: #"(?<![A-Za-z'’])i(?![A-Za-z'’.])"#, title: "Small i", detail: "“I” is always a capital letter."),
        Rule(pattern: #" ,|,(?=[A-Za-z])| \."#, title: "Spacing", detail: "No space before a comma or full stop, and one space after it.")
    ]

    static func check(_ text: String, task: Int) -> [Finding] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var out: [Finding] = []
        let words = WordCount.count(trimmed)
        let minimum = task == 1 ? 150 : 250

        // Length
        if words < minimum {
            out.append(Finding(level: .fix, title: "Too short", detail: "\(words) words. You need at least \(minimum), and short answers lose marks."))
        } else if words > (task == 1 ? 220 : 340) {
            out.append(Finding(level: .consider, title: "Longer than needed", detail: "\(words) words. Extra length costs time and adds mistakes."))
        } else {
            out.append(Finding(level: .good, title: "Good length", detail: "\(words) words."))
        }

        // Paragraphs
        let paragraphs = trimmed.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let wanted = task == 1 ? 3 : 4
        if paragraphs.count < wanted {
            out.append(Finding(level: .fix, title: "Paragraphs", detail: task == 1
                ? "Use at least 3: introduction, overview, details."
                : "Use at least 4: introduction, two body paragraphs, conclusion."))
        } else {
            out.append(Finding(level: .good, title: "Clear paragraphs", detail: "\(paragraphs.count) paragraphs."))
        }

        let lower = trimmed.lowercased().replacingOccurrences(of: "’", with: "'")
        if task == 1 {
            if lower.range(of: #"\b(overall|in general|it is clear that|it can be seen that)\b"#, options: .regularExpression) == nil {
                out.append(Finding(level: .fix, title: "No overview", detail: "Add a sentence that starts with “Overall” and gives the main trend. Without it, Task Achievement is limited to about band 5."))
            } else {
                out.append(Finding(level: .good, title: "Overview found", detail: "Make sure it gives the main trends, without numbers."))
            }
            if lower.range(of: #"\d"#, options: .regularExpression) == nil {
                out.append(Finding(level: .consider, title: "No figures", detail: "If the task has data, support each feature with numbers."))
            }
        } else {
            if (paragraphs.last ?? "").lowercased().range(of: #"\b(in conclusion|to conclude|to sum up|in summary|overall)\b"#, options: .regularExpression) == nil {
                out.append(Finding(level: .consider, title: "Conclusion", detail: "Signal your last paragraph clearly, for example with “In conclusion”."))
            }
            if lower.range(of: #"\b(i believe|i think|in my opinion|in my view|i agree|i disagree|my view)\b"#, options: .regularExpression) == nil {
                out.append(Finding(level: .consider, title: "Your position", detail: "If the question asks for your opinion, state it in the introduction and again in the conclusion."))
            }
        }

        // Style
        let contractions = matches(#"\b(\w+'(t|re|ve|ll|m|d)|(it|that|there|he|she|what|let|who)'s)\b"#, in: lower)
        if !contractions.isEmpty {
            out.append(Finding(level: .fix, title: "Contractions", detail: "Write the full form in an essay: " + list(contractions)))
        }
        let informal = matches(#"\b(a lot of|lots of|kids|stuff|gonna|wanna|really|very very|etc|nowadays days|big deal|guys)\b"#, in: lower)
        if !informal.isEmpty {
            out.append(Finding(level: .consider, title: "Informal words", detail: "Choose a more formal word for: " + list(informal)))
        }
        for rule in rules {
            let source = rule.title == "Small i" || rule.title == "Spacing" ? trimmed : lower
            let hits = matches(rule.pattern, in: source)
            if !hits.isEmpty {
                let shown = rule.title == "Spacing" || rule.title == "Small i" ? "" : " Found: " + list(hits)
                out.append(Finding(level: .fix, title: rule.title, detail: rule.detail + shown))
            }
        }
        let repeated = repeatedWords(lower)
        if !repeated.isEmpty {
            out.append(Finding(level: .consider, title: "Repeated words", detail: "Look for synonyms: " + repeated.map { "\($0.0) (\($0.1))" }.joined(separator: ", ")))
        }
        return out.sorted { rank($0.level) < rank($1.level) }
    }

    private static func rank(_ l: Finding.Level) -> Int { l == .fix ? 0 : (l == .consider ? 1 : 2) }

    private static func list(_ items: [String]) -> String {
        var seen: [String] = []
        for i in items where !seen.contains(i) { seen.append(i) }
        return seen.prefix(4).map { "“\($0)”" }.joined(separator: ", ")
    }

    private static func matches(_ pattern: String, in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    private static let common: Set<String> = ["the", "and", "that", "this", "with", "from", "have", "they", "their", "there", "which", "when", "were", "will", "would", "could", "should", "than", "then", "also", "more", "most", "some", "such", "other", "these", "those", "because", "while", "what", "where", "into", "over", "only", "many", "people", "about", "been", "being", "them", "between", "after", "before", "year", "years", "must", "does", "each", "however"]

    private static func repeatedWords(_ text: String) -> [(String, Int)] {
        var counts: [String: Int] = [:]
        for raw in text.split(whereSeparator: { !$0.isLetter }) where raw.count >= 5 {
            let w = String(raw)
            if !common.contains(w) { counts[w, default: 0] += 1 }
        }
        return counts.filter { $0.value >= 6 }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(3).map { ($0.key, $0.value) }
    }
}

/// Numbers from a spoken answer.
enum SpeechMetrics {
    static let fillers: Set<String> = ["um", "umm", "uh", "uhh", "er", "erm", "hmm", "ah"]

    static func wordsPerMinute(transcript: String, seconds: Int) -> Int? {
        let words = WordCount.count(transcript)
        guard seconds >= 5, words >= 3 else { return nil }
        return Int((Double(words) / Double(seconds) * 60).rounded())
    }

    static func fillerCount(_ transcript: String) -> Int {
        transcript.lowercased().split(whereSeparator: { !$0.isLetter }).filter { fillers.contains(String($0)) }.count
    }

    static func comment(wpm: Int) -> String {
        switch wpm {
        case ..<90: return "Slow. Aim for longer groups of words between pauses."
        case 90..<120: return "A little slow, but easy to follow."
        case 120...170: return "A natural speed."
        default: return "Fast. Slow down so that every word is clear."
        }
    }
}
