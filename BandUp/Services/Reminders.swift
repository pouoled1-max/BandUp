import Foundation
import UserNotifications

/// Local notifications only (they work with SideStore, server push does not).
/// Schedules the next 14 days, so reminders keep coming even if the app is not opened.
enum Reminders {
    /// Shows reminders as a banner while the app is open too, such as the end of a break.
    private final class Presenter: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
            completionHandler([.banner, .sound])
        }
    }
    private static let presenter = Presenter()
    static func showWhileOpen() { UNUserNotificationCenter.current().delegate = presenter }

    private static let prefixes = ["daily-", "nudge-"]

    struct Planned: Equatable {
        var id: String
        var title: String
        var body: String
        var fire: DateComponents
    }

    static func requestPermission(_ done: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async { done(granted) }
        }
    }

    /// Pure, so it can be tested. `doneToday` holds the numbers of the batches already finished today.
    static func plan(settings: AppSettings, week: WeekPlan?, todayCompleted: Bool, streakSafe: Bool, streak: Int, doneToday: Set<Int> = [],
                     now: Date = Date(), calendar cal: Calendar = Day.calendar) -> [Planned] {
        guard settings.reminderEnabled else { return [] }
        let base = settings.practiceTimes.sorted()
        var out: [Planned] = []

        func at(_ day: Date, _ minutes: Int) -> DateComponents {
            var c = cal.dateComponents([.year, .month, .day], from: day)
            // Without its calendar, the year 2026 could be read as a Hijri year.
            c.calendar = cal
            c.hour = minutes / 60
            c.minute = minutes % 60
            return c
        }

        for offset in 0..<14 {
            guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now)) else { continue }
            if offset == 0 && todayCompleted { continue }
            let key = Day.key(day)
            let batches = week?.day(key)?.batches ?? []
            // Days that grew since the times were chosen get an extra reminder for each extra batch.
            var times = base
            while times.count < batches.count, let last = times.last, last + 90 <= 23 * 60 { times.append(last + 90) }
            for (i, minutes) in times.enumerated() {
                if offset == 0, batches.indices.contains(i), doneToday.contains(batches[i].index) { continue }
                let comps = at(day, minutes)
                guard let fire = cal.date(from: comps), fire > now else { continue }
                let title: String, body: String
                if batches.indices.contains(i) {
                    title = times.count > 1 ? "Batch \(i + 1) is ready" : "Today's batch is ready"
                    body = "\(batches[i].summary), about \(batches[i].minutes) minutes."
                } else {
                    title = "Time to practise"
                    body = "One batch, about \(min(40, max(10, settings.sessionMinutes))) minutes."
                }
                out.append(Planned(id: "daily-\(key)-\(i)", title: title, body: body, fire: comps))
            }
            if settings.streakNudge, !(offset == 0 && streakSafe) {
                let last = times.last ?? 20 * 60
                let minutes = min(max(21 * 60 + 30, last + 90), 23 * 60 + 15)
                let comps = at(day, minutes)
                if minutes > last, let fire = cal.date(from: comps), fire > now {
                    let safe = offset == 0 && streak > 1
                    out.append(Planned(id: "nudge-\(key)", title: safe ? "Keep your \(streak)-day streak" : "Keep your streak",
                                       body: "One short batch is enough for today.", fire: comps))
                }
            }
        }
        return Array(out.prefix(60))   // iOS keeps at most 64
    }

    /// Counts the calls. Two changes in quick succession must not mix their reminders, so only the last one is carried out.
    private static var latest = 0

    static func reschedule(settings: AppSettings, week: WeekPlan?, todayCompleted: Bool, streakSafe: Bool, streak: Int, doneToday: Set<Int>) {
        let planned = plan(settings: settings, week: week, todayCompleted: todayCompleted, streakSafe: streakSafe, streak: streak, doneToday: doneToday)
        latest += 1
        let call = latest
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let ours = pending.map(\.identifier).filter { id in prefixes.contains { id.hasPrefix($0) } }
            DispatchQueue.main.async {
                guard call == latest else { return }
                center.removePendingNotificationRequests(withIdentifiers: ours)
                for p in planned {
                    let c = UNMutableNotificationContent()
                    c.title = p.title
                    c.body = p.body
                    c.sound = .default
                    center.add(UNNotificationRequest(identifier: p.id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: p.fire, repeats: false)))
                }
            }
        }
    }
}
