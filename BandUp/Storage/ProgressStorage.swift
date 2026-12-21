import Foundation
import SwiftData

/// Loads and saves ProgressData. The app talks to this protocol, tests can use an in-memory database.
protocol ProgressStorage: AnyObject {
    /// nil when the database is empty.
    func load() -> ProgressData?
    func save(_ data: ProgressData) throws
}

/// Keeps one entity type in step with a dictionary of values. Only rows that changed are written.
private final class EntityTable<E: StoredEntity> {
    private var rows: [String: E] = [:]
    private var last: [String: E.Value] = [:]

    func load(_ context: ModelContext) throws -> [String: E.Value] {
        rows = [:]
        last = [:]
        for e in try context.fetch(FetchDescriptor<E>()) {
            guard let v = e.value else { continue }
            rows[e.entityKey] = e
            last[e.entityKey] = v
        }
        return last
    }

    func sync(_ values: [String: E.Value], _ context: ModelContext) {
        for (key, v) in values where last[key] != v {
            if let row = rows[key] {
                row.apply(v)
            } else {
                let row = E(key: key, value: v)
                context.insert(row)
                rows[key] = row
            }
        }
        for key in last.keys where values[key] == nil {
            if let row = rows.removeValue(forKey: key) { context.delete(row) }
        }
        last = values
    }
}

final class SwiftDataStorage: ProgressStorage {
    static let schema = Schema([AttemptEntity.self, MistakeEntity.self, BandScoreEntity.self, DraftEntity.self, RevisionEntity.self,
                                SpeakingLogEntity.self, CardEntity.self, SavedWordEntity.self, DayEntity.self, StateEntity.self])

    private let container: ModelContainer
    private let context: ModelContext
    private let attempts = EntityTable<AttemptEntity>()
    private let mistakes = EntityTable<MistakeEntity>()
    private let bands = EntityTable<BandScoreEntity>()
    private let drafts = EntityTable<DraftEntity>()
    private let revisions = EntityTable<RevisionEntity>()
    private let speaking = EntityTable<SpeakingLogEntity>()
    private let cards = EntityTable<CardEntity>()
    private let words = EntityTable<SavedWordEntity>()
    private let days = EntityTable<DayEntity>()
    private let state = EntityTable<StateEntity>()

    /// `url` nil = in memory (tests).
    init(url: URL?) throws {
        let config: ModelConfiguration
        if let url {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            config = ModelConfiguration("BandUp", schema: Self.schema, url: url, cloudKitDatabase: .none)
        } else {
            config = ModelConfiguration("BandUpMemory", schema: Self.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        }
        container = try ModelContainer(for: Self.schema, configurations: [config])
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Database", isDirectory: true).appendingPathComponent("BandUp.store")
    }

    /// Opens the database. A damaged file is set aside (never deleted) and a new one is started.
    static func open(_ url: URL = defaultURL) -> (storage: SwiftDataStorage?, wasDamaged: Bool) {
        if let s = readable(url) { return (s, false) }
        let folder = url.deletingLastPathComponent()
        let aside = folder.deletingLastPathComponent().appendingPathComponent("Database-damaged-\(Int(Date().timeIntervalSince1970))")
        try? FileManager.default.moveItem(at: folder, to: aside)
        return (readable(url), true)
    }

    /// Opening can work while reading fails, and that must not look like an empty database.
    private static func readable(_ url: URL) -> SwiftDataStorage? {
        do {
            let s = try SwiftDataStorage(url: url)
            s.preloaded = try s.read()
            return s
        } catch {
            return nil
        }
    }

    private var preloaded: ProgressData?

    private enum StateKey: String, CaseIterable { case settings, week, baseline, highlights, lastExport, lastUsedItems }

    func load() -> ProgressData? {
        if let d = preloaded {
            preloaded = nil
            return d
        }
        return try? read()
    }

    private func read() throws -> ProgressData? {
        let s = try state.load(context)
        guard let raw = s[StateKey.settings.rawValue] else { return nil }
        var d = ProgressData()
        d.settings = Blob.decode(AppSettings.self, raw) ?? AppSettings()
        d.week = s[StateKey.week.rawValue].flatMap { Blob.decode(WeekPlan.self, $0) }
        d.baseline = s[StateKey.baseline.rawValue].flatMap { Blob.decode([String: Double].self, $0) } ?? [:]
        d.highlights = s[StateKey.highlights.rawValue].flatMap { Blob.decode([String: [[Int]]].self, $0) } ?? [:]
        d.lastUsedItems = s[StateKey.lastUsedItems.rawValue].flatMap { Blob.decode([String: Date].self, $0) } ?? [:]
        d.lastExport = s[StateKey.lastExport.rawValue].flatMap { Blob.decode([Date].self, $0)?.first }
        d.attempts = try attempts.load(context).values.sorted { $0.date < $1.date }
        d.mistakes = try mistakes.load(context).values.sorted { $0.date < $1.date }
        d.manualScores = try bands.load(context).values.sorted { $0.date < $1.date }
        d.drafts = try drafts.load(context)
        d.revisions = try revisions.load(context).values.sorted { $0.date < $1.date }
        d.speakingLogs = try speaking.load(context).values.sorted { $0.date < $1.date }
        d.cards = try cards.load(context)
        d.customWords = try words.load(context).values.sorted { $0.added < $1.added }
        d.days = try days.load(context)
        return d
    }

    func save(_ d: ProgressData) throws {
        func byId<T>(_ list: [T], _ id: (T) -> String) -> [String: T] {
            Dictionary(list.map { (id($0), $0) }, uniquingKeysWith: { _, b in b })
        }
        attempts.sync(byId(d.attempts) { $0.id.uuidString }, context)
        mistakes.sync(byId(d.mistakes) { $0.id.uuidString }, context)
        bands.sync(byId(d.manualScores) { $0.id.uuidString }, context)
        drafts.sync(d.drafts, context)
        revisions.sync(byId(d.revisions) { $0.id.uuidString }, context)
        speaking.sync(byId(d.speakingLogs) { $0.id.uuidString }, context)
        cards.sync(d.cards, context)
        words.sync(byId(d.customWords) { $0.id }, context)
        days.sync(d.days, context)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]   // stable bytes, so unchanged values are not rewritten
        var s: [String: Data] = [:]
        s[StateKey.settings.rawValue] = try encoder.encode(d.settings)
        if let w = d.week { s[StateKey.week.rawValue] = try encoder.encode(w) }
        s[StateKey.baseline.rawValue] = try encoder.encode(d.baseline)
        s[StateKey.highlights.rawValue] = try encoder.encode(d.highlights)
        s[StateKey.lastUsedItems.rawValue] = try encoder.encode(d.lastUsedItems)
        if let e = d.lastExport { s[StateKey.lastExport.rawValue] = try encoder.encode([e]) }
        state.sync(s, context)
        try context.save()
    }
}
