import Foundation
import Observation

/// Answers for one passage or recording while it is being done.
@Observable
final class AnswerSheet {
    let mode: PracticeMode
    var answers: [String: String] = [:]
    /// Practice mode: questions already checked (feedback visible).
    var checked: Set<String> = []
    var submitted = false

    init(mode: PracticeMode) { self.mode = mode }

    func isRevealed(_ q: Question) -> Bool { submitted || checked.contains(q.id) }
    func answer(_ q: Question) -> String { answers[q.id] ?? "" }
    func answeredCount(_ set: QuestionSet) -> Int {
        set.questions.filter { !(answers[$0.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty }.count
    }
}
