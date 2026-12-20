import Foundation
import UserNotifications

/// Local notifications only (they work with SideStore; server push does not).
/// Schedules the next 14 days so reminders keep coming even if the app is not opened.
enum Reminders {
    private static let dailyPrefix = "daily-"
    private static let nudgePrefix = "nudge-"

    static func requestPermission(_ done: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async { done(granted) }
        }
    }

    static func reschedule(settings: AppSettings, todayCompleted: Bool) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let ours = pending.map(\.identifier).filter { $0.hasPrefix(dailyPrefix) || $0.hasPrefix(nudgePrefix) }
            center.removePendingNotificationRequests(withIdentifiers: ours)
            guard settings.reminderEnabled else { return }

            let cal = Calendar.current
            let now = Date()
            let minutes = settings.sessionMinutes

            for offset in 0..<14 {
                guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now)) else { continue }
                let key = Day.key(day)
                if offset == 0 && todayCompleted { continue }

                // Daily reminder
                var comps = cal.dateComponents([.year, .month, .day], from: day)
                comps.hour = settings.reminderHour
                comps.minute = settings.reminderMinute
                if let fire = cal.date(from: comps), fire > now {
                    let c = UNMutableNotificationContent()
                    c.title = "Today's session is ready"
                    c.body = "About \(minutes) minutes. Words, practice and you're done."
                    c.sound = .default
                    add(center, id: dailyPrefix + key, content: c, comps: comps)
                }

                // Evening nudge to keep the streak
                if settings.streakNudge {
                    var n = comps
                    let laterHour = max(21, min(settings.reminderHour + 2, 23))
                    n.hour = laterHour
                    n.minute = laterHour == settings.reminderHour ? min(settings.reminderMinute + 30, 59) : 30
                    if let fire = cal.date(from: n), fire > now {
                        let c = UNMutableNotificationContent()
                        c.title = "Keep your streak"
                        c.body = "A short session still counts. Open BandUp and finish today."
                        c.sound = .default
                        add(center, id: nudgePrefix + key, content: c, comps: n)
                    }
                }
            }
        }
    }

    private static func add(_ center: UNUserNotificationCenter, id: String, content: UNMutableNotificationContent, comps: DateComponents) {
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
