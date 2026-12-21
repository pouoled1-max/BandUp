import SwiftUI
import WidgetKit

/// Widget colours, picked for each appearance (contrast 7:1 or better for text).
struct WidgetPalette {
    let background, ink, soft, accent, track: Color

    init(_ scheme: ColorScheme) {
        if scheme == .dark {
            background = Color(red: 0.098, green: 0.118, blue: 0.129)
            ink = Color(red: 0.95, green: 0.96, blue: 0.96)
            soft = Color(red: 0.68, green: 0.72, blue: 0.74)
            accent = Color(red: 0.424, green: 0.788, blue: 0.839)
            track = Color.white.opacity(0.16)
        } else {
            background = .white
            ink = Color(red: 0.07, green: 0.09, blue: 0.10)
            soft = Color(red: 0.33, green: 0.37, blue: 0.39)
            accent = Color(red: 0.059, green: 0.369, blue: 0.431)
            track = Color.black.opacity(0.10)
        }
    }
}

struct WidgetBackgroundView: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { WidgetPalette(scheme).background }
}

/// The whole widget for every size. Also drawn inside the app (Settings › Home Screen widget).
struct BandUpWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date
    let family: WidgetFamily
    @Environment(\.colorScheme) private var scheme

    private var p: WidgetPalette { WidgetPalette(scheme) }
    private var day: WidgetSnapshot.DayInfo? { snapshot?.day(date) }
    private var batches: [WidgetSnapshot.BatchInfo] { day?.batches ?? [] }
    private var done: Int { batches.filter(\.done).count }
    private var next: WidgetSnapshot.BatchInfo? { batches.first { !$0.done } }
    private var streak: Int { snapshot?.liveStreak(on: date) ?? 0 }
    private var allDone: Bool { !batches.isEmpty && next == nil }

    private var title: String {
        if allDone { return "Done for today" }
        return next?.title ?? "Open BandUp for today's batch"
    }
    private var subtitle: String {
        if allDone { return batches.count == 1 ? "1 batch finished" : "\(batches.count) batches finished" }
        guard let next else { return "" }
        return batches.count > 1 ? "Batch \(done + 1) of \(batches.count) · \(next.minutes) min" : "\(next.minutes) min"
    }

    var body: some View {
        switch family {
        case .systemMedium: medium
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: Label(allDone ? "Batch done · \(streak) days" : title, systemImage: allDone ? "checkmark" : "headphones")
        default: small
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("TODAY").font(.caption2.weight(.bold)).foregroundStyle(p.soft)
                Spacer()
                streakLabel
            }
            Spacer(minLength: 6)
            batchText
            Spacer(minLength: 6)
            if let weakest = snapshot?.weakest {
                Text("Weakest: \(weakest)").font(.caption.weight(.semibold)).foregroundStyle(p.soft).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var medium: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text("TODAY'S BATCH").font(.caption2.weight(.bold)).foregroundStyle(p.soft)
                Spacer(minLength: 6)
                batchText
                Spacer(minLength: 6)
                if !batches.isEmpty { progressBar }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 12) {
                stat(icon: "flame.fill", value: "\(streak)", label: streak == 1 ? "day streak" : "days streak")
                stat(icon: "arrow.up.right", value: snapshot?.weakest ?? "No data yet",
                     label: snapshot?.weakestBand.map { "weakest, band \(String(format: "%.1f", $0))" } ?? "weakest skill")
            }
            .frame(width: 128, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var batchText: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if allDone { Image(systemName: "checkmark.circle.fill").foregroundStyle(p.accent).widgetAccentable() }
                Text(title).font(.headline).foregroundStyle(p.ink).lineLimit(family == .systemMedium ? 2 : 3).minimumScaleFactor(0.75)
            }
            if !subtitle.isEmpty {
                Text(subtitle).font(.subheadline.weight(.semibold)).foregroundStyle(p.accent).lineLimit(1).minimumScaleFactor(0.75).widgetAccentable()
            }
        }
    }

    private var streakLabel: some View {
        HStack(spacing: 3) {
            Image(systemName: "flame.fill")
            Text("\(streak)")
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(streak > 0 ? p.accent : p.soft)
        .widgetAccentable()
    }

    private var progressBar: some View {
        HStack(spacing: 4) {
            ForEach(Array(batches.enumerated()), id: \.offset) { _, b in
                Capsule().fill(b.done ? p.accent : p.track).frame(height: 6)
            }
        }
    }

    private func stat(icon: String, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.caption.weight(.bold)).foregroundStyle(p.accent).widgetAccentable()
                Text(value).font(.headline).foregroundStyle(p.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            Text(label).font(.caption).foregroundStyle(p.soft).lineLimit(1).minimumScaleFactor(0.75)
        }
    }

    private var circular: some View {
        Gauge(value: Double(done), in: 0...Double(max(1, batches.count))) {
            Image(systemName: "flame.fill")
        } currentValueLabel: {
            Text("\(streak)")
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel(spoken)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8).widgetAccentable()
            Text(subtitle.isEmpty ? "BandUp" : subtitle).lineLimit(1)
            Text("\(streak)-day streak" + (snapshot?.weakest.map { " · \($0)" } ?? "")).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        var parts = [title, subtitle, "\(streak) day streak"]
        if let w = snapshot?.weakest { parts.append("Weakest skill: \(w)") }
        return parts.filter { !$0.isEmpty }.joined(separator: ". ")
    }
}
