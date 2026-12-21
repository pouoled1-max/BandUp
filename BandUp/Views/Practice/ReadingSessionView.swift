import SwiftUI
import UIKit
import Combine

struct ReadingSessionView: View {
    let passage: ReadingPassage
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss

    enum Phase { case intro, running, results(Attempt) }
    @State private var phase: Phase = .intro
    @State private var sheet = AnswerSheet(mode: .practice)
    @State private var pane = 0
    @State private var startedAt = Date()
    @State private var now = Date()
    @State private var confirmSubmit = false
    @State private var confirmQuit = false
    @State private var picked: PickedWord?
    @State private var passageText = NSAttributedString()
    @Environment(\.dynamicTypeSize) private var typeSize

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var limit: TimeInterval { TimeInterval(passage.minutes * 60) }
    private var elapsed: TimeInterval { now.timeIntervalSince(startedAt) }

    var body: some View {
        Group {
            switch phase {
            case .intro: intro
            case .running: running
            case .results(let attempt):
                ScrollView {
                    VStack(spacing: 16) {
                        ResultsView(set: passage, attempt: attempt)
                        EvidenceView(title: "Passage", groups: passage.groups, answers: attempt.answers) {
                            PassageRenderer.render(passage, highlights: [])
                        }
                        Button("Done") { dismiss() }.buttonStyle(PrimaryButtonStyle())
                    }
                    .padding(16)
                }
                .screenBackground()
            }
        }
        .navigationTitle(isRunning ? "" : passage.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .navigationBarBackButtonHidden(isRunning)
        .toolbar { toolbar }
        .onReceive(ticker) { t in
            guard isRunning else { return }
            now = t
            if sheet.mode == .test && elapsed >= limit && !sheet.submitted { submit() }
        }
        .confirmationDialog("Submit now?", isPresented: $confirmSubmit, titleVisibility: .visible) {
            Button("Submit") { submit() }
            Button("Keep working", role: .cancel) {}
        } message: {
            Text(sheet.emptyText(passage))
        }
        .confirmationDialog("Leave this passage?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Leave without saving", role: .destructive) { dismiss() }
            Button("Stay", role: .cancel) {}
        }
        .sheet(item: $picked) { WordSheet(picked: $0, hideMeaning: sheet.mode == .test && isRunning) }
        .keepsScreenOn(isRunning)
        .onChange(of: pane) { _, _ in Keyboard.hide() }
        .onChange(of: typeSize) { _, _ in renderPassage() }
        .onAppear(perform: screenshotSetup)
    }

