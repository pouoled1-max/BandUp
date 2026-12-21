import SwiftUI
import WidgetKit

struct BandUpEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct BandUpProvider: TimelineProvider {
    func placeholder(in context: Context) -> BandUpEntry { BandUpEntry(date: Date(), snapshot: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (BandUpEntry) -> Void) {
        completion(BandUpEntry(date: Date(), snapshot: SharedFile.read() ?? (context.isPreview ? .sample : nil)))
    }

    /// One entry now and one just after each midnight, so the batch and the streak change with the day.
    func getTimeline(in context: Context, completion: @escaping (Timeline<BandUpEntry>) -> Void) {
        let snapshot = SharedFile.read()
        let now = Date()
        var entries = [BandUpEntry(date: now, snapshot: snapshot)]
        for offset in 1...3 {
            entries.append(BandUpEntry(date: Day.start(byAdding: offset, to: now).addingTimeInterval(30), snapshot: snapshot))
        }
        completion(Timeline(entries: entries, policy: .after(Day.start(byAdding: 1, to: now).addingTimeInterval(3600))))
    }
}

struct BandUpTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BandUpToday", provider: BandUpProvider()) { entry in
            WidgetRoot(entry: entry)
        }
        .configurationDisplayName("Today's batch")
        .description("Your next batch, your streak and your weakest skill.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct WidgetRoot: View {
    @Environment(\.widgetFamily) private var family
    let entry: BandUpEntry

    var body: some View {
        BandUpWidgetView(snapshot: entry.snapshot, date: entry.date, family: family)
            .containerBackground(for: .widget) {
                if family == .systemSmall || family == .systemMedium { WidgetBackgroundView() } else { Color.clear }
            }
            .widgetURL(URL(string: "bandup://today"))
    }
}

@main
struct BandUpWidgetBundle: WidgetBundle {
    var body: some Widget { BandUpTodayWidget() }
}
