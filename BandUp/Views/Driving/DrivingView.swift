import SwiftUI

enum DrivingMix: String, CaseIterable, Identifiable {
    case mixed, listening, words, speaking
    var id: String { rawValue }
    var title: String {
        switch self {
        case .mixed: return "Mixed"
        case .listening: return "Listening"
        case .words: return "Words"
        case .speaking: return "Speaking"
        }
    }
    var icon: String {
        switch self {
        case .mixed: return "shuffle"
        case .listening: return "headphones"
        case .words: return "rectangle.stack"
        case .speaking: return "mic"
        }
    }
}

/// Audio-only practice. Everything is set before driving; big controls; works with the screen locked.
struct DrivingView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    private var player: SpeechPlayer { SpeechPlayer.shared }

    @State private var mix: DrivingMix = .mixed
    @State private var round = 0
    @State private var loadedMix: DrivingMix?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    finishSession()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .accessibilityLabel("Close driving mode")
                Spacer()
                Text("Driving mode").font(.headline)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            HStack(spacing: 8) {
                ForEach(DrivingMix.allCases) { m in
                    Button {
                        mix = m
                        prepare(autoplay: player.isPlaying)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: m.icon).font(.system(size: 18, weight: .semibold))
                            Text(m.title).font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .foregroundStyle(mix == m ? Theme.onAccent : Color.primary)
                        .background(mix == m ? Color.accentColor : Color.primary.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)

            Spacer()

            VStack(spacing: 10) {
                Text(player.current?.label ?? "Ready")
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(statusText)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                ProgressView(value: player.progress)
                    .tint(.accentColor)
                    .padding(.horizontal, 40)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 24)

            Spacer()

            HStack(spacing: 40) {
                Button { player.previous() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 34, weight: .semibold)).frame(width: 80, height: 80)
                }
                .accessibilityLabel("Previous")
                Button {
                    if player.segments.isEmpty || loadedMix != mix { prepare(autoplay: true) } else { player.toggle() }
                } label: {
                    ZStack {
                        Circle().fill(Color.accentColor).frame(width: 132, height: 132)
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 52, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .offset(x: player.isPlaying ? 0 : 4)
                    }
                }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 34, weight: .semibold)).frame(width: 80, height: 80)
                }
                .accessibilityLabel("Next")
            }
            .foregroundStyle(.primary)

            Spacer()

            Text("Set it up before you drive. Keeps playing with the screen locked, through CarPlay or Bluetooth, and the steering-wheel buttons skip.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.bottom, 16)
        }
        .screenBackground()
        .onAppear {
            if Screenshot.current == "driving" { prepare(autoplay: false) }
        }
    }

    private var statusText: String {
        switch player.state {
        case .idle: return "\(mix.title) · about 20 minutes"
        case .playing: return "Playing"
        case .paused: return "Paused"
        case .finished: return "Finished · tap play for another round"
        }
    }

    private func prepare(autoplay: Bool) {
        progress.addTime(player.takePlayedSeconds())
        let segments = DrivingPlaylist.build(mix, round: round, content: content, progress: progress)
        round += 1
        loadedMix = mix
        player.rate = 1.0
        player.load(segments, title: "BandUp · \(mix.title)")
        player.onFinish = { progress.addTime(player.takePlayedSeconds()) }
        if autoplay { player.play() }
    }

    private func finishSession() {
        progress.addTime(player.takePlayedSeconds())
        player.stop()
    }
}

enum DrivingPlaylist {
    static func build(_ mix: DrivingMix, round: Int, content: ContentStore, progress: ProgressStore) -> [SpeechSegment] {
        let parts = content.listening
        let part = parts.isEmpty ? nil : parts[(round * 2) % parts.count]
        let part2 = parts.count > 1 ? parts[(round * 2 + 1) % parts.count] : nil
        let topics = content.speaking.part1
        let topic = topics.isEmpty ? nil : topics[round % topics.count]

        switch mix {
        case .listening:
            return parts.flatMap { listening($0) }
        case .words:
            return words(content: content, progress: progress, count: 25, round: round)
        case .speaking:
            let pick = topics.isEmpty ? [] : (0..<3).map { topics[(round * 3 + $0) % topics.count] }
            return pick.flatMap { speaking($0) } + cueCard(content: content, round: round)
        case .mixed:
            var out: [SpeechSegment] = []
            if let part { out += listening(part) }
            out += words(content: content, progress: progress, count: 8, round: round)
            if let topic { out += speaking(topic) }
            if let part2 { out += listening(part2) }
            return out
        }
    }

