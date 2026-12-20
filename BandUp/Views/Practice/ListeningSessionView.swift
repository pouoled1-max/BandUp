import SwiftUI
import Combine

struct ListeningSessionView: View {
    let part: ListeningPart
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    private var player: SpeechPlayer { SpeechPlayer.shared }

    enum Phase { case intro, running, results(Attempt) }
    @State private var phase: Phase = .intro
    @State private var sheet = AnswerSheet(mode: .practice)
    @State private var startedAt = Date()
    @State private var audioDone = false
    @State private var checkDeadline: Date?
    @State private var now = Date()
    @State private var confirmQuit = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            switch phase {
            case .intro: intro
            case .running: running
            case .results(let attempt):
                ScrollView {
                    VStack(spacing: 16) {
                        ResultsView(set: part, attempt: attempt) { dismiss() }
                        TranscriptView(part: part)
                    }
                    .padding(16)
                }
                .screenBackground()
            }
        }
        .navigationTitle(isRunning ? "Part \(part.part)" : part.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .navigationBarBackButtonHidden(isRunning)
        .toolbar {
            if isRunning {
                ToolbarItem(placement: .topBarLeading) { Button("Quit") { confirmQuit = true } }
            }
        }
        .confirmationDialog("Leave this part?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Leave without saving", role: .destructive) { player.stop(); dismiss() }
            Button("Stay", role: .cancel) {}
        }
        .onReceive(ticker) { t in
            now = t
            if let deadline = checkDeadline, t >= deadline, !sheet.submitted { submit() }
        }
        .onDisappear { player.stop() }
        .onAppear(perform: screenshotSetup)
    }

    private var isRunning: Bool { if case .running = phase { return true } else { return false } }

    // MARK: Intro

    private var intro: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("PART \(part.part)").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                    Text(part.title).font(.title2.weight(.bold))
                    Text(part.context).foregroundStyle(.secondary)
                    Text("\(part.questions.count) questions").font(.subheadline).foregroundStyle(.secondary)
                }
                .card()
                ModePicker { start($0) }
                Text("Test mode plays the recording once, with no pausing, like the real exam. Use headphones for the best result.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
            .padding(16)
        }
        .screenBackground()
    }

    private func start(_ mode: PracticeMode) {
        sheet = AnswerSheet(mode: mode)
        audioDone = false
        checkDeadline = nil
        startedAt = Date()
        player.rate = mode == .test ? 1.0 : progress.settings.speechRate
        let segments = part.lines.map {
            SpeechSegment(text: $0.text, voice: $0.voice, pause: $0.pause ?? 0.35, label: $0.speaker ?? "Narrator")
        }
        player.load(segments, title: "Listening · Part \(part.part)", locked: mode == .test)
        player.onFinish = {
            audioDone = true
            if sheet.mode == .test { checkDeadline = Date().addingTimeInterval(60) }
        }
        phase = .running
        player.play()
    }

    // MARK: Running

    private var running: some View {
        VStack(spacing: 0) {
            PlayerBar(player: player, locked: sheet.mode == .test, audioDone: audioDone)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 4)
            if let deadline = checkDeadline, !sheet.submitted {
                Text("Check your answers · submitting in \(Int(max(0, deadline.timeIntervalSince(now))))s")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.bad)
                    .padding(.vertical, 4)
            }
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(part.groups) { QuestionGroupView(group: $0, sheet: sheet) }
                    Button(sheet.mode == .test ? "Submit answers" : "Finish") { submit() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(sheet.mode == .test && !audioDone)
                        .opacity(sheet.mode == .test && !audioDone ? 0.5 : 1)
                    if sheet.mode == .test && !audioDone {
                        Text("You can submit when the recording ends.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .screenBackground()
    }

    private func submit() {
        guard !sheet.submitted else { return }
        sheet.submitted = true
        player.stop()
        checkDeadline = nil
        let seconds = Int(Date().timeIntervalSince(startedAt))
        let attempt = progress.recordAttempt(set: part, skill: .listening, mode: sheet.mode, answers: sheet.answers, seconds: seconds)
        phase = .results(attempt)
    }

    private func screenshotSetup() {
        guard Screenshot.current == "listening" else { return }
        start(.practice)
        player.pause()
        if let q = part.questions.first { sheet.answers[q.id] = q.answers.first ?? "" ; sheet.checked.insert(q.id) }
    }
}

struct PlayerBar: View {
    static func rateLabel(_ r: Double) -> String { r == 1 ? "1x" : "\(r)x" }

    let player: SpeechPlayer
    let locked: Bool
    let audioDone: Bool
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(audioDone ? "Recording finished" : (player.current?.label ?? "Ready"))
                        .font(.headline)
                    Text(locked ? "Test · plays once" : "Line \(min(player.index + 1, player.segments.count)) of \(player.segments.count)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if !locked {
                    Menu {
                        ForEach([0.75, 0.9, 1.0, 1.1, 1.25], id: \.self) { r in
                            Button(Self.rateLabel(r)) {
                                player.rate = r
                                progress.update { $0.settings.speechRate = r }
                                if player.isPlaying { player.play(from: player.index) }
                            }
                        }
                    } label: {
                        Text(Self.rateLabel(player.rate))
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                }
            }
            ProgressView(value: audioDone ? 1 : player.progress).tint(.accentColor)
            if !locked {
                HStack(spacing: 36) {
                    Button { player.previous() } label: { Image(systemName: "backward.end.fill") }
                    Button { player.toggle() } label: {
                        Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 46))
                    }
                    Button { player.next() } label: { Image(systemName: "forward.end.fill") }
                }
                .font(.title2)
                .frame(maxWidth: .infinity)
            }
        }
        .card(padding: 14)
    }
}

struct TranscriptView: View {
    let part: ListeningPart

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Transcript").font(.headline)
            Text("Highlighted words are where the answers are.").font(.caption).foregroundStyle(.secondary)
            ForEach(Array(part.lines.enumerated()), id: \.offset) { _, line in
                VStack(alignment: .leading, spacing: 2) {
                    if let s = line.speaker {
                        Text(s.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    Text(marked(line.text)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .card()
    }

    private func marked(_ text: String) -> AttributedString {
        var s = AttributedString(text)
        for q in part.questions {
            guard let e = q.evidence, !e.isEmpty, let r = s.range(of: e) else { continue }
            s[r].backgroundColor = Color.accentColor.opacity(0.18)
            s[r].underlineStyle = .single
        }
        return s
    }
}
