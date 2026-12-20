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
    private(set) var loadError: String?

    init() { load() }

    func load() {
        do {
            reading = try decode("reading", as: [ReadingPassage].self)
            listening = try decode("listening", as: [ListeningPart].self).sorted { $0.part < $1.part }
            writing = try decode("writing", as: [WritingTask].self)
            speaking = try decode("speaking", as: SpeakingBank.self)
            vocab = try decode("vocab", as: [VocabWord].self)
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
