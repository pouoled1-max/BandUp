import Foundation

/// Calendar helpers. Shared with the widget.
enum Day {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date) -> String { formatter.string(from: date) }
    static func date(_ key: String) -> Date? { formatter.date(from: key) }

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
