import Foundation
import Observation

/// Read-only practice material bundled with the app (Resources/Content/*.json).
@Observable
final class ContentStore {
    private(set) var reading: [ReadingPassage] = []
    private(set) var listening: [ListeningPart] = []
    private(set) var writing: [WritingTask] = []
    private(set) var speaking = SpeakingBank(part1: [], part2: [])
    private(set) var vocab: [VocabWord] = []
    private(set) var quotes: [Quote] = []
    private(set) var placement: PlacementContent?
    private(set) var loadError: String?

    init() { load() }

    func load() {
        do {
            reading = try decode("reading", as: [ReadingPassage].self)
            listening = try decode("listening", as: [ListeningPart].self).sorted { ($0.test ?? 1, $0.part) < ($1.test ?? 1, $1.part) }
            writing = try decode("writing", as: [WritingTask].self)
            speaking = try decode("speaking", as: SpeakingBank.self)
            vocab = try decode("vocab", as: [VocabWord].self)
            quotes = try decode("quotes", as: [Quote].self)
            placement = try decode("placement", as: PlacementContent.self)
            vocabById = Dictionary(vocab.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            loadError = nil
        } catch {
            loadError = "\(error)"
        }
    }

    private func decode<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json") else {
            throw NSError(domain: "BandUp", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing \(name).json"])
        }
        let data = try Data(contentsOf: url)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw NSError(domain: "BandUp", code: 2, userInfo: [NSLocalizedDescriptionKey: "\(name).json: \(error)"])
        }
    }

    // MARK: Lookups

    @ObservationIgnored private var vocabById: [String: VocabWord] = [:]
    func word(_ id: String) -> VocabWord? { vocabById[id.lowercased()] }

    /// Same quote all day. Arabic and English take turns.
    func quote(for date: Date) -> Quote? {
        guard !quotes.isEmpty else { return nil }
        let n = quotes.count
        return quotes[((Day.index(date) % n) + n) % n]
    }

    /// Finds a word in the bank from any common form ("analysed" -> "analyse").
    func bankWord(matching raw: String) -> VocabWord? {
        let w = raw.lowercased()
        if let hit = vocabById[w] { return hit }
        for (suffix, replacement) in [("ies", "y"), ("es", ""), ("s", ""), ("ed", ""), ("ed", "e"), ("d", ""), ("ing", ""), ("ing", "e"), ("ly", "")] where w.hasSuffix(suffix) && w.count > suffix.count + 2 {
            if let hit = vocabById[String(w.dropLast(suffix.count)) + replacement] { return hit }
        }
        return nil
    }

    var catalog: PlanCatalog {
        PlanCatalog(
            listening: listening.map { .init(id: $0.id, title: "Part \($0.part)", detail: $0.title) },
            reading: reading.map { .init(id: $0.id, title: "Passage", detail: $0.title) },
            writing1: writing.filter { $0.task == 1 }.map { .init(id: $0.id, title: $0.format, detail: $0.topic) },
            writing2: writing.filter { $0.task == 2 }.map { .init(id: $0.id, title: $0.format, detail: $0.topic) },
            speaking1: speaking.part1.map { .init(id: $0.id, title: "Part 1", detail: $0.topic) },
            speaking2: speaking.part2.map { .init(id: $0.id, title: "Parts 2 and 3", detail: $0.topic) })
    }

    func passage(_ id: String) -> ReadingPassage? { reading.first { $0.id == id } }
    func part(_ id: String) -> ListeningPart? { listening.first { $0.id == id } }
    func task(_ id: String) -> WritingTask? { writing.first { $0.id == id } }
    func topic(_ id: String) -> SpeakingTopic? { speaking.part1.first { $0.id == id } }
    func card(_ id: String) -> CueCard? { speaking.part2.first { $0.id == id } }

    func questionSet(_ itemId: String) -> QuestionSet? {
        if let p = passage(itemId) { return p }
        if let l = part(itemId) { return l }
        return nil
    }

    func lookup(itemId: String, questionId: String) -> (set: QuestionSet, question: Question, group: QuestionGroup)? {
        guard let set = questionSet(itemId) else { return nil }
        for g in set.groups {
            if let q = g.questions.first(where: { $0.id == questionId }) { return (set, q, g) }
        }
        return nil
    }

    /// Lines short enough for dictation practice.
    var dictationLines: [DictationLine] {
        var result: [DictationLine] = []
        for part in listening {
            for (i, line) in part.lines.enumerated() where !line.isNarrator {
                let n = line.text.split(separator: " ").count
                if n >= 6 && n <= 16 {
                    result.append(DictationLine(id: "\(part.id)-\(i)", line: line))
                }
            }
        }
        return result
    }
}

struct DictationLine: Identifiable, Hashable {
    let id: String
    let line: ScriptLine
}
