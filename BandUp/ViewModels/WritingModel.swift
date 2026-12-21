import Foundation
import Observation

/// One essay being written: text, timer and autosave.
@Observable
final class WritingModel {
    let task: WritingTask
    var text = ""
    private(set) var now = Date()
    private(set) var loaded = false
    private var baseSeconds = 0
    private var startedAt = Date()
    private var countedSeconds = 0
    private var lastSaved = Date.distantPast
    /// When the screen was left. The clock stands still until it opens again.
    @ObservationIgnored private var leftAt: Date?
    @ObservationIgnored private var pendingSave: DispatchWorkItem?

    init(task: WritingTask) { self.task = task }

    var used: Int { baseSeconds + max(0, Int(now.timeIntervalSince(startedAt))) }
    var remaining: Int { task.minutes * 60 - used }
    var words: Int { WordCount.count(text) }

    func load(_ progress: ProgressStore) {
        guard !loaded else { resume(); return }
        loaded = true
        if let d = progress.draft(task.id) {
            text = d.text
            baseSeconds = d.secondsUsed
        }
        startedAt = Date()
        now = Date()
    }

    private func resume() {
        guard let leftAt else { return }
        startedAt += Date().timeIntervalSince(leftAt)
        self.leftAt = nil
        now = Date()
    }

    func tick(_ date: Date) {
        guard leftAt == nil else { return }
        // Ticks stop while the app is in the background. That isn't writing time.
        let gap = date.timeIntervalSince(now)
        if gap > 5 { startedAt += gap }
        now = date
    }

    /// Saves at most every three seconds while typing, and once more just after the last key.
    func changed(_ progress: ProgressStore) {
        pendingSave?.cancel()
        if Date().timeIntervalSince(lastSaved) > 3 { save(progress); return }
        let work = DispatchWorkItem { [weak self, weak progress] in
            guard let self, let progress else { return }
            self.save(progress)
        }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    func save(_ progress: ProgressStore) {
        guard loaded, !progress.demo else { return }
        if text.isEmpty && progress.draft(task.id) == nil { return }
        lastSaved = Date()
        progress.saveDraft(task.id, text: text, seconds: used)
    }

    /// Called when the screen is left. Adds the time since the last call to today's practice time.
    func logTime(_ progress: ProgressStore) {
        tick(Date())
        let end = leftAt ?? now
        let seconds = max(0, Int(end.timeIntervalSince(startedAt)))
        progress.addTime(seconds - countedSeconds, onScreen: false)
        countedSeconds = seconds
        leftAt = end
    }

    /// Stores this version. The draft stays open, so the next version can start from it.
    func finish(_ progress: ProgressStore) -> UUID {
        tick(Date())
        save(progress)
        logTime(progress)
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let last = progress.revisions(task.id).first, last.text == clean { return last.id }
        let r = WritingRevision(id: UUID(), date: Date(), taskId: task.id, taskTitle: task.title, text: clean, seconds: used)
        progress.save(r)
        progress.markUsed(task.id)
        progress.complete(.writing, itemId: task.id)
        return r.id
    }

    func startAgain(_ progress: ProgressStore) {
        logTime(progress)
        text = ""
        baseSeconds = 0
        countedSeconds = 0
        leftAt = nil
        startedAt = Date()
        now = Date()
        progress.clearDraft(task.id)
    }
}
