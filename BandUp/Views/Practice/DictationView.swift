import SwiftUI

/// Hear one sentence, type it, see every word you missed. Trains spelling and catching details.
struct DictationView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    private var player: SpeechPlayer { SpeechPlayer.shared }

    @State private var lines: [DictationLine] = []
    @State private var index = 0
    @State private var typed = ""
    @State private var checked = false
    @State private var scores: [Double] = []
    @State private var startedAt = Date()
    @State private var slow = false
    @FocusState private var focused: Bool

    private var line: DictationLine? { lines.indices.contains(index) ? lines[index] : nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let line {
                    HStack {
                        Text("Sentence \(index + 1) of \(lines.count)").font(.subheadline).foregroundStyle(Theme.soft)
                        Spacer()
                        if !scores.isEmpty {
                            Text("Average \(Int((scores.reduce(0, +) / Double(scores.count)) * 100))%")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    VStack(spacing: 14) {
                        Button { play(line) } label: {
                            Label(checked ? "Play again" : "Play sentence", systemImage: "speaker.wave.2.fill")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        Toggle("Slower", isOn: $slow).font(.subheadline)
                        TextField("Type exactly what you hear", text: $typed, axis: .vertical)
                            .lineLimit(2...5)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .focused($focused)
                            .disabled(checked)
                            .padding(12)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .card()

                    if scores.count < 5, progress.today.plan.contains(where: { $0.kind == .dictation && !progress.isDone($0) }) {
                        Text("Check five sentences to finish this step in your plan.")
                            .font(.footnote).foregroundStyle(Theme.soft).padding(.horizontal, 4)
                    }

                    if checked {
                        let result = Self.compare(typed: typed, target: line.line.text)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("\(Int(result.score * 100))% of words correct").font(.headline)
                                .foregroundStyle(result.score == 1 ? Theme.good : .primary)
                            Text(result.marked).font(.body).fixedSize(horizontal: false, vertical: true)
                            Text("Bold red words were missed or misspelled.").font(.caption).foregroundStyle(Theme.soft)
                        }
                        .card()
                        Button(index + 1 < lines.count ? "Next sentence" : "Start a new set") { next() }
                            .buttonStyle(PrimaryButtonStyle())
                    } else {
                        Button("Check") {
                            focused = false
                            checked = true
                            scores.append(Self.compare(typed: typed, target: line.line.text).score)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } else {
                    ContentUnavailableView("No sentences yet", systemImage: "keyboard")
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("Dictation")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if lines.isEmpty { newSet() }
        }
        .onDisappear {
            player.stop()
            progress.addTime(Int(Date().timeIntervalSince(startedAt)))
            if scores.count >= 5 { progress.complete(.dictation) }
        }
    }

    private func newSet() {
        lines = Array(content.dictationLines.shuffled().prefix(10))
        index = 0
        typed = ""
        checked = false
    }

    private func next() {
        if index + 1 < lines.count {
            index += 1
            typed = ""
            checked = false
            if let line { play(line) }
        } else {
            newSet()
        }
    }

    private func play(_ line: DictationLine) {
        player.rate = slow ? 0.8 : 1.0
        player.load([SpeechSegment(text: line.line.text, voice: line.line.voice, pause: 0, label: "Dictation")], title: "Dictation")
        player.play()
    }

    // MARK: Word comparison (longest common subsequence)

    struct Comparison {
        let score: Double
        let marked: AttributedString
    }

    static func words(_ s: String) -> [String] {
        s.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }
    }

    static func compare(typed: String, target: String) -> Comparison {
        let a = words(typed)
        let displayWords = target.split(separator: " ").map(String.init)
        let b = displayWords.map { words($0).joined() }
        let n = a.count, m = b.count
        var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        if n > 0 && m > 0 {
            for i in 1...n {
                for j in 1...m {
                    dp[i][j] = a[i - 1] == b[j - 1] ? dp[i - 1][j - 1] + 1 : max(dp[i - 1][j], dp[i][j - 1])
                }
            }
        }
        var matched = Set<Int>()
        var i = n, j = m
        while i > 0 && j > 0 {
            if a[i - 1] == b[j - 1] { matched.insert(j - 1); i -= 1; j -= 1 }
            else if dp[i - 1][j] >= dp[i][j - 1] { i -= 1 }
            else { j -= 1 }
        }
        var out = AttributedString()
        for (k, w) in displayWords.enumerated() {
            var piece = AttributedString(w + (k == displayWords.count - 1 ? "" : " "))
            piece.foregroundColor = matched.contains(k) ? Theme.good : Theme.bad
            if !matched.contains(k) { piece.font = .body.weight(.semibold) }
            out.append(piece)
        }
        let score = m == 0 ? 0 : Double(matched.count) / Double(m)
        return Comparison(score: score, marked: out)
    }
}
