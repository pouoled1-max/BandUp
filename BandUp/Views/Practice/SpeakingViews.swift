import SwiftUI
import Combine
import UIKit

// MARK: - Part 1

struct SpeakingPart1View: View {
    let topic: SpeakingTopic
    @Environment(ProgressStore.self) private var progress
    @State private var index = 0
    @State private var showReview = false
    @State private var model: SpeakingModel

    init(topic: SpeakingTopic) {
        self.topic = topic
        _model = State(initialValue: SpeakingModel(itemId: topic.id, title: "Part 1 · \(topic.topic)", questions: topic.questions))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if showReview {
                    SpeakingReview(logId: model.logId)
                } else {
                    Text("Question \(index + 1) of \(topic.questions.count)").font(.subheadline).foregroundStyle(Theme.soft)
                    QuestionCard(text: topic.questions[index])
                    AnswerRecorderView(name: "\(topic.id)-q\(index + 1)", limit: 45,
                                       take: take(index), onRecording: { model.isRecording = $0 })
                        .id(index)
                    Text("Aim for two or three sentences: answer, reason, example.")
                        .font(.footnote).foregroundStyle(Theme.soft).padding(.horizontal, 4)
                    Button(index + 1 < topic.questions.count ? "Next question" : "Finish") {
                        SpeechPlayer.shared.stop()
                        if index + 1 < topic.questions.count { index += 1 } else { model.finish(progress); showReview = true }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.isRecording)
                    .opacity(model.isRecording ? 0.5 : 1)
                }
            }
            .padding(16)
        }
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(topic.topic)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            SpeechPlayer.shared.stop()
            model.keepAnswers(progress)
        }
    }

    private func take(_ i: Int) -> Binding<Take?> {
        Binding(get: { model.takes[i] }, set: { model.takes[i] = $0 })
    }
}

private extension SpeakingModel {
    /// Leaving before the end still saves what was recorded. Runs after the recorder has stopped and handed over its last answer.
    func keepAnswers(_ progress: ProgressStore) {
        DispatchQueue.main.async {
            if self.logId == nil && !self.takes.isEmpty { self.finish(progress) }
        }
    }
}

// MARK: - Quick prompt

/// One question, up to a minute. For a spare moment.
struct QuickSpeakingView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @State private var offset = 0
    @State private var model: SpeakingModel?
    @State private var showReview = false

    private var prompts: [String] {
        content.speaking.part2.flatMap(\.discussion) + content.speaking.part1.flatMap(\.questions)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if showReview {
                    SpeakingReview(logId: model?.logId)
                    Button("Another prompt") { showReview = false; offset += 1; load() }.buttonStyle(SecondaryButtonStyle())
                } else if let model {
                    QuestionCard(text: model.questions[0])
                    AnswerRecorderView(name: model.itemId, limit: 60, take: Binding(get: { model.takes[0] }, set: { model.takes[0] = $0 }),
                                       onRecording: { model.isRecording = $0 })
                        .id(model.questions[0])
                    Text("Give your answer, explain why, then add an example.")
                        .font(.footnote).foregroundStyle(Theme.soft).padding(.horizontal, 4)
                    if model.takes[0] != nil {
                        Button("Review my answer") { model.finish(progress); showReview = true }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(model.isRecording)
                            .opacity(model.isRecording ? 0.5 : 1)
                    } else {
                        Button("Another prompt") { SpeechPlayer.shared.stop(); offset += 1; load() }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(model.isRecording)
                            .opacity(model.isRecording ? 0.5 : 1)
                    }
                }
            }
            .padding(16)
        }
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("Quick prompt")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if model == nil { load() } }
        .onDisappear {
            SpeechPlayer.shared.stop()
            model?.keepAnswers(progress)
        }
    }

    private func load() {
        let all = prompts
        guard !all.isEmpty else { return }
        let used = progress.data.speakingLogs.filter { $0.itemId == "quick" }.count
        let question = all[(Day.index(Date()) * 7 + used + offset) % all.count]
        model = SpeakingModel(itemId: "quick", title: "Quick prompt", questions: [question])
    }
}

// MARK: - Part 2 + 3

struct SpeakingPart2View: View {
    let card: CueCard
    @Environment(ProgressStore.self) private var progress

    enum Stage { case card, prep, talk, discussion, summary }
    @State private var stage: Stage = .card
    @State private var prepEnds = Date()
    @State private var now = Date()
    @State private var notes = ""
    @State private var discussionIndex = 0
    @State private var model: SpeakingModel

