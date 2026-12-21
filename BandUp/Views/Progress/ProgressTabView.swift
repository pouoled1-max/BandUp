import SwiftUI
import Charts

struct ProgressTabView: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                overallCard
                NavRow(route: .report, icon: "doc.text.magnifyingglass", title: "Weekly report", subtitle: progress.weeklyReport.recommendation.title).card(padding: 14)
                trendsCard
                AccuracyCard(title: "By question type", empty: "Finish a Reading or Listening task to see which question types cost you marks.", rows: progress.accuracyByKind)
                AccuracyCard(title: "By topic", empty: "Topics appear after your first few tasks.", rows: progress.accuracyByTopic)
                activityCard
                VStack(spacing: 0) {
                    NavRow(route: .mistakes, icon: "arrow.counterclockwise", title: "Mistakes to review",
                           trailing: progress.openMistakes.isEmpty ? "None" : "\(progress.openMistakes.count)").padding(.vertical, 10)
                    Divider().padding(.leading, 52)
                    NavRow(route: .history, icon: "clock.arrow.circlepath", title: "History",
                           trailing: "\(progress.data.attempts.count + progress.data.manualScores.count)").padding(.vertical, 10)
                }
                .card(padding: 14)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .defaultScrollAnchor(Screenshot.current == "progress-low" ? .bottom : .top)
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
        let settings = progress.settings
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Overall estimate").font(.subheadline).foregroundStyle(Theme.soft)
                    Text(Bands.format(overall))
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .foregroundStyle(overall == nil ? Theme.soft : Color.primary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Target").font(.subheadline).foregroundStyle(Theme.soft)
                    Text(Bands.format(settings.targetBand)).font(.system(.title, design: .rounded).weight(.semibold)).foregroundStyle(Color.accentColor)
                }
            }
            .accessibilityElement(children: .combine)
            BandRow(bands: progress.bands)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                goal("Minimum of \(Bands.format(settings.requiredBand)) overall", met: overall.map { $0 >= settings.requiredBand })
                goal("Target of \(Bands.format(settings.targetBand)) overall", met: overall.map { $0 >= settings.targetBand })
                goal("No skill below \(Bands.format(settings.minimumSkillBand))", met: progress.bands.count == 4 ? progress.bands.values.allSatisfy { $0 >= settings.minimumSkillBand } : nil)
            }
            Text("Estimates from your practice, not official scores. Writing and Speaking use your latest marked or self-rated answers.")
                .font(.footnote).foregroundStyle(Theme.soft)
        }
        .card(padding: 18)
    }

    private func goal(_ text: String, met: Bool?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: met == true ? "checkmark.circle.fill" : "circle").foregroundStyle(met == true ? Theme.good : Theme.soft).accessibilityHidden(true)
            Text(text).font(.subheadline)
            Spacer()
            Text(met == nil ? "No data yet" : (met! ? "Reached" : "Not yet")).font(.subheadline).foregroundStyle(Theme.soft)
        }
        .accessibilityElement(children: .combine)
    }

    /// One small chart per skill, on the same scale, so they can be compared without a colour key.
    private var trendsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Band over time").font(.headline)
                Text("The dashed line is your minimum for each skill.").font(.footnote).foregroundStyle(Theme.soft)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 18) {
                ForEach(Skill.allCases) { TrendChart(skill: $0, points: progress.bandHistory($0).suffix(20), goal: progress.settings.minimumSkillBand) }
            }
        }
        .card()
    }

    private var activityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            StatRow {
                StatPill(icon: "flame.fill", value: "\(progress.streak)", label: "day streak")
                StatPill(icon: "checkmark.square", value: "\(progress.totalBatches)", label: "batches")
                StatPill(icon: "clock", value: progress.totalMinutes.minutesText, label: "practised")
            }
            Heatmap(days: progress.data.days)
        }
        .card()
    }
}

