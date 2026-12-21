import Foundation

// Compiled into both the app and the widget.

struct WidgetSnapshot: Codable, Equatable {
    struct BatchInfo: Codable, Equatable {
        var title: String
        var minutes: Int
        var done: Bool
    }
    struct QuoteInfo: Codable, Equatable {
        var text: String
        var author: String
        var arabic: Bool
    }
    struct DayInfo: Codable, Equatable {
        var batches: [BatchInfo]
        var quote: QuoteInfo?
    }

    var generatedAt: Date
    var streak: Int
    /// Last day that kept the streak. The streak is only shown while it is still alive.
    var lastStreakDay: String?
    var weakest: String?
    var weakestBand: Double?
    var target: Double
    /// Today and the next days, so the widget stays right even if the app isn't opened.
    var days: [String: DayInfo]

    func day(_ date: Date) -> DayInfo? { days[Day.key(date)] }

    func liveStreak(on date: Date) -> Int {
        guard let last = lastStreakDay else { return 0 }
        return last == Day.key(date) || last == Day.key(Day.start(byAdding: -1, to: date)) ? streak : 0
    }

    static var sample: WidgetSnapshot {
        let today = Date()
        return WidgetSnapshot(
            generatedAt: today, streak: 12, lastStreakDay: Day.key(today), weakest: "Writing", weakestBand: 6.5, target: 8,
            days: [Day.key(today): DayInfo(
                batches: [BatchInfo(title: "Reading and Speaking", minutes: 31, done: false)],
                quote: QuoteInfo(text: "Little strokes fell great oaks.", author: "Benjamin Franklin", arabic: false))])
    }
}

/// Finds the shared folder, also after SideStore adds the team id to the app group name.
enum AppGroup {
    static let base = "group.com.almalki.bandup"

    static let containerURL: URL? = {
        var candidates: [String] = []
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let data = try? Data(contentsOf: url) {
            candidates += groups(inProfile: data)
        }
        if let listed = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] { candidates += listed }
        candidates.append(base)
        // Prefer our own group if the profile lists several.
        candidates.sort { $0.lowercased().contains("bandup") && !$1.lowercased().contains("bandup") }
        for id in candidates {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) { return url }
        }
        return nil
    }()

    static func groups(inProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)), let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }
}

enum SharedFile {
    private static var url: URL? { AppGroup.containerURL?.appendingPathComponent("widget.json") }

    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let url, let data = try? JSONEncoder().encode(snapshot) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    static func read() -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}