    private let ticker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    init(card: CueCard) {
        self.card = card
        let text = ([card.prompt, "You should say:"] + card.bullets.map { "- \($0)" } + [card.closing]).joined(separator: "\n")
        _model = State(initialValue: SpeakingModel(itemId: card.id, title: "Parts 2 and 3 · \(card.topic)", questions: [text] + card.discussion))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch stage {
                case .card:
                    cueCard
                    Button("Start 1-minute preparation") {
                        prepEnds = Date().addingTimeInterval(60)
                        now = Date()
                        stage = .prep
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Text("Part 2: 1 minute to prepare, then speak for up to 2 minutes. Part 3 follows with discussion questions.")
                        .font(.footnote).foregroundStyle(Theme.soft).padding(.horizontal, 4)
                case .prep:
                    cueCard
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Preparation").font(.headline)
                            Spacer()
                            Text(TimeInterval(max(0, prepEnds.timeIntervalSince(now))).clock)
                                .font(.system(.title3, design: .rounded).monospacedDigit().weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        TextField("Notes (keywords only)", text: $notes, axis: .vertical)
                            .lineLimit(4...8)
                            .autocorrectionDisabled(true)
                            .padding(12)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .card()
                    Button("I'm ready to speak") { stage = .talk }.buttonStyle(SecondaryButtonStyle())
                case .talk:
                    cueCard
                    if !notes.isEmpty {
                        Text(notes).font(.subheadline).foregroundStyle(Theme.soft).card()
                    }
                    AnswerRecorderView(name: "\(card.id)-talk", limit: 120, take: take(0), autoStart: true, examinerLine: "Now, please start speaking.",
                                       onRecording: { model.isRecording = $0 })
                    if !model.isRecording {
                        if model.takes[0] != nil {
                            Button("Go to Part 3") { stage = .discussion }.buttonStyle(PrimaryButtonStyle())
                        } else {
                            Button("Skip to Part 3") { stage = .discussion }.buttonStyle(SecondaryButtonStyle())
                        }
                    }
                case .discussion:
                    Text("Part 3 · Question \(discussionIndex + 1) of \(card.discussion.count)").font(.subheadline).foregroundStyle(Theme.soft)
                    QuestionCard(text: card.discussion[discussionIndex])
                    AnswerRecorderView(name: "\(card.id)-p3-\(discussionIndex + 1)", limit: 75, take: take(discussionIndex + 1),
                                       onRecording: { model.isRecording = $0 })
                        .id(discussionIndex)
                    Text("Give a view, explain why, then compare or predict.")
                        .font(.footnote).foregroundStyle(Theme.soft).padding(.horizontal, 4)
                    Button(discussionIndex + 1 < card.discussion.count ? "Next question" : "Finish") {
                        SpeechPlayer.shared.stop()
                        if discussionIndex + 1 < card.discussion.count { discussionIndex += 1 } else { finish() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.isRecording)
                    .opacity(model.isRecording ? 0.5 : 1)
                case .summary:
                    SpeakingReview(logId: model.logId)
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(card.topic)
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(ticker) { t in
            now = t
            if stage == .prep && t >= prepEnds { stage = .talk }
        }
        .keepsScreenOn(stage == .prep)
        .onDisappear {
            SpeechPlayer.shared.stop()
            model.keepAnswers(progress)
        }
        .onAppear {
            if Screenshot.current == "speaking" { prepEnds = Date().addingTimeInterval(42); stage = .prep; notes = "first shift, car accident\nbreathe, follow the checklist" }
        }
    }

    private var cueCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Cue card").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                Spacer()
                Button { SpeechPlayer.shared.speakNow("\(card.prompt) You should say: \(card.bullets.joined(separator: ", ")), \(card.closing)", voice: "gb-f") } label: {
                    Image(systemName: "speaker.wave.2").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Hear the cue card")
            }
            Text(card.prompt).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Text("You should say:").font(.subheadline).foregroundStyle(Theme.soft)
            ForEach(card.bullets, id: \.self) { b in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle().fill(Color.accentColor).frame(width: 5, height: 5)
                    Text(b).font(.body)
                }
            }
            Text(card.closing).font(.body).fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func take(_ i: Int) -> Binding<Take?> {
        Binding(get: { model.takes[i] }, set: { model.takes[i] = $0 })
    }

    private func finish() {
        model.finish(progress)
        stage = .summary
    }
}

// MARK: - Shared pieces

struct QuestionCard: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Button { SpeechPlayer.shared.speakNow(text, voice: "gb-f") } label: {
                Label("Hear the question", systemImage: "speaker.wave.2")
            }
            .font(.subheadline.weight(.medium))
            .frame(minHeight: 44)
        }
        .card()
    }
}

final class Presence { var isVisible = false }

struct AnswerRecorderView: View {
    let name: String
    let limit: TimeInterval
    @Binding var take: Take?
    var autoStart = false
    var examinerLine: String? = nil
    /// The screen uses this to block "Next" while you are speaking.
    var onRecording: ((Bool) -> Void)? = nil

