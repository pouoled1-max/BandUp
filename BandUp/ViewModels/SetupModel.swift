import Foundation
import Observation

/// Goal, practice times, and the short placement check. Every part of the check can be skipped.
@Observable
final class SetupModel {
    enum Stage: Int, CaseIterable { case goal, times, listening, reading, writing, speaking, result }

    var stage: Stage = .goal
    var targetBand = 8.0
    var minimumBand = 7.5
    var requiredBand = 6.0
    var hasDate = true
    var examDate = Date()
    var dailyMinutes = 30
    var autoIncrease = true
    var times: [Int] = [20 * 60]
    var hasPTE = false
    var pte = 69

    let listening = AnswerSheet(mode: .test)
    let reading = AnswerSheet(mode: .test)
    var essay = ""
    var writingBands: [String: Double] = [:]
    var take: Take?
    var speakingBands: [String: Double] = [:]
    var done: Set<Skill> = []

    init(settings: AppSettings) {
        targetBand = settings.targetBand
        minimumBand = settings.minimumSkillBand
        requiredBand = settings.requiredBand
        hasDate = settings.setupVersion < 2 ? true : settings.hasExamDate
        examDate = settings.hasExamDate ? settings.examDate : AppSettings().examDate
        // Version 1 offered 45 minutes, which is no longer a choice.
        dailyMinutes = settings.sessionMinutes == 45 ? 40 : settings.sessionMinutes
        autoIncrease = settings.autoIncrease
        times = settings.practiceTimes
        hasPTE = settings.pteScore != nil
        pte = settings.pteScore ?? 69
        matchTimes()
    }

    var batchLengths: [Int] { Planner.batchLengths(dailyMinutes: dailyMinutes) }

    /// One practice time per batch.
    func matchTimes() {
        let count = batchLengths.count
        while times.count < count { times.append(min(23 * 60, (times.last ?? 17 * 60) + 90)) }
        if times.count > count { times = Array(times.prefix(count)) }
    }

    func next() { stage = Stage(rawValue: stage.rawValue + 1) ?? .result }
    func back() { stage = Stage(rawValue: stage.rawValue - 1) ?? .goal }

    private static func average(_ bands: [String: Double]) -> Double? {
        bands.isEmpty ? nil : min(8, Bands.roundHalf(bands.values.reduce(0, +) / Double(bands.count)))
    }

    func bands(_ content: PlacementContent?) -> [Skill: Double] {
        let earlier = hasPTE ? Placement.ieltsFromPTE(pte) : nil
        var out: [Skill: Double] = [:]
        for skill in Skill.allCases {
            var check: Double?
            if done.contains(skill), let content {
                switch skill {
                case .listening: let r = Scorer.score(set: content.listening, answers: listening.answers); check = Placement.band(correct: r.correct, total: r.total)
                case .reading: let r = Scorer.score(set: content.reading, answers: reading.answers); check = Placement.band(correct: r.correct, total: r.total)
                case .writing: check = Self.average(writingBands)
                case .speaking: check = Self.average(speakingBands)
                }
            }
            if let b = Placement.combine(check: check, pte: earlier) { out[skill] = b }
        }
        return out
    }

    func save(to progress: ProgressStore, content: ContentStore) {
        let result = bands(content.placement)
        progress.update { d in
            d.settings.targetBand = targetBand
            d.settings.minimumSkillBand = minimumBand
            d.settings.requiredBand = requiredBand
            d.settings.hasExamDate = hasDate
            d.settings.examDate = examDate
            d.settings.sessionMinutes = dailyMinutes
            d.settings.autoIncrease = autoIncrease
            d.settings.practiceTimes = times.sorted()
            d.settings.pteScore = hasPTE ? pte : nil
            d.settings.onboarded = true
            d.settings.setupVersion = 2
            for (skill, band) in result { d.baseline[skill.rawValue] = band }
        }
        progress.rebuildPlan(content.catalog)
        progress.saveNow()
        WidgetBridge.update(progress: progress, content: content)
    }
}
