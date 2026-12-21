import Foundation
import Observation

/// Runs one AI marking request.
@Observable
final class FeedbackModel {
    enum State: Equatable { case idle, loading, failed(String) }
    private(set) var state: State = .idle
    @ObservationIgnored private var task: Task<Void, Never>?

    func run(config: AIConfig, prompt: String, criteria: [String], onDone: @escaping (AIFeedback) -> Void) {
        guard state != .loading else { return }
        state = .loading
        task = Task { @MainActor [weak self] in
            do {
                let reply = try await AIClient(config: config).send(prompt)
                let feedback = try FeedbackParser.parse(reply, criteria: criteria)
                guard !Task.isCancelled else { return }
                self?.state = .idle
                onDone(feedback)
            } catch {
                // A cancelled request ends with a network error. cancel() has already reset the state.
                guard !Task.isCancelled else { return }
                self?.state = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        task?.cancel()
        state = .idle
    }
}
