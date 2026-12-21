import SwiftUI

struct SetupView: View {
    var onDone: () -> Void
    @Environment(ProgressStore.self) private var progress
    @Environment(ContentStore.self) private var content
    @State private var model: SetupModel?

    var body: some View {
        Group {
            if let model { SetupFlow(model: model, onDone: onDone) } else { Color.clear }
        }
        .onAppear {
            guard model == nil else { return }
            let m = SetupModel(settings: progress.settings)
            switch Screenshot.current {
            case "setup-times": m.dailyMinutes = 60; m.matchTimes(); m.stage = .times
            case "setup-listening": m.stage = .listening
            case "setup-writing": m.stage = .writing; m.essay = "I prefer studying in the morning because my mind is fresh."
            case "setup-done": m.stage = .result
            default: break
            }
            model = m
        }
    }
}

private struct SetupFlow: View {
    @Bindable var model: SetupModel
    var onDone: () -> Void
    @Environment(ProgressStore.self) private var progress
    @Environment(ContentStore.self) private var content

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) { page }
                    .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .id(model.stage)
            footer
        }
        .screenBackground()
        .onDisappear { SpeechPlayer.shared.stop() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { SpeechPlayer.shared.stop(); model.back() } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Back")
            .opacity(model.stage == .goal ? 0 : 1)
            .disabled(model.stage == .goal)
            ProgressView(value: Double(model.stage.rawValue + 1), total: Double(SetupModel.Stage.allCases.count))
                .tint(.accentColor)
                .accessibilityLabel("Setup progress")
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private var page: some View {
        switch model.stage {
        case .goal: SetupGoalPage(model: model)
        case .times: SetupTimesPage(model: model)
        case .listening: if let p = content.placement { PlacementListening(part: p.listening, sheet: model.listening) }
        case .reading: if let p = content.placement { PlacementReading(passage: p.reading, sheet: model.reading) }
        case .writing: if let p = content.placement { PlacementWriting(content: p, model: model) }
        case .speaking: if let p = content.placement { PlacementSpeaking(content: p, model: model) }
        case .result: SetupResultPage(model: model)
        }
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Button(primaryTitle) { advance() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canContinue)
                .opacity(canContinue ? 1 : 0.5)
            if let skill = checkSkill {
                Button("Skip \(skill.title)") {
                    SpeechPlayer.shared.stop()
                    model.done.remove(skill)
                    model.next()
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var checkSkill: Skill? {
        switch model.stage {
        case .listening: return .listening
        case .reading: return .reading
        case .writing: return .writing
        case .speaking: return .speaking
        default: return nil
        }
    }

    private var primaryTitle: String {
        switch model.stage {
        case .times: return "Continue to placement check"
        case .result: return "Start using BandUp"
        default: return "Continue"
        }
    }

    private var canContinue: Bool {
        switch model.stage {
        case .listening: return !model.listening.answers.isEmpty
        case .reading: return !model.reading.answers.isEmpty
        case .writing: return !model.writingBands.isEmpty
        case .speaking: return !model.speakingBands.isEmpty
        default: return true
        }
    }

    private func advance() {
        SpeechPlayer.shared.stop()
        if let skill = checkSkill { model.done.insert(skill) }
        if model.stage == .result {
            model.save(to: progress, content: content)
            Reminders.requestPermission { _ in progress.refreshReminders() }
            onDone()
        } else {
            model.next()
        }
    }
}

struct PageTitle: View {
    let title: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.largeTitle.weight(.bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(detail).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }
}

private struct SetupGoalPage: View {
    @Bindable var model: SetupModel

    var body: some View {
        PageTitle(title: "Set your goal", detail: "BandUp builds your week around the band you want and the time you have.")
        VStack(spacing: 14) {
            bandPicker("Target overall", $model.targetBand)
            Divider()
            bandPicker("No skill below", $model.minimumBand)
            Divider()
            bandPicker("Minimum I need", $model.requiredBand)
        }
        .card()
        VStack(alignment: .leading, spacing: 14) {
            Toggle("I have a target date", isOn: $model.hasDate)
            if model.hasDate {
                DatePicker("Exam date", selection: $model.examDate, in: Date()..., displayedComponents: .date)
            }
        }
        .card()
        VStack(alignment: .leading, spacing: 14) {
            Toggle("I have a PTE Academic score", isOn: $model.hasPTE)
            if model.hasPTE {
                Stepper("PTE overall: \(model.pte)", value: $model.pte, in: 10...90)
                if let b = Placement.ieltsFromPTE(model.pte) {
                    Text("About IELTS \(Bands.format(b)) overall. Used as your starting point.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .card()
    }

    private func bandPicker(_ title: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: value) {
                ForEach(Bands.scale.filter { $0 >= 5 }, id: \.self) { Text(Bands.format($0)).tag($0) }
            }
            .labelsHidden()
        }
    }
}

private struct SetupTimesPage: View {
    @Bindable var model: SetupModel

    var body: some View {
        PageTitle(title: "Plan your day", detail: "Practice comes in batches of 30 to 40 minutes, with a break between them.")
        VStack(alignment: .leading, spacing: 14) {
            Text("Time each day").font(.headline)
            MinutesPicker(minutes: $model.dailyMinutes)
            Text(DailyTime.describe(model.dailyMinutes)).font(.subheadline).foregroundStyle(.secondary)
            Divider()
            Toggle("More time as the exam gets closer", isOn: $model.autoIncrease)
            Text("Light practice until nine months before the exam, then half as much again, then double in the last three months.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .card()
        .onChange(of: model.dailyMinutes) { _, _ in model.matchTimes() }
        VStack(alignment: .leading, spacing: 14) {
            Text("When do you want to practise?").font(.headline)
            ForEach(model.times.indices, id: \.self) { i in
                DatePicker(model.times.count == 1 ? "Reminder" : "Batch \(i + 1)", selection: MinuteOfDay.binding($model.times[i]), displayedComponents: .hourAndMinute)
            }
        }
        .card()
    }
}

struct MinutesPicker: View {
    @Binding var minutes: Int
    var body: some View {
        Picker("Minutes each day", selection: $minutes) {
            ForEach([15, 30, 40, 60, 90], id: \.self) { Text("\($0)").tag($0) }
        }
        .pickerStyle(.segmented)
    }
}

enum DailyTime {
    static func describe(_ minutes: Int) -> String {
        let lengths = Planner.batchLengths(dailyMinutes: minutes)
        if lengths.count == 1 { return minutes < 30 ? "One short batch of \(lengths[0]) minutes." : "One batch of \(lengths[0]) minutes." }
        return "\(lengths.count) batches of \(lengths[0]) minutes, with a \(Planner.breakMinutes)-minute break between them."
    }
}

enum MinuteOfDay {
    static func binding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: Date()) ?? Date() },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                minutes.wrappedValue = (c.hour ?? 20) * 60 + (c.minute ?? 0)
            })
    }
}

private struct SetupResultPage: View {
    let model: SetupModel
    @Environment(ContentStore.self) private var content

    var body: some View {
        let bands = model.bands(content.placement)
        PageTitle(title: "You're ready", detail: bands.isEmpty
                  ? "You skipped the check, so your first week covers every skill equally. Estimates appear as you practise."
                  : "This is a rough starting point. It gets more accurate as you practise.")
        VStack(alignment: .leading, spacing: 14) {
            Text("Starting bands").font(.headline)
            HStack { ForEach(Skill.allCases) { BandCell(label: $0.title, band: bands[$0]) } }
        }
        .card()
        VStack(alignment: .leading, spacing: 10) {
            Text("Your plan").font(.headline)
            Label(DailyTime.describe(model.dailyMinutes), systemImage: "clock")
            Label("Every skill each week, with more time for your weakest", systemImage: "chart.bar")
            Label("A reminder at \(model.times.map(Self.clock).joined(separator: " and "))", systemImage: "bell")
        }
        .font(.subheadline)
        .card()
        Text("For natural Listening voices, download Enhanced or Premium English voices on your iPhone: Settings › Accessibility › Spoken Content › Voices › English.")
            .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
    }

    static func clock(_ minutes: Int) -> String {
        (Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()).formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Placement check

private struct PlacementListening: View {
    let part: ListeningPart
    let sheet: AnswerSheet
    private var player: SpeechPlayer { SpeechPlayer.shared }
    @State private var played = false

    var body: some View {
        PageTitle(title: "Listening check", detail: "Read the questions first. The message lasts about a minute and plays once.")
        VStack(alignment: .leading, spacing: 12) {
            Text(part.context).font(.subheadline).foregroundStyle(.secondary)
            Button {
                played = true
                player.rate = 1
                player.load(part.lines.map { SpeechSegment(text: $0.text, voice: $0.voice, pause: 0.5, label: $0.speaker ?? "") }, title: "Listening check", locked: true)
                player.play()
            } label: {
                Label(played ? (player.isPlaying ? "Playing" : "Played") : "Play message", systemImage: played ? "speaker.wave.2.fill" : "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(played)
            .opacity(played ? 0.6 : 1)
        }
        .card()
        ForEach(part.groups) { QuestionGroupView(group: $0, sheet: sheet) }
    }
}

private struct PlacementReading: View {
    let passage: ReadingPassage
    let sheet: AnswerSheet

    var body: some View {
        PageTitle(title: "Reading check", detail: "Take about five minutes. Choose NOT GIVEN if the text doesn't say.")
        VStack(alignment: .leading, spacing: 12) {
            Text(passage.title).font(.title3.weight(.semibold))
            ForEach(passage.paragraphs, id: \.self) { p in
                Text(p.text).font(.system(.body, design: .serif)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
        ForEach(passage.groups) { QuestionGroupView(group: $0, sheet: sheet) }
    }
}

private struct PlacementWriting: View {
    let content: PlacementContent
    @Bindable var model: SetupModel

    var body: some View {
        PageTitle(title: "Writing check", detail: "Write at least \(content.writingMinWords) words in about \(content.writingMinutes) minutes, then rate it honestly.")
        VStack(alignment: .leading, spacing: 12) {
            Text(content.writingPrompt).font(.body).fixedSize(horizontal: false, vertical: true)
            PlainTextEditor(text: $model.essay)
                .frame(height: 220)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("\(WordCount.count(model.essay)) of \(content.writingMinWords) words").font(.subheadline).foregroundStyle(.secondary)
        }
        .card()
        if WordCount.count(model.essay) >= 20 || Screenshot.current != nil {
            RubricPicker(criteria: Rubric.writing(task: 2), bands: $model.writingBands)
        }
    }
}

private struct PlacementSpeaking: View {
    let content: PlacementContent
    @Bindable var model: SetupModel

    var body: some View {
        PageTitle(title: "Speaking check", detail: "Speak for up to a minute. Then listen back and rate yourself.")
        QuestionCard(text: content.speakingPrompt)
        AnswerRecorderView(name: "placement", limit: TimeInterval(content.speakingSeconds), take: $model.take)
        if model.take != nil {
            RubricPicker(criteria: Rubric.speaking, bands: $model.speakingBands)
        }
    }
}