    private static func spoken(_ prompt: String) -> String {
        prompt.replacingOccurrences(of: #"_{2,}"#, with: " blank ", options: .regularExpression)
    }

    static func listening(_ part: ListeningPart) -> [SpeechSegment] {
        let section = "Listening · Part \(part.part)"
        var out = [SpeechSegment(text: "Listening, part \(part.part). \(part.title). \(part.context)", voice: "narrator", pause: 1.0, label: section)]
        for line in part.lines where !line.isNarrator {
            out.append(SpeechSegment(text: line.text, voice: line.voice, pause: 0.35, label: section))
        }
        let checks = part.groups.filter { $0.style == .text }.flatMap(\.questions)
        if !checks.isEmpty {
            out.append(SpeechSegment(text: "Quick check. Say each answer out loud before you hear it.", voice: "narrator", pause: 1.0, label: "Quick check"))
            for q in checks {
                out.append(SpeechSegment(text: "Question \(q.number). \(spoken(q.prompt))", voice: "narrator", pause: 5.0, label: "Quick check · Q\(q.number)"))
                out.append(SpeechSegment(text: "Answer: \(q.answers.first ?? "")", voice: "gb-f", pause: 1.2, label: "Quick check · Q\(q.number)"))
            }
        }
        return out
    }

    static func words(content: ContentStore, progress: ProgressStore, count: Int, round: Int) -> [SpeechSegment] {
        // Words already being learned first (most recently reviewed), then upcoming new ones.
        let learning = progress.data.cards
            .filter { $0.value.box >= 1 }
            .sorted { $0.value.due < $1.value.due }
            .compactMap { id, _ in content.vocab.first { $0.id == id } }
        let fresh = content.vocab.filter { progress.data.cards[$0.id] == nil }
        var pool = Array((learning + fresh).prefix(max(count * 3, count)))
        if pool.isEmpty { return [] }
        let start = (round * count) % pool.count
        pool = Array(pool[start...] + pool[..<start]).prefix(count).map { $0 }
        var out = [SpeechSegment(text: "Words. Try to say the meaning before you hear it.", voice: "narrator", pause: 0.8, label: "Words")]
        for (i, w) in pool.enumerated() {
            let voice = i % 2 == 0 ? "gb-f" : "au-m"
            out.append(SpeechSegment(text: w.word + ".", voice: voice, pause: 2.5, label: "Words · \(w.word)"))
            out.append(SpeechSegment(text: "\(w.pos). \(w.definition).", voice: voice, pause: 0.5, label: "Words · \(w.word)"))
            out.append(SpeechSegment(text: "For example: \(w.example)", voice: voice, pause: 1.6, label: "Words · \(w.word)"))
        }
        return out
    }

    static func speaking(_ topic: SpeakingTopic) -> [SpeechSegment] {
        var out = [SpeechSegment(text: "Speaking practice. Let's talk about \(topic.topic). Answer each question out loud, in two or three sentences.",
                                 voice: "gb-f", pause: 1.0, label: "Speaking · \(topic.topic)")]
        for q in topic.questions {
            out.append(SpeechSegment(text: q, voice: "gb-f", pause: 16.0, label: "Speaking · your turn"))
        }
        return out
    }

    static func cueCard(content: ContentStore, round: Int) -> [SpeechSegment] {
        let cards = content.speaking.part2
        guard !cards.isEmpty else { return [] }
        let c = cards[round % cards.count]
        let bullets = c.bullets.joined(separator: ", ")
        return [
            SpeechSegment(text: "Part two. \(c.prompt). You should say: \(bullets). \(c.closing). You have one minute to think.",
                          voice: "gb-f", pause: 60, label: "Part 2 · prepare"),
            SpeechSegment(text: "Now please start speaking. You have up to two minutes.", voice: "gb-f", pause: 110, label: "Part 2 · your turn"),
            SpeechSegment(text: "Thank you.", voice: "gb-f", pause: 0.5, label: "Part 2")
        ]
    }
}
