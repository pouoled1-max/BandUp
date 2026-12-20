import SwiftUI
import Combine
import UIKit

/// One recorded answer.
struct Take: Equatable {
    var url: URL
    var seconds: Int
    var transcript: String?
    var error: String?
}

// MARK: - Part 1

struct SpeakingPart1View: View {
    let topic: SpeakingTopic
    @Environment(ProgressStore.self) private var progress
    @State private var index = 0
    @State private var takes: [Int: Take] = [:]
    @State private var showSummary = false
    @State private var startedAt = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if showSummary {
                    SpeakingSummary(title: "IELTS Speaking Part 1 (topic: \(topic.topic))",
                                    itemId: topic.id,
                                    items: topic.questions.enumerated().map { i, q in (q, takes[i]) })
                } else {
                    HStack {
                        Text("Question \(index + 1) of \(topic.questions.count)").font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                        Tag(text: topic.topic)
                    }
                    QuestionCard(text: topic.questions[index])
                    AnswerRecorderView(name: "\(topic.id)-q\(index + 1)", limit: 45, take: binding(for: index))
                        .id(index)
                    Text("Aim for 2–3 sentences: answer, reason, example.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
                    Button(index + 1 < topic.questions.count ? "Next question" : "Finish") {
                        SpeechPlayer.shared.stop()
                        if index + 1 < topic.questions.count { index += 1 } else { finish() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(16)
        }
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("Part 1 · \(topic.topic)")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { SpeechPlayer.shared.stop() }
    }

    private func binding(for i: Int) -> Binding<Take?> {
        Binding(get: { takes[i] }, set: { takes[i] = $0 })
    }

    private func finish() {
        progress.addTime(Int(Date().timeIntervalSince(startedAt)))
        progress.markUsed(topic.id)
        progress.complete(.speaking)
        showSummary = true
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
    @State private var talk: Take?
    @State private var discussionIndex = 0
    @State private var discussion: [Int: Take] = [:]
    @State private var startedAt = Date()

    private let ticker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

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
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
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
                        Text(notes).font(.subheadline).foregroundStyle(.secondary).card()
                    }
                    AnswerRecorderView(name: "\(card.id)-talk", limit: 120, take: $talk, autoStart: true, examinerLine: "Now, please start speaking.")
                    if talk != nil {
                        Button("Go to Part 3") { stage = .discussion }.buttonStyle(PrimaryButtonStyle())
                    }
                case .discussion:
                    HStack {
                        Text("Part 3 · Question \(discussionIndex + 1) of \(card.discussion.count)").font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                    }
                    QuestionCard(text: card.discussion[discussionIndex])
                    AnswerRecorderView(name: "\(card.id)-p3-\(discussionIndex + 1)", limit: 75, take: discussionBinding(discussionIndex))
                        .id(discussionIndex)
                    Text("Give a view, explain why, then compare or predict.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
                    Button(discussionIndex + 1 < card.discussion.count ? "Next question" : "Finish") {
                        SpeechPlayer.shared.stop()
                        if discussionIndex + 1 < card.discussion.count { discussionIndex += 1 } else { finish() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                case .summary:
                    SpeakingSummary(title: "IELTS Speaking Part 2 (cue card: \(card.prompt)) and Part 3",
                                    itemId: card.id,
                                    items: [(cardText, talk)] + card.discussion.enumerated().map { i, q in (q, discussion[i]) })
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("Part 2 · \(card.topic)")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(ticker) { t in
            now = t
            if stage == .prep && t >= prepEnds { stage = .talk }
        }
        .onDisappear { SpeechPlayer.shared.stop() }
        .onAppear {
            if Screenshot.current == "speaking" { prepEnds = Date().addingTimeInterval(42); stage = .prep; notes = "garden — grandfather — weekends\nquiet, shade, lemon tree" }
        }
    }

    private var cardText: String {
        ([card.prompt, "You should say:"] + card.bullets.map { "– \($0)" } + [card.closing]).joined(separator: "\n")
    }

    private var cueCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Cue card").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                Spacer()
                Button { SpeechPlayer.shared.speakNow(card.prompt + ". " + card.closing, voice: "gb-f") } label: {
                    Image(systemName: "speaker.wave.2")
                }
            }
            Text(card.prompt).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Text("You should say:").font(.subheadline).foregroundStyle(.secondary)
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

    private func discussionBinding(_ i: Int) -> Binding<Take?> {
        Binding(get: { discussion[i] }, set: { discussion[i] = $0 })
    }

    private func finish() {
        progress.addTime(Int(Date().timeIntervalSince(startedAt)))
        progress.markUsed(card.id)
        progress.complete(.speaking)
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
        }
        .card()
    }
}

struct AnswerRecorderView: View {
    let name: String
    let limit: TimeInterval
    @Binding var take: Take?
    var autoStart = false
    var examinerLine: String? = nil

    @State private var recorder = Recorder()
    @State private var clip = ClipPlayer()
    @State private var transcriber = Transcriber()
    @State private var denied = false
    @State private var errorText: String?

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
                    Text("Recording… tap to stop").font(.footnote).foregroundStyle(.secondary)
                }
            } else if let take {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Button { clip.toggle(take.url) } label: {
                            Label(clip.playingURL == take.url ? "Stop" : "Play my answer",
                                  systemImage: clip.playingURL == take.url ? "stop.fill" : "play.fill")
                        }
                        .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(take.seconds) s").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Divider()
                    if let t = take.transcript {
                        Text(t.isEmpty ? "No speech was detected." : t)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Text("\(t.split(separator: " ").count) words").font(.caption).foregroundStyle(.secondary)
                    } else if let e = take.error {
                        Text(e).font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 8) { ProgressView(); Text("Writing out what you said…").font(.subheadline).foregroundStyle(.secondary) }
                    }
                    Button("Record again") { self.take = nil; start() }
                        .font(.subheadline)
                }
                .card()
            } else {
                Button { start() } label: {
                    VStack(spacing: 10) {
                        ZStack {
                            Circle().fill(Color.accentColor).frame(width: 76, height: 76)
                            Image(systemName: "mic.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(Theme.onAccent)
                        }
                        Text("Tap to answer · up to \(limitText)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
            if denied {
                VStack(spacing: 6) {
                    Text("Microphone access is off.").font(.subheadline.weight(.semibold))
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .font(.subheadline)
                }
            }
            if let errorText { Text(errorText).font(.footnote).foregroundStyle(Theme.bad) }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .onAppear {
            if autoStart && take == nil && !recorder.isRecording && Screenshot.current == nil {
                if let line = examinerLine {
                    SpeechPlayer.shared.speakNow(line, voice: "gb-f")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { start() }
                } else {
                    start()
                }
            }
        }
        .onDisappear {
            clip.stop()
            transcriber.cancel()
            if recorder.isRecording { stop() }
        }
    }

    private var limitText: String {
        let total = Int(limit)
        if total < 60 { return "\(total) s" }
        return total % 60 == 0 ? "\(total / 60) min" : "\(total / 60) min \(total % 60) s"
    }

    private func start() {
        errorText = nil
        clip.stop()
        Recorder.requestPermissions { granted in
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
        transcriber.transcribe(url) { result in
            guard take?.url == url else { return }
            switch result {
            case .success(let text): take?.transcript = text
            case .failure(let error): take?.error = "Couldn't write out the answer: \(error.localizedDescription)"
            }
        }
    }
}

struct SpeakingSummary: View {
    let title: String
    let itemId: String
    let items: [(String, Take?)]
    @Environment(ProgressStore.self) private var progress
    @State private var copied = false
    @State private var band = 6.5
    @State private var logged = false

    private var prompt: String {
        FeedbackPrompt.speaking(title: title, items: items.map { (question: $0.0, answer: $0.1?.transcript ?? "", seconds: $0.1?.seconds ?? 0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Get feedback from Claude").font(.headline)
                Text("Copies the questions and what you said. Paste it in Claude for a band estimate and corrections.")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = prompt
                        copied = true
                    } label: { Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(PrimaryButtonStyle())
                    ShareLink(item: prompt) { Label("Share", systemImage: "square.and.arrow.up") }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .card()

            BandLogger(title: "Log the band you got", band: $band, logged: logged) {
                progress.logBand(skill: .speaking, itemId: itemId, title: title, band: band)
                logged = true
            }

            Text("Your answers").font(.title3.weight(.semibold)).padding(.horizontal, 4)
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.0).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Text(item.1?.transcript ?? "Not answered")
                        .font(.subheadline)
                        .foregroundStyle(item.1?.transcript == nil ? Color.secondary : Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .card()
            }
        }
    }
}
