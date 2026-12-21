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

    init(task: WritingTask) { self.task = task }

    var used: Int { baseSeconds + max(0, Int(now.timeIntervalSince(startedAt))) }
    var remaining: Int { task.minutes * 60 - used }
    var words: Int { WordCount.count(text) }

    func load(_ progress: ProgressStore) {
        guard !loaded else { return }
        loaded = true
        if let d = progress.draft(task.id) {
            text = d.text
            baseSeconds = d.secondsUsed
        }
        startedAt = Date()
        now = Date()
    }

    func tick(_ date: Date) { now = date }

    func changed(_ progress: ProgressStore) {
        if Date().timeIntervalSince(lastSaved) > 3 { save(progress) }
    }

    func save(_ progress: ProgressStore) {
        guard loaded, !progress.demo else { return }
        if text.isEmpty && progress.draft(task.id) == nil { return }
        lastSaved = Date()
        progress.saveDraft(task.id, text: text, seconds: used)
    }

    /// Adds the time since the last call to today's practice time.
    func logTime(_ progress: ProgressStore) {
        let seconds = max(0, Int(Date().timeIntervalSince(startedAt)))
        progress.addTime(seconds - countedSeconds)
        countedSeconds = seconds
    }

    /// Stores this version. The draft stays open, so the next version can start from it.
    func finish(_ progress: ProgressStore) -> UUID {
        now = Date()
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
        startedAt = Date()
        now = Date()
        progress.clearDraft(task.id)
    }
}