struct TrendChart: View {
    let skill: Skill
    let points: ArraySlice<ProgressStore.BandPoint>
    let goal: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(skill.title).font(.subheadline.weight(.semibold))
                Spacer()
                if let last = points.last { Text(Bands.format(last.band)).font(.system(.subheadline, design: .rounded).weight(.semibold)) }
            }
            if points.count < 2 {
                Text("Two results needed").font(.footnote).foregroundStyle(Theme.soft).frame(maxWidth: .infinity, minHeight: 90)
            } else {
                Chart {
                    RuleMark(y: .value("Goal", goal)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4])).foregroundStyle(Theme.soft.opacity(0.7))
                    ForEach(points) { p in
                        LineMark(x: .value("Date", p.date), y: .value("Band", p.band)).foregroundStyle(Color.accentColor).lineStyle(StrokeStyle(lineWidth: 2))
                    }
                    if let last = points.last {
                        PointMark(x: .value("Date", last.date), y: .value("Band", last.band)).foregroundStyle(Color.accentColor).symbolSize(50)
                    }
                }
                .chartYScale(domain: 3...9)
                .chartYAxis { AxisMarks(values: [3, 5, 7, 9]) { _ in AxisGridLine().foregroundStyle(Color.primary.opacity(0.08)); AxisValueLabel() } }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 2)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
                .frame(height: 96)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(skill.title) trend")
        .accessibilityValue(points.count < 2 ? "Not enough results" : "From band \(Bands.format(points.first?.band)) to \(Bands.format(points.last?.band)) over \(points.count) results")
    }
}

struct AccuracyCard: View {
    let title: String
    let empty: String
    let rows: [ProgressStore.Accuracy]
    @State private var showAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if !rows.isEmpty { Text("Weakest first").font(.footnote).foregroundStyle(Theme.soft) }
            }
            if rows.isEmpty { Text(empty).font(.subheadline).foregroundStyle(Theme.soft) }
            ForEach(showAll ? rows : Array(rows.prefix(5))) { row in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Image(systemName: row.skill.icon).font(.footnote).foregroundStyle(Theme.soft).accessibilityLabel(row.skill.title)
                        Text(row.name).font(.subheadline)
                        Spacer()
                        Text("\(Int((row.value * 100).rounded()))%").font(.system(.subheadline, design: .rounded).weight(.semibold))
                        Text("\(row.correct)/\(row.total)").font(.footnote).foregroundStyle(Theme.soft)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.08))
                            Capsule().fill(Color.accentColor).frame(width: max(4, geo.size.width * row.value))
                        }
                    }
                    .frame(height: 6)
                    .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
            if rows.count > 5 {
                Button(showAll ? "Show fewer" : "Show all \(rows.count)") { withAnimation { showAll.toggle() } }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
        }
        .card()
    }
}

// MARK: - Weekly report

