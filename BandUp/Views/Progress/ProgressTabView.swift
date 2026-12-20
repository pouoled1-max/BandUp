import SwiftUI
import Charts

struct ProgressTabView: View {
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                overallCard
                historyCard
                kindsCard
                activityCard
                VStack(spacing: 0) {
                    NavigationLink(value: Route.mistakes) {
                        RowLink(icon: "exclamationmark.circle", title: "Mistakes to review",
                                trailing: progress.openMistakes.isEmpty ? "None" : "\(progress.openMistakes.count)")
                    }
                    .buttonStyle(.plain).padding(.vertical, 10)
                    Divider().padding(.leading, 52)
                    NavigationLink(value: Route.history) {
                        RowLink(icon: "clock.arrow.circlepath", title: "History", trailing: "\(progress.data.attempts.count + progress.data.manualScores.count)")
                    }
                    .buttonStyle(.plain).padding(.vertical, 10)
                }
                .card(padding: 14)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Progress")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.settings) { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
        }
    }

    private var overallCard: some View {
        let overall = progress.overallEstimate
        let target = progress.settings.targetBand
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Overall estimate").font(.subheadline).foregroundStyle(.secondary)
                    Text(Bands.format(overall))
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .foregroundStyle(overall == nil ? Color.secondary : Color.primary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Target").font(.subheadline).foregroundStyle(.secondary)
                    Text(Bands.format(target)).font(.system(.title, design: .rounded).weight(.semibold)).foregroundStyle(Color.accentColor)
                }
            }
            HStack {
                ForEach(Skill.allCases) { BandCell(label: $0.title, band: progress.estimate($0)) }
            }
            Text(overall == nil
                 ? "Listening and Reading come from your scores. For Writing and Speaking, log the band you get after feedback."
                 : "Listening and Reading are from your last 40 questions. Writing and Speaking are your last 3 logged bands.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card(padding: 18)
    }

    private var historyCard: some View {
        let points = progress.bandHistory
        return VStack(alignment: .leading, spacing: 12) {
            Text("Band over time").font(.headline)
            if points.count < 2 {
                Text("Your chart appears after a few practice sessions.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart {
                    ForEach(points) { p in
                        LineMark(x: .value("Date", p.date), y: .value("Band", p.band))
                            .foregroundStyle(by: .value("Skill", p.skill.title))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Date", p.date), y: .value("Band", p.band))
                            .foregroundStyle(by: .value("Skill", p.skill.title))
                            .symbolSize(22)
                    }
                    RuleMark(y: .value("Target", progress.settings.targetBand))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(Color.secondary)
                }
                .chartForegroundStyleScale(range: Theme.series)
                .chartYScale(domain: 3...9)
                .frame(height: 200)
            }
        }
        .card()
    }

    private var kindsCard: some View {
        let stats = progress.kindStats
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("By question type").font(.headline)
                Spacer()
                Text("weakest first").font(.caption).foregroundStyle(.secondary)
            }
            if stats.isEmpty {
                Text("Do a Reading or Listening set to see which question types cost you marks.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(stats.prefix(8)) { s in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Image(systemName: s.skill.icon).font(.caption).foregroundStyle(.secondary)
                            Text(s.kind).font(.subheadline)
                            Spacer()
                            Text("\(Int((s.accuracy * 100).rounded()))%")
                                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            Text("\(s.correct)/\(s.total)").font(.caption).foregroundStyle(.secondary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.07))
                                Capsule().fill(s.accuracy >= 0.75 ? Theme.good : (s.accuracy >= 0.5 ? Color.accentColor : Theme.bad))
                                    .frame(width: max(4, geo.size.width * s.accuracy))
                            }
                        }
                        .frame(height: 6)
                    }
                }
            }
        }
        .card()
    }

    private var activityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                StatPill(icon: "flame.fill", value: "\(progress.streak)", label: "day streak")
                StatPill(icon: "clock", value: progress.totalMinutes.minutesText, label: "practised")
            }
            Heatmap(days: progress.data.days)
        }
        .card()
    }
}

