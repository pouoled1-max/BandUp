import Foundation
import Observation

struct QuizQuestion: Identifiable, Equatable {
    let id: Int
    let wordId: String
    let prompt: String
    let detail: String?
    let options: [String]
    let answer: Int
    let word: VocabWord
}

enum QuizBuilder {
    /// Words you are learning come first. The right answer lands on each position equally often,
    /// and wrong options share the word class, so the answer can't be guessed from the form.
    static func make<G: RandomNumberGenerator>(learning: [VocabWord], bank: [VocabWord], count: Int, using rng: inout G) -> [QuizQuestion] {
        let picked = Array((learning.shuffled(using: &rng) + bank.filter { w in !learning.contains(w) }.shuffled(using: &rng)).prefix(count))
        guard bank.count >= 4 else { return [] }
        var positions: [Int] = []
        while positions.count < picked.count { positions += [0, 1, 2, 3].shuffled(using: &rng) }

        return picked.enumerated().map { i, word in
            var pool = bank.filter { $0.id != word.id && $0.pos == word.pos }.shuffled(using: &rng)
            if pool.count < 3 { pool += bank.filter { w in w.id != word.id && !pool.contains(w) }.shuffled(using: &rng) }
            var options = pool.prefix(3).map(\.word)
            options.insert(word.word, at: positions[i])
            // Half the questions use the example sentence with a gap, when the word appears in it unchanged.
            let gap = i % 2 == 1 ? gapped(word) : nil
            return QuizQuestion(id: i, wordId: word.id, prompt: gap ?? word.definition, detail: gap == nil ? "Which word means this?" : "Which word fits the gap?",
                                options: options, answer: positions[i], word: word)
        }
    }

    static func gapped(_ word: VocabWord) -> String? {
        guard let r = word.example.range(of: "\\b" + NSRegularExpression.escapedPattern(for: word.word) + "\\b", options: [.regularExpression, .caseInsensitive]) else { return nil }
        return word.example.replacingCharacters(in: r, with: "______")
    }
}

@Observable
final class QuizModel {
    private(set) var questions: [QuizQuestion] = []
    private(set) var index = 0
    private(set) var chosen: Int?
    private(set) var correct = 0
    private(set) var missed: [VocabWord] = []

    var current: QuizQuestion? { questions.indices.contains(index) ? questions[index] : nil }
    var finished: Bool { !questions.isEmpty && index >= questions.count }

    func start(content: ContentStore, progress: ProgressStore) {
        var rng = SystemRandomNumberGenerator()
        let learning = content.vocab.filter { progress.data.cards[$0.id] != nil }
        questions = QuizBuilder.make(learning: learning, bank: content.vocab, count: 10, using: &rng)
        index = 0
        chosen = nil
        correct = 0
        missed = []
    }

    func choose(_ option: Int, progress: ProgressStore) {
        guard chosen == nil, let q = current else { return }
        chosen = option
        if option == q.answer {
            correct += 1
        } else {
            missed.append(q.word)
            progress.bringBack(q.wordId)
        }
    }

    func next() {
        index += 1
        chosen = nil
    }
}
