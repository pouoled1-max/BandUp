import SwiftUI

struct TodayView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(AppState.self) private var app

    private var plan: [PlanStep] { progress.today.plan }
    private var doneCount: Int { plan.filter { progress.isDone($0) }.count }
    private var nextStep: PlanStep? { plan.first { !progress.isDone($0) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                sessionCard
                stepsCard
                statsCard
                bandsCard
                drivingCard
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { progress.ensureTodayPlan(content: content) }
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text(greeting)
                .font(.largeTitle.weight(.bold))
        }
        .padding(.top, 12)
        .padding(.horizontal, 4)
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        if h < 12 { return "Good morning" }
        if h < 17 { return "Good afternoon" }
        return "Good evening"
    }

    private var sessionCard: some View {
        let total = plan.count
        let fraction = total == 0 ? 0 : Double(doneCount) / Double(total)
        let minutes = plan.filter { !progress.isDone($0) }.reduce(0) { $0 + $1.minutes }
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(progress.today.completed ? "Done for today" : "Today's session")
                        .font(.title2.weight(.semibold))
                    Text(progress.today.completed
                         ? "Nice work. Extra practice is in the Practice tab."
                         : "\(doneCount) of \(total) done · about \(minutes) min left")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                ZStack {
                    ProgressRing(value: fraction, lineWidth: 7)
                    if progress.today.completed {
                        Image(systemName: "checkmark").font(.title3.weight(.bold)).foregroundStyle(Color.accentColor)
                    } else {
                        Text("\(doneCount)/\(total)").font(.system(.subheadline, design: .rounded).weight(.semibold))
                    }
                }
                .frame(width: 62, height: 62)
            }
            if let step = nextStep, let route = Route.forStep(step) {
                Button {
                    app.todayPath.append(route)
                } label: {
                    Label(doneCount == 0 ? "Start" : "Continue", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
            } else {
                Button { app.tab = .practice } label: { Text("Extra practice") }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .card(padding: 18)
    }

    private var stepsCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(plan.enumerated()), id: \.element.id) { i, step in
                if let route = Route.forStep(step) {
                    NavigationLink(value: route) {
                        RowLink(icon: step.kind.icon, title: step.title, subtitle: step.detail,
                                trailing: "\(step.minutes) min", done: progress.isDone(step))
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 10)
                }
                if i < plan.count - 1 { Divider().padding(.leading, 52) }
            }
        }
        .card(padding: 14)
    }

    private var statsCard: some View {
        HStack {
            StatPill(icon: "flame.fill", value: "\(progress.streak)", label: progress.streak == 1 ? "day streak" : "day streak")
            if let days = progress.daysToExam {
                StatPill(icon: "calendar", value: days >= 0 ? "\(days)" : "–", label: "days to exam")
            } else {
                StatPill(icon: "target", value: Bands.format(progress.settings.targetBand), label: "target band")
            }
            StatPill(icon: "clock", value: "\(progress.today.seconds / 60)", label: "min today")
        }
        .card(padding: 14)
    }

    private var bandsCard: some View {
        Button { app.tab = .progress } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Estimated band").font(.headline)
                    Spacer()
                    Text("Target \(Bands.format(progress.settings.targetBand))").font(.subheadline).foregroundStyle(.secondary)
                }
                HStack {
                    ForEach(Skill.allCases) { skill in
                        BandCell(label: skill.title, band: progress.estimate(skill))
                    }
                }
            }
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .card()
    }

    private var drivingCard: some View {
        Button { app.showDriving = true } label: {
            HStack(spacing: 14) {
                IconBadge(systemName: "car.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Driving mode").font(.body.weight(.medium))
                    Text("Listening, words and speaking. Audio only.").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Color.accentColor)
            }
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .card()
    }
}

// MARK: - Onboarding

struct OnboardingView: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(ContentStore.self) private var content
    var onDone: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Welcome to BandUp").font(.title.weight(.bold))
                        Text("One short session a day for IELTS Academic. Set your goal and when you want to be reminded.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(Color.clear)
                }
                Section("Goal") {
                    Picker("Target band", selection: progress.setting(\.targetBand)) {
                        ForEach(Bands.scale.filter { $0 >= 6 }, id: \.self) { Text(Bands.format($0)).tag($0) }
                    }
                    Toggle("I have an exam date", isOn: progress.setting(\.hasExamDate))
                    if progress.settings.hasExamDate {
                        DatePicker("Exam date", selection: progress.setting(\.examDate), in: Date()..., displayedComponents: .date)
                    }
                }
                Section {
                    Picker("Daily session", selection: progress.setting(\.sessionMinutes)) {
                        Text("15 min").tag(15)
                        Text("30 min").tag(30)
                        Text("45 min").tag(45)
                    }
                    .pickerStyle(.segmented)
                    DatePicker("Reminder", selection: ReminderTime.binding(progress), displayedComponents: .hourAndMinute)
                } header: {
                    Text("Every day")
                } footer: {
                    Text("For more natural voices, download Enhanced English voices: Settings › Accessibility › Spoken Content › Voices › English.")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    Reminders.requestPermission { _ in
                        progress.update { $0.settings.onboarded = true }
                        progress.rebuildTodayPlan(content: content)
                        progress.refreshReminders()
                        onDone()
                    }
                } label: { Text("Start") }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
    }
}

enum ReminderTime {
    static func binding(_ progress: ProgressStore) -> Binding<Date> {
        Binding(
            get: {
                var c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                c.hour = progress.settings.reminderHour
                c.minute = progress.settings.reminderMinute
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                progress.update {
                    $0.settings.reminderHour = c.hour ?? 20
                    $0.settings.reminderMinute = c.minute ?? 0
                }
                progress.refreshReminders()
            }
        )
    }
}
