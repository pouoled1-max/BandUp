import Foundation
import WidgetKit

enum WidgetBridge {
    static func snapshot(progress: ProgressStore, content: ContentStore, now: Date = Date()) -> WidgetSnapshot {
        var days: [String: WidgetSnapshot.DayInfo] = [:]
        for offset in 0..<7 {
            let date = Day.start(byAdding: offset, to: now)
            let key = Day.key(date)
            let record = progress.data.days[key]
            let steps = record.map(\.plan).flatMap { $0.isEmpty ? nil : $0 } ?? progress.data.week?.day(key)?.steps ?? []
            let quote = content.quote(for: date).map { WidgetSnapshot.QuoteInfo(text: $0.text, author: $0.author, arabic: $0.isArabic) }
            guard !steps.isEmpty else { continue }
            days[key] = .init(batches: Batch.split(steps).map { b in
                .init(title: b.summary, minutes: b.minutes, done: record?.isBatchDone(b) ?? false)
            }, quote: quote)
        }
        let today = Day.key(now), yesterday = Day.key(Day.start(byAdding: -1, to: now))
        let last = progress.data.days[today]?.keepsStreak == true ? today : (progress.streak > 0 ? yesterday : nil)
        let weakest = progress.weakestSkill
        return WidgetSnapshot(generatedAt: now, streak: progress.streak, lastStreakDay: last, weakest: weakest?.title,
                              weakestBand: weakest.flatMap { progress.estimate($0) }, target: progress.settings.targetBand, days: days)
    }

    private static var lastWritten: WidgetSnapshot?

    static func update(progress: ProgressStore, content: ContentStore) {
        guard !progress.demo else { return }
        var s = snapshot(progress: progress, content: content)
        if let old = lastWritten {
            s.generatedAt = old.generatedAt
            if s == old { return }
        }
        lastWritten = s
        SharedFile.write(s)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