/// Last 10 weeks. Filled = session completed, light = some practice.
struct Heatmap: View {
    let days: [String: DayRecord]
    private let weeks = 10

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = (cal.component(.weekday, from: today) - cal.firstWeekday + 7) % 7
        let start = cal.date(byAdding: .day, value: -(weeks - 1) * 7 - weekday, to: today) ?? today
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { d in
                            let date = cal.date(byAdding: .day, value: w * 7 + d, to: start) ?? start
                            let rec = days[Day.key(date)]
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(color(rec, future: date > today))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            HStack(spacing: 12) {
                legend(Color.accentColor, "Session done")
                legend(Color.accentColor.opacity(0.35), "Some practice")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func color(_ rec: DayRecord?, future: Bool) -> Color {
        if future { return .clear }
        guard let rec else { return Color.primary.opacity(0.06) }
        if rec.completed { return .accentColor }
        if rec.seconds > 0 { return Color.accentColor.opacity(0.35) }
        return Color.primary.opacity(0.06)
    }

    private func legend(_ c: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 10, height: 10)
            Text(text)
        }
    }
}

// MARK: - Mistakes

struct MistakesView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @State private var open: Set<UUID> = []

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if progress.openMistakes.isEmpty {
                    ContentUnavailableView("No mistakes to review", systemImage: "checkmark.circle",
                                           description: Text("Wrong answers from Reading and Listening appear here."))
                        .padding(.top, 60)
                }
                ForEach(progress.openMistakes) { m in
                    if let found = content.lookup(itemId: m.itemId, questionId: m.questionId) {
                        VStack(alignment: .leading, spacing: 10) {
                            Button {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    if open.contains(m.id) { open.remove(m.id) } else { open.insert(m.id) }
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Image(systemName: m.skill.icon).foregroundStyle(Color.accentColor)
                                        Text(found.set.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        Spacer()
                                        Tag(text: m.kind)
                                    }
                                    Text("\(found.question.number). \(found.question.prompt)")
                                        .font(.subheadline.weight(.medium))
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundStyle(.primary)
                            }
                            .buttonStyle(.plain)
                            if open.contains(m.id) {
                                let opts = found.group.options(for: found.question)
                                if found.group.style == .choice && !opts.isEmpty {
                                    VStack(alignment: .leading, spacing: 4) {
                                        ForEach(opts, id: \.key) { Text($0.label).font(.caption).foregroundStyle(.secondary) }
                                    }
                                }
                                Text("You answered: \(Grader.displayGiven(m.yourAnswer, question: found.question, group: found.group))")
                                    .font(.subheadline)
                                FeedbackView(question: found.question, group: found.group, given: m.yourAnswer, correct: false)
                                Button("Got it") { withAnimation { progress.setReviewed(m) } }
                                    .buttonStyle(SecondaryButtonStyle())
                            }
                        }
                        .card()
                    }
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Mistakes")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - History

struct HistoryView: View {
    @Environment(ProgressStore.self) private var progress

    private struct Entry: Identifiable {
        let id: UUID
        let date: Date
        let skill: Skill
        let title: String
        let detail: String
        let score: String
    }

    private var entries: [Entry] {
        let a = progress.data.attempts.map {
            Entry(id: $0.id, date: $0.date, skill: $0.skill, title: $0.itemTitle,
                  detail: "\($0.mode.title) · \(TimeInterval($0.seconds).clock)", score: "\($0.correct)/\($0.total)")
        }
        let m = progress.data.manualScores.map {
            Entry(id: $0.id, date: $0.date, skill: $0.skill, title: $0.itemTitle, detail: "Logged band", score: Bands.format($0.band))
        }
        return (a + m).sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            if entries.isEmpty {
                Text("Nothing yet. Your tests and practice sessions will be listed here.").foregroundStyle(.secondary)
            }
            ForEach(entries) { e in
                HStack(spacing: 12) {
                    IconBadge(systemName: e.skill.icon)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.title).font(.subheadline.weight(.medium)).lineLimit(1)
                        Text("\(e.date.formatted(date: .abbreviated, time: .shortened)) · \(e.detail)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(e.score).font(.system(.subheadline, design: .rounded).weight(.semibold))
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
    }
}