    @State private var recorder = Recorder()
    @State private var clip = ClipPlayer()
    @State private var denied = false
    @State private var errorText: String?
    /// The start can come late (after the examiner's line or the permission question), when this screen may be gone.
    @State private var screen = Presence()

    var body: some View {
        VStack(spacing: 14) {
            if recorder.isRecording {
                VStack(spacing: 10) {
                    Text("\(recorder.elapsed.clock) / \(limit.clock)")
                        .font(.system(.title2, design: .rounded).monospacedDigit().weight(.semibold))
                    ProgressView(value: min(1, recorder.elapsed / limit)).tint(Theme.bad)
                    Button { stop() } label: {
                        ZStack {
                            Circle().fill(Theme.bad).frame(width: 76, height: 76)
                            RoundedRectangle(cornerRadius: 6).fill(.white).frame(width: 26, height: 26)
                        }
                    }
                    .accessibilityLabel("Stop recording")
                    Text("Recording. Tap to stop.").font(.footnote).foregroundStyle(Theme.soft)
                }
            } else if let take {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Button { clip.toggle(take.url) } label: {
                            Label(clip.playingURL == take.url ? "Stop" : "Play my answer",
                                  systemImage: clip.playingURL == take.url ? "stop.fill" : "play.fill")
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        Spacer()
                        Text(TimeInterval(take.seconds).clock).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.soft)
                    }
                    Divider()
                    if let t = take.transcript {
                        Text(t.isEmpty ? "No speech was detected." : t)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Text(take.wordsPerMinute.map { "\($0) words a minute. \(SpeechMetrics.comment(wpm: $0))" } ?? "\(WordCount.count(t)) words")
                            .font(.footnote).foregroundStyle(Theme.soft)
                    } else if let e = take.error {
                        Text(e).font(.subheadline).foregroundStyle(Theme.soft)
                    } else {
                        HStack(spacing: 8) { ProgressView(); Text("Writing out what you said").font(.subheadline).foregroundStyle(Theme.soft) }
                    }
                    Button("Record again") { start() }
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
                .card()
            } else {
                Button { start() } label: {
                    VStack(spacing: 10) {
                        ZStack {
                            Circle().fill(Color.accentColor).frame(width: 76, height: 76)
                            Image(systemName: "mic.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(Theme.onAccent)
                        }
                        Text("Tap to answer, up to \(limitText)")
                            .font(.subheadline).foregroundStyle(Theme.soft)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Record your answer, up to \(limitText)")
            }
            if denied {
                VStack(spacing: 6) {
                    Text("Microphone access is off.").font(.subheadline.weight(.semibold))
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                }
            }
            if let errorText { Text(errorText).font(.footnote).foregroundStyle(Theme.bad) }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .onChange(of: recorder.isRecording) { _, value in onRecording?(value) }
        .keepsScreenOn(recorder.isRecording)
        .onAppear {
            screen.isVisible = true
            if autoStart && take == nil && !recorder.isRecording && Screenshot.current == nil {
                if let line = examinerLine {
                    SpeechPlayer.shared.speakNow(line, voice: "gb-f")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                        if take == nil && !recorder.isRecording { start() }
                    }
                } else {
                    start()
                }
            }
        }
        .onDisappear {
            screen.isVisible = false
            clip.stop()
            if recorder.isRecording { stop() }
        }
    }

    private var limitText: String {
        let total = Int(limit)
        if total < 60 { return "\(total) s" }
        return total % 60 == 0 ? "\(total / 60) min" : "\(total / 60) min \(total % 60) s"
    }

    private func start() {
        guard screen.isVisible else { return }
        errorText = nil
        clip.stop()
        Recorder.requestPermissions { granted in
            guard screen.isVisible else { return }
            guard granted else { denied = true; return }
            denied = false
            recorder.onAutoStop = { url in finished(url) }
            do {
                try recorder.start(name: name, limit: limit)
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func stop() {
        if let url = recorder.stop() { finished(url) }
    }

    private func finished(_ url: URL) {
        take = Take(url: url, seconds: Int(recorder.elapsed.rounded()))
    }
}

// MARK: - Review

/// Shown after speaking, and later from My recordings.
struct SpeakingReview: View {
    let logId: UUID?
    @Environment(ProgressStore.self) private var progress
    @State private var clip = ClipPlayer()
    @State private var bands: [String: Double] = [:]
    @State private var marking = FeedbackModel()

    private var log: SpeakingLog? { progress.data.speakingLogs.first { $0.id == logId } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let log {
                if let f = log.feedback { FeedbackResultView(feedback: f) }
                summary(log)
                SectionTitle(text: "Your answers")
                ForEach(Array(log.answers.enumerated()), id: \.offset) { _, a in answer(a) }
                SelfRating(criteria: Rubric.speaking, bands: $bands, saved: log.selfBands) { saveRating(log) }
                if log.answers.contains(where: { !($0.transcript ?? "").isEmpty }) {
                    MarkingCard(hasFeedback: log.feedback != nil,
                                jsonPrompt: FeedbackPrompt.speakingJSON(title: log.title, answers: log.answers),
                                copyPrompt: FeedbackPrompt.speaking(title: log.title, answers: log.answers),
                                criteria: Rubric.speaking.prefix(3).map(\.name),
                                model: marking) { feedback in
                        var updated = progress.data.speakingLogs.first { $0.id == log.id } ?? log
                        updated.feedback = feedback
                        progress.save(updated)
                        progress.setBand(id: log.id, skill: .speaking, itemId: log.itemId, title: log.title, band: feedback.overall, source: .ai)
                    }
                }
                BandLogger(skill: .speaking, itemId: log.itemId, title: log.title, id: log.id)
            } else {
                ContentUnavailableView("Nothing recorded", systemImage: "mic.slash", description: Text("Record at least one answer to review it."))
            }
        }
        .onAppear { if bands.isEmpty { bands = log?.selfBands ?? [:] } }
        .onDisappear { clip.stop() }
    }

    private func summary(_ log: SpeakingLog) -> some View {
        let seconds = log.answers.reduce(0) { $0 + $1.seconds }
        let spoken = log.answers.filter { $0.transcript != nil }
        let words = spoken.map { $0.transcript ?? "" }.joined(separator: " ")
        let wpm = SpeechMetrics.wordsPerMinute(transcript: words, seconds: spoken.reduce(0) { $0 + $1.seconds })
        return VStack(alignment: .leading, spacing: 12) {
            StatRow {
                StatPill(icon: "clock", value: TimeInterval(seconds).clock, label: "speaking time")
                StatPill(icon: "speedometer", value: wpm.map { "\($0)" } ?? "–", label: "words a minute")
                StatPill(icon: "ellipsis.bubble", value: spoken.isEmpty ? "–" : "\(SpeechMetrics.fillerCount(words))", label: "um and uh")
            }
            Text(wpm.map { SpeechMetrics.comment(wpm: $0) } ?? "Speed appears when the transcript is ready. It needs speech recognition, which you can allow in Settings.")
                .font(.footnote).foregroundStyle(Theme.soft)
        }
        .card()
    }

    private func answer(_ a: SpokenAnswer) -> some View {
        let url = a.file.map { Recorder.folder.appendingPathComponent($0) }
        let exists = url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        return VStack(alignment: .leading, spacing: 10) {
            Text(a.question).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Text(a.transcript.map { $0.isEmpty ? "No speech was detected." : $0 } ?? "No transcript")
                .font(.subheadline)
                .foregroundStyle((a.transcript ?? "").isEmpty ? Theme.soft : Color.primary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            HStack {
                if let url, exists {
                    Button { clip.toggle(url) } label: {
                        Label(clip.playingURL == url ? "Stop" : "Play", systemImage: clip.playingURL == url ? "stop.fill" : "play.fill")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                }
                Spacer()
                Text(TimeInterval(a.seconds).clock + (a.transcript.flatMap { SpeechMetrics.wordsPerMinute(transcript: $0, seconds: a.seconds) }.map { " · \($0) wpm" } ?? ""))
                    .font(.footnote).foregroundStyle(Theme.soft)
            }
        }
        .card()
    }

    private func saveRating(_ log: SpeakingLog) {
        var updated = log
        updated.selfBands = bands
        progress.save(updated)
        if log.feedback == nil, let band = updated.band {
            progress.setBand(id: log.id, skill: .speaking, itemId: log.itemId, title: log.title, band: band, source: .selfRated)
        }
    }
}

struct SpeakingLogView: View {
    let logId: UUID
    @Environment(ProgressStore.self) private var progress
    var body: some View {
        ScrollView { SpeakingReview(logId: logId).padding(16) }
            .screenBackground()
            .navigationTitle(progress.data.speakingLogs.first { $0.id == logId }?.title ?? "Recording")
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct SpeakingLogsView: View {
    @Environment(ProgressStore.self) private var progress
    var body: some View {
        let logs = progress.data.speakingLogs.sorted { $0.date > $1.date }
        ScrollView {
            VStack(spacing: 16) {
                if logs.isEmpty {
                    ContentUnavailableView("No recordings yet", systemImage: "waveform", description: Text("Your answers are kept here so you can hear yourself improve."))
                } else {
                    CardList(data: logs) { log in
                        NavRow(route: .speakingLog(log.id), icon: "waveform", title: log.title,
                               subtitle: "\(log.date.formatted(date: .abbreviated, time: .shortened)) · \(TimeInterval(log.answers.reduce(0) { $0 + $1.seconds }).clock)",
                               trailing: log.band.map { Bands.format($0) })
                    }
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("My recordings")
        .navigationBarTitleDisplayMode(.inline)
    }
}
