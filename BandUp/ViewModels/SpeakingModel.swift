import Foundation
import Observation

/// The answers of one speaking activity. Saved as a log you can listen to again later.
@Observable
final class SpeakingModel {
    let itemId: String
    let title: String
    let questions: [String]
    var takes: [Int: Take] = [:]
    var isRecording = false
    private(set) var logId: UUID?
    @ObservationIgnored private let startedAt = Date()

    init(itemId: String, title: String, questions: [String]) {
        self.itemId = itemId
        self.title = title
        self.questions = questions
    }

    private var answers: [SpokenAnswer] {
        questions.indices.compactMap { i in
            takes[i].map { SpokenAnswer(question: questions[i], file: $0.url.lastPathComponent, seconds: $0.seconds, transcript: $0.transcript) }
        }
    }

    /// Saves the log. Transcripts that are still being written are added when they are ready.
    func finish(_ progress: ProgressStore) {
        progress.addTime(Int(Date().timeIntervalSince(startedAt)))
        guard !takes.isEmpty else { return }
        progress.markUsed(itemId)
        progress.complete(.speaking, itemId: itemId)
        let id = UUID()
        logId = id
        progress.save(SpeakingLog(id: id, date: Date(), itemId: itemId, title: title, answers: answers))
        for take in takes.values {
            take.onChange = { [weak progress] in
                guard let progress, var log = progress.data.speakingLogs.first(where: { $0.id == id }) else { return }
                log.answers = self.answers
                progress.save(log)
            }
        }
    }
}
