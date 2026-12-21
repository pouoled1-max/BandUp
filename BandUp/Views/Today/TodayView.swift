import SwiftUI
import UserNotifications

struct TodayView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(AppState.self) private var app
    @State private var breakSet = false
    @State private var breakDenied = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var batches: [Batch] { progress.todayBatches }
    private var current: Batch? { batches.first { !progress.today.isBatchDone($0) } }
    private var doneCount: Int { batches.filter { progress.today.isBatchDone($0) }.count }
    /// Between two batches: the last one is finished and the next hasn't been started.
    private var onBreak: Bool {
        guard let current, doneCount > 0 else { return false }
        return !current.steps.contains { progress.isDone($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                batchCard
                quickActions
                statsCard
                laterCard
                quoteCard
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear.frame(height: 0).background(Theme.paper)   // keeps scrolled text out of the status bar
        }
        .screenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: doneCount) { _, _ in breakSet = false }
        .onAppear {
            progress.ensurePlan(content.catalog)
            WidgetBridge.update(progress: progress, content: content)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.soft)
                Text("Today").font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
            }
            Spacer()
            HStack(spacing: 5) {
                Image(systemName: "flame.fill")
                Text("\(progress.streak)")
            }
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(progress.streak > 0 ? Color.accentColor : Theme.soft)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.accentColor.opacity(0.10), in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(progress.streak) day streak")
        }
        .padding(.top, 12)
        .padding(.horizontal, 4)
    }

    // MARK: Batch

    @ViewBuilder
    private var batchCard: some View {
        if let current {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(batches.count > 1 ? "BATCH \(current.index + 1) OF \(batches.count)" : "TODAY'S BATCH")
                        .font(.caption.weight(.bold)).foregroundStyle(Color.accentColor)
                    Text(current.summary).font(.title2.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Text(remaining(current)).font(.subheadline).foregroundStyle(Theme.soft)
                }
                if onBreak { breakRow }
                VStack(spacing: 0) {
                    ForEach(current.steps) { step in
                        NavRow(route: Route.forStep(step), icon: step.kind.icon, title: step.title, subtitle: step.detail,
                               trailing: "\(step.minutes) min", done: progress.isDone(step))
                            .padding(.vertical, 9)
                        if step.id != current.steps.last?.id { Divider().padding(.leading, 52) }
                    }
                }
                if let next = current.steps.first(where: { !progress.isDone($0) }) {
                    Button {
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["break"])
                        breakSet = false
                        app.todayPath.append(Route.forStep(next))
                    } label: {
                        Label(current.steps.contains { progress.isDone($0) } ? "Continue" : "Start", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityHint(next.title)
                }
            }
            .card(padding: 18)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(Color.accentColor).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Done for today").font(.title2.weight(.semibold))
                        Text("\((progress.today.seconds / 60).minutesText) of practice. Rest, or try something extra.")
                            .font(.subheadline).foregroundStyle(Theme.soft)
                    }
                }
                Button("Extra practice") { app.tab = .practice }.buttonStyle(SecondaryButtonStyle())
            }
            .card(padding: 18)
        }
    }

    private func remaining(_ batch: Batch) -> String {
        let left = batch.steps.filter { !progress.isDone($0) }
        let minutes = left.reduce(0) { $0 + $1.minutes }
        return left.count == batch.steps.count ? "About \(minutes) minutes" : "\(batch.steps.count - left.count) of \(batch.steps.count) done, about \(minutes) minutes left"
    }

    private var breakRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("Take a \(Planner.breakMinutes)-minute break first", systemImage: "cup.and.saucer")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Button(action: remindAfterBreak) {
                    Text(breakSet ? "Reminder set" : "Remind me").font(.subheadline.weight(.semibold)).frame(minHeight: 44).contentShape(Rectangle())
                }
                .disabled(breakSet)
            }
            if breakDenied {
                Text("Notifications are off. Allow them for BandUp in the iPhone Settings app.").font(.footnote).foregroundStyle(Theme.soft)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func remindAfterBreak() {
        Reminders.requestPermission { granted in
            breakDenied = !granted
            guard granted else { return }
            let c = UNMutableNotificationContent()
            c.title = "Break's over"
            c.body = "Your next batch is ready."
            c.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: "break", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(Planner.breakMinutes * 60), repeats: false)))
            breakSet = true
        }
    }

    // MARK: Quick actions

    /// Three across, or stacked when the text is very large.
    private var quickActions: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            quick("headphones", "Listen", "5 minutes") { app.open(.listen) }
            quick("mic", "Speak", "One prompt") { app.todayPath.append(.quickSpeaking) }
            quick("rectangle.stack", "Words", wordsDue) { app.todayPath.append(.wordReview) }
        }
    }

    private var wordsDue: String {
        let n = progress.dueCardIds().count + progress.newCardIds(content: content).count
        return n == 0 ? "All done" : "\(n) to review"
    }

    private func quick(_ icon: String, _ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.title3.weight(.semibold)).foregroundStyle(Color.accentColor).frame(height: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(.primary)
            .card(padding: 14)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(detail)")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Status

    private var statsCard: some View {
        let week = progress.weekProgress
        return VStack(alignment: .leading, spacing: 14) {
            NavigationLink(value: Route.week) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("This week").font(.headline)
                        Spacer()
                        Text("\(week.done) of \(week.planned) batches").font(.subheadline).foregroundStyle(Theme.soft)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
                    }
                    ProgressView(value: Double(min(week.done, week.planned)), total: Double(max(1, week.planned))).tint(.accentColor)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Divider()
            StatRow {
                if let weakest = progress.weakestSkill {
                    StatPill(icon: weakest.icon, value: "\(weakest.title) \(Bands.format(progress.estimate(weakest)))", label: "weakest skill")
                } else {
                    StatPill(icon: "scope", value: "No data yet", label: "weakest skill")
                }
                if let days = progress.daysToExam, days >= 0 {
                    StatPill(icon: "calendar", value: timeLeft(days), label: days == 0 ? "exam day" : "to the exam")
                } else {
                    StatPill(icon: "target", value: Bands.format(progress.settings.targetBand), label: "target band")
                }
            }
        }
        .card()
    }

    private func timeLeft(_ days: Int) -> String {
        if days == 0 { return "Today" }
        if days > 60 { return "\(days / 30) months" }
        return days == 1 ? "1 day" : "\(days) days"
    }

    @ViewBuilder
    private var laterCard: some View {
        let later = batches.filter { $0.index != current?.index && !progress.today.isBatchDone($0) }
        if !later.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Later today").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(later) { b in
                    HStack {
                        Text(b.summary).font(.subheadline)
                        Spacer()
                        Text("\(b.minutes) min").font(.subheadline).foregroundStyle(Theme.soft)
                    }
                }
            }
            .card()
        }
    }

    @ViewBuilder
    private var quoteCard: some View {
        if let q = content.quote(for: Date()) {
            VStack(alignment: .leading, spacing: 8) {
                Text(q.text)
                    .font(q.isArabic ? .title3.weight(.medium) : .system(.title3, design: .serif))
                    .lineSpacing(q.isArabic ? 6 : 2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(q.author).font(.subheadline).foregroundStyle(Theme.soft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, q.isArabic ? .rightToLeft : .leftToRight)
            .card()
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Week

struct WeekPlanView: View {
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let week = progress.data.week {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(week.phase.title) phase").font(.headline)
                        Text(week.phase.detail).font(.subheadline).foregroundStyle(Theme.soft)
                    }
                    .card()
                    ForEach(week.days) { day in dayCard(day) }
                    Text("The plan refreshes every seven days from your latest results.")
                        .font(.footnote).foregroundStyle(Theme.soft).padding(.horizontal, 4)
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Your week")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func dayCard(_ day: DayPlan) -> some View {
        let record = progress.data.days[day.key]
        let steps = record.flatMap { $0.plan.isEmpty ? nil : $0.plan } ?? day.steps
        let isToday = day.key == Day.key(Date())
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(name(day.key)).font(.headline).foregroundStyle(isToday ? Color.accentColor : Color.primary)
                Spacer()
                Text("\(steps.reduce(0) { $0 + $1.minutes }) min").font(.subheadline).foregroundStyle(Theme.soft)
            }
            ForEach(Batch.split(steps)) { b in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: record?.isBatchDone(b) == true ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(record?.isBatchDone(b) == true ? Color.accentColor : Theme.soft)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.summary).font(.subheadline.weight(.medium))
                        Text(b.steps.map(\.title).joined(separator: ", ")).font(.caption).foregroundStyle(Theme.soft)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(record?.isBatchDone(b) == true ? "Done" : "")
            }
        }
        .card()
    }

    private func name(_ key: String) -> String {
        guard let date = Day.date(key) else { return key }
        if Calendar.current.isDateInToday(date) { return "Today" }
        return date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}
