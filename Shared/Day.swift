import Foundation

/// Calendar helpers. Shared with the widget.
enum Day {
    /// Always Gregorian, whatever calendar the iPhone shows. Made on each use, so it follows a time zone change.
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    /// yyyy-MM-dd
    static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              self.key(date) == key else { return nil }
        return date
    }

    static func start(byAdding days: Int, to date: Date) -> Date {
        let start = Calendar.current.startOfDay(for: date)
        return Calendar.current.date(byAdding: .day, value: days, to: start) ?? start
    }

    /// Stable day counter used to rotate the daily plan.
    static func index(_ date: Date) -> Int {
        let ref = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2024, month: 1, day: 1).date ?? Date(timeIntervalSince1970: 0)
        return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: ref), to: Calendar.current.startOfDay(for: date)).day ?? 0
    }
}