struct WeeklyReportView: View {
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let r = progress.weeklyReport
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(r.start.formatted(.dateTime.day().month(.wide))) to \(r.end.formatted(.dateTime.day().month(.wide)))")
                    .font(.subheadline).foregroundStyle(Theme.soft).padding(.horizontal, 4)
                VStack(alignment: .leading, spacing: 8) {
                    Text("NEXT WEEK").font(.caption.weight(.bold)).foregroundStyle(Color.accentColor)
                    Text(r.recommendation.title).font(.title2.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Text(r.recommendation.detail).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    if let skill = r.recommendation.skill {
                        NavigationLink(value: Route.skill(skill)) { Text("Open \(skill.title)") }.buttonStyle(PrimaryButtonStyle()).padding(.top, 6)
                    }
                }
                .card(padding: 18)
                StatRow {
                    StatPill(icon: "checkmark.square", value: r.batchesPlanned == 0 ? "\(r.batchesDone)" : "\(r.batchesDone) of \(r.batchesPlanned)", label: "batches")
                    StatPill(icon: "clock", value: r.minutes.minutesText, label: "practised")
                    StatPill(icon: "calendar", value: "\(r.activeDays) of 7", label: "active days")
                }
                .card(padding: 14)
                VStack(alignment: .leading, spacing: 14) {
                    Text("Skills").font(.headline)
                    ForEach(r.skills) { line in
                        HStack(spacing: 14) {
                            IconBadge(systemName: line.skill.icon)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.skill.title).font(.body.weight(.medium))
                                Text(line.activities == 0 ? "Not practised" : "\(line.activities) \(line.activities == 1 ? "task" : "tasks")").font(.subheadline).foregroundStyle(Theme.soft)
                            }
                            Spacer()
                            if let a = line.accuracy {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("\(Int((a * 100).rounded()))%").font(.system(.headline, design: .rounded))
                                    if let before = line.previousAccuracy { Text(change(a, before)).font(.footnote).foregroundStyle(Theme.soft).multilineTextAlignment(.trailing) }
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card()
                if let kind = r.weakestKind, let a = r.weakestKindAccuracy {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Weakest question type").font(.headline)
                        Text("\(kind), \(Int((a * 100).rounded()))% correct in the last two weeks").font(.subheadline)
                        Text(Technique.tip(for: kind)).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    }
                    .card()
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Weekly report")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func change(_ now: Double, _ before: Double) -> String {
        let d = Int(((now - before) * 100).rounded())
        if d == 0 { return "Same as last week" }
        return "\(d > 0 ? "Up" : "Down") \(abs(d)) \(abs(d) == 1 ? "point" : "points") on last week"
    }
}

/// Last 10 weeks. Filled = at least one batch finished, light = some practice.
struct Heatmap: View {
    let days: [String: DayRecord]
    private let weeks = 10

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = (cal.component(.weekday, from: today) - cal.firstWeekday + 7) % 7
        let start = cal.date(byAdding: .day, value: -(weeks - 1) * 7 - weekday, to: today) ?? today
        let finished = days.filter { $0.key >= Day.key(start) && $0.value.keepsStreak }.count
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
                legend(Color.accentColor, "Batch done")
                legend(Color.accentColor.opacity(0.35), "Some practice")
            }
            .font(.caption)
            .foregroundStyle(Theme.soft)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Activity in the last ten weeks")
        .accessibilityValue("\(finished == 1 ? "1 day" : "\(finished) days") with a finished batch")
    }

    private func color(_ rec: DayRecord?, future: Bool) -> Color {
        if future { return .clear }
        guard let rec else { return Color.primary.opacity(0.06) }
        if rec.keepsStreak { return .accentColor }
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
                                        Text(found.set.title).font(.caption).foregroundStyle(Theme.soft).lineLimit(1)
                                        Spacer()
                                        Tag(text: m.kind)
                                        Image(systemName: open.contains(m.id) ? "chevron.up" : "chevron.down")
                                            .font(.footnote.weight(.semibold)).foregroundStyle(Theme.soft).accessibilityHidden(true)
                                    }
                                    Text("\(found.question.number). \(found.question.prompt)")
                                        .font(.subheadline.weight(.medium))
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundStyle(.primary)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityValue(open.contains(m.id) ? "Expanded" : "Collapsed")
                            if open.contains(m.id) {
                                let opts = found.group.options(for: found.question)
                                if found.group.style == .choice && !opts.isEmpty {
                                    VStack(alignment: .leading, spacing: 4) {
                                        ForEach(opts, id: \.key) { Text($0.label).font(.caption).foregroundStyle(Theme.soft) }
                                    }
                                }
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
        .onAppear { if progress.openMistakes.isEmpty { progress.complete(.mistakes) } }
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
            Entry(id: $0.id, date: $0.date, skill: $0.skill, title: $0.itemTitle, detail: ($0.source ?? .marked).title, score: Bands.format($0.band))
        }
        return (a + m).sorted { $0.date > $1.date }
    }

    var body: some View {
        let entries = self.entries
        List {
            if entries.isEmpty {
                Text("Nothing yet. Everything you finish is listed here.").foregroundStyle(Theme.soft)
            }
            ForEach(entries) { e in
                HStack(spacing: 12) {
                    IconBadge(systemName: e.skill.icon)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.title).font(.subheadline.weight(.medium)).lineLimit(2)
                        Text("\(e.date.formatted(date: .abbreviated, time: .shortened)) · \(e.detail)")
                            .font(.caption).foregroundStyle(Theme.soft)
                    }
                    Spacer()
                    Text(e.score).font(.system(.subheadline, design: .rounded).weight(.semibold))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(e.skill.title), \(e.title)")
                .accessibilityValue("\(e.score), \(e.detail), \(e.date.formatted(date: .abbreviated, time: .shortened))")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
    }
}