    private var isRunning: Bool { if case .running = phase { return true } else { return false } }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isRunning {
            ToolbarItem(placement: .topBarLeading) {
                Button("Quit") { confirmQuit = true }
            }
            ToolbarItem(placement: .principal) {
                if sheet.mode == .test {
                    Text(max(0, limit - elapsed).clock)
                        .font(.system(.headline, design: .rounded).monospacedDigit())
                        .foregroundStyle(limit - elapsed < 120 ? Theme.bad : .primary)
                        .accessibilityLabel("Time left")
                        .accessibilityValue(max(0, limit - elapsed).clock)
                } else {
                    Text("Practice").font(.headline)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Clear my highlights", systemImage: "eraser", role: .destructive) {
                        progress.clearHighlights(passage.id)
                        renderPassage()
                    }
                    .disabled(progress.highlights(passage.id).isEmpty)
                } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityLabel("Options")
            }
        }
    }

    // MARK: Intro

    private var intro: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("TEST \(passage.test ?? 1) · \(passage.topic.uppercased())").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                    Text(passage.title).font(.title2.weight(.bold))
                    if let s = passage.subtitle { Text(s).foregroundStyle(Theme.soft) }
                    Text("\(passage.questions.count) questions · \(passage.minutes) min")
                        .font(.subheadline).foregroundStyle(Theme.soft)
                    FlowTags(tags: passage.groups.map(\.kind))
                }
                .card()
                ModePicker { mode in start(mode) }
                if let last = progress.attempts(for: passage.id).first {
                    Text("Last time: \(last.correct)/\(last.total) · \(last.date.formatted(date: .abbreviated, time: .omitted))")
                        .font(.footnote).foregroundStyle(Theme.soft).padding(.horizontal, 4)
                }
                Text("Tap a word in the passage to save it to your Words. Press and hold to select and highlight.")
                    .font(.footnote).foregroundStyle(Theme.soft).padding(.horizontal, 4)
            }
            .padding(16)
        }
        .screenBackground()
    }

    private func start(_ mode: PracticeMode) {
        sheet = AnswerSheet(mode: mode)
        startedAt = Date()
        now = Date()
        pane = 0
        renderPassage()
        phase = .running
    }

    /// Built once and kept: the clock redraws this screen every second.
    private func renderPassage() {
        passageText = PassageRenderer.render(passage, highlights: progress.highlights(passage.id))
    }

    // MARK: Running

    private var running: some View {
        VStack(spacing: 0) {
            Picker("View", selection: $pane) {
                Text("Passage").tag(0)
                Text("Questions \(sheet.answeredCount(passage))/\(passage.questions.count)").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            ZStack {
                WordTextView(text: passageText,
                             scrolls: true,
                             onHighlight: { progress.addHighlight($0, passageId: passage.id); renderPassage() },
                             onTapWord: { picked = $0 })
                .opacity(pane == 0 ? 1 : 0)
                .allowsHitTesting(pane == 0)
                .accessibilityHidden(pane != 0)

                ScrollView {
                    VStack(spacing: 14) {
                        ForEach(passage.groups) { QuestionGroupView(group: $0, sheet: sheet) }
                        Button(sheet.mode == .test ? "Submit answers" : "Finish") {
                            if sheet.answeredCount(passage) < passage.questions.count {
                                confirmSubmit = true
                            } else {
                                submit()
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .padding(.top, 6)
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .opacity(pane == 1 ? 1 : 0)
                .allowsHitTesting(pane == 1)
                .accessibilityHidden(pane != 1)
            }
        }
        .screenBackground()
    }

    private func submit() {
        guard !sheet.submitted else { return }
        sheet.submitted = true
        confirmSubmit = false
        confirmQuit = false
        Keyboard.hide()
        let seconds = Int(Date().timeIntervalSince(startedAt))
        let attempt = progress.recordAttempt(set: passage, skill: .reading, mode: sheet.mode, answers: sheet.answers, seconds: seconds)
        phase = .results(attempt)
    }

    private func screenshotSetup() {
        guard let shot = Screenshot.current, case .intro = phase else { return }
        if shot == "reading" || shot == "reading-word" {
            start(.practice)
            if shot == "reading-word" {
                picked = PickedWord(word: "evaporation", sentence: "Because the water travels under the surface, very little of it is lost to evaporation, even in the hottest months.")
            }
        } else if shot == "reading-review" {
            start(.test)
            for (i, q) in passage.questions.enumerated() where i % 4 != 1 {
                sheet.answers[q.id] = q.answers.first ?? ""
            }
            submit()
        }
    }
}

/// Two big buttons: Practice or Test.
struct ModePicker: View {
    let onPick: (PracticeMode) -> Void
    var body: some View {
        VStack(spacing: 10) {
            ForEach(PracticeMode.allCases) { mode in
                Button { onPick(mode) } label: {
                    HStack(spacing: 14) {
                        IconBadge(systemName: mode == .practice ? "lightbulb" : "stopwatch")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mode.title).font(.headline)
                            Text(mode.detail).font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary).accessibilityHidden(true)
                    }
                    .foregroundStyle(.primary)
                    .card()
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Small labels that wrap onto new lines.
struct FlowTags: View {
    let tags: [String]
    var body: some View {
        var seen = Set<String>()
        let unique = tags.filter { seen.insert($0).inserted }
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(unique, id: \.self) { Tag(text: $0) }
        }
        .padding(.top, 2)
    }
}

enum PassageRenderer {
    static func render(_ p: ReadingPassage, highlights: [NSRange]) -> NSAttributedString {
        let accent = UIColor(named: "AccentColor") ?? .systemTeal
        let descriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body)
        let body = UIFont(descriptor: descriptor.withDesign(.serif) ?? descriptor, size: 0)
        let titleFont = UIFont.preferredFont(forTextStyle: .title2).withWeight(.bold)
        let labelFont = UIFont.preferredFont(forTextStyle: .body).withWeight(.bold)
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 5
        para.paragraphSpacing = 14

        let out = NSMutableAttributedString()
        out.append(NSAttributedString(string: p.title + "\n", attributes: [.font: titleFont, .foregroundColor: UIColor.label, .paragraphStyle: para]))
        if let sub = p.subtitle {
            out.append(NSAttributedString(string: sub + "\n", attributes: [
                .font: UIFont.preferredFont(forTextStyle: .subheadline), .foregroundColor: UIColor(Theme.soft), .paragraphStyle: para]))
        }
        for (i, paragraph) in p.paragraphs.enumerated() {
            if let label = paragraph.label {
                out.append(NSAttributedString(string: label + "  ", attributes: [.font: labelFont, .foregroundColor: accent, .paragraphStyle: para]))
            }
            let end = i == p.paragraphs.count - 1 ? "" : "\n"
            out.append(NSAttributedString(string: paragraph.text + end, attributes: [.font: body, .foregroundColor: UIColor.label, .paragraphStyle: para]))
        }
        for r in highlights where r.location >= 0 && r.location + r.length <= out.length {
            out.addAttribute(.backgroundColor, value: UIColor.systemYellow.withAlphaComponent(0.35), range: r)
        }
        return out
    }
}

extension AnswerSheet {
    func emptyText(_ set: QuestionSet) -> String {
        let empty = set.questions.count - answeredCount(set)
        return empty == 1 ? "1 question is still empty." : "\(empty) questions are still empty."
    }
}
