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
    @State private var addedWord: String?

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
                    ResultsView(set: passage, attempt: attempt) { dismiss() }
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
            Text("\(passage.questions.count - sheet.answeredCount(passage)) questions are still empty.")
        }
        .confirmationDialog("Leave this passage?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Leave without saving", role: .destructive) { dismiss() }
            Button("Stay", role: .cancel) {}
        }
        .overlay(alignment: .bottom) {
            if let word = addedWord {
                Text("“\(word)” added to Words")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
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
                Text(sheet.mode == .test ? max(0, limit - elapsed).clock : elapsed.clock)
                    .font(.system(.headline, design: .rounded).monospacedDigit())
                    .foregroundStyle(sheet.mode == .test && limit - elapsed < 120 ? Theme.bad : .primary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Clear my highlights", systemImage: "eraser") { progress.clearHighlights(passage.id) }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
    }

    // MARK: Intro

    private var intro: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(passage.topic.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                    Text(passage.title).font(.title2.weight(.bold))
                    if let s = passage.subtitle { Text(s).foregroundStyle(.secondary) }
                    Text("\(passage.questions.count) questions · \(passage.minutes) min")
                        .font(.subheadline).foregroundStyle(.secondary)
                    HStack {
                        ForEach(Array(Set(passage.groups.map(\.kind))).sorted(), id: \.self) { Tag(text: $0) }
                    }
                }
                .card()
                ModePicker { mode in start(mode) }
                if let last = progress.attempts(for: passage.id).first {
                    Text("Last time: \(last.correct)/\(last.total) · \(last.date.formatted(date: .abbreviated, time: .omitted))")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
                }
                Text("Tip: select any word in the passage to look it up, highlight it, or add it to your Words.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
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
        phase = .running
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
                PassageTextView(
                    passage: passage,
                    highlights: progress.highlights(passage.id),
                    evidence: [],
                    onHighlight: { progress.addHighlight($0, passageId: passage.id) },
                    onAddWord: { word, context in
                        progress.addCustomWord(word, context: context)
                        withAnimation { addedWord = word }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { addedWord = nil } }
                    }
                )
                .opacity(pane == 0 ? 1 : 0)
                .allowsHitTesting(pane == 0)

                ScrollView {
                    VStack(spacing: 14) {
                        ForEach(passage.groups) { QuestionGroupView(group: $0, sheet: sheet) }
                        Button(sheet.mode == .test ? "Submit answers" : "Finish") {
                            if sheet.mode == .test && sheet.answeredCount(passage) < passage.questions.count {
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
            }
        }
        .screenBackground()
    }

    private func submit() {
        guard !sheet.submitted else { return }
        sheet.submitted = true
        let seconds = Int(Date().timeIntervalSince(startedAt))
        let attempt = progress.recordAttempt(set: passage, skill: .reading, mode: sheet.mode, answers: sheet.answers, seconds: seconds)
        phase = .results(attempt)
    }

    private func screenshotSetup() {
        guard let shot = Screenshot.current else { return }
        if shot == "reading" {
            start(.practice)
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
                            Text(mode.detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .foregroundStyle(.primary)
                    .card()
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Passage text (UIKit for selection, Look Up, highlights)

struct PassageTextView: UIViewRepresentable {
    let passage: ReadingPassage
    let highlights: [NSRange]
    let evidence: [String]
    var onHighlight: (NSRange) -> Void
    var onAddWord: (String, String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.backgroundColor = .clear
        tv.textContainerInset = UIEdgeInsets(top: 12, left: 14, bottom: 60, right: 14)
        tv.delegate = context.coordinator
        tv.attributedText = Self.render(passage, highlights: highlights, evidence: evidence)
        context.coordinator.signature = signature
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self
        guard context.coordinator.signature != signature else { return }
        context.coordinator.signature = signature
        let offset = tv.contentOffset
        tv.attributedText = Self.render(passage, highlights: highlights, evidence: evidence)
        tv.selectedRange = NSRange(location: 0, length: 0)
        tv.layoutIfNeeded()
        tv.setContentOffset(offset, animated: false)
    }

    private var signature: String {
        passage.id + highlights.map { "\($0.location):\($0.length)" }.joined(separator: ",") + evidence.joined()
    }

    static func render(_ p: ReadingPassage, highlights: [NSRange], evidence: [String]) -> NSAttributedString {
        let accent = UIColor(named: "AccentColor") ?? .systemTeal
        let bodyDescriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif)
            ?? UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body)
        let body = UIFont(descriptor: bodyDescriptor, size: 0)
        let titleFont = UIFont.preferredFont(forTextStyle: .title2).withWeight(.bold)
        let labelFont = UIFont.preferredFont(forTextStyle: .body).withWeight(.bold)

        let para = NSMutableParagraphStyle()
        para.lineSpacing = 5
        para.paragraphSpacing = 14

        let out = NSMutableAttributedString()
        out.append(NSAttributedString(string: p.title + "\n", attributes: [.font: titleFont, .foregroundColor: UIColor.label, .paragraphStyle: para]))
        if let sub = p.subtitle {
            out.append(NSAttributedString(string: sub + "\n", attributes: [
                .font: UIFont.preferredFont(forTextStyle: .subheadline), .foregroundColor: UIColor.secondaryLabel, .paragraphStyle: para]))
        }
        for (i, paragraph) in p.paragraphs.enumerated() {
            if let label = paragraph.label {
                out.append(NSAttributedString(string: label + "  ", attributes: [.font: labelFont, .foregroundColor: accent, .paragraphStyle: para]))
            }
            let end = i == p.paragraphs.count - 1 ? "" : "\n"
            out.append(NSAttributedString(string: paragraph.text + end, attributes: [.font: body, .foregroundColor: UIColor.label, .paragraphStyle: para]))
        }

        let length = out.length
        for r in highlights where r.location >= 0 && r.location + r.length <= length {
            out.addAttribute(.backgroundColor, value: UIColor.systemYellow.withAlphaComponent(0.35), range: r)
        }
        let ns = out.string as NSString
        for e in evidence where !e.isEmpty {
            let r = ns.range(of: e)
            if r.location != NSNotFound {
                out.addAttribute(.backgroundColor, value: accent.withAlphaComponent(0.18), range: r)
                out.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: r)
            }
        }
        return out
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: PassageTextView
        var signature = ""
        init(parent: PassageTextView) { self.parent = parent }

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard range.length > 0 else { return nil }
            let ns = textView.attributedText.string as NSString
            let selected = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            var actions: [UIMenuElement] = [
                UIAction(title: "Highlight", image: UIImage(systemName: "highlighter")) { [weak self] _ in
                    self?.parent.onHighlight(range)
                }
            ]
            if !selected.isEmpty, selected.split(separator: " ").count <= 3 {
                let context = Self.sentence(in: ns, containing: range)
                actions.append(UIAction(title: "Add to Words", image: UIImage(systemName: "plus.rectangle.on.rectangle")) { [weak self] _ in
                    self?.parent.onAddWord(selected, context)
                })
            }
            return UIMenu(children: actions + suggestedActions)
        }

        static func sentence(in text: NSString, containing range: NSRange) -> String {
            var found = ""
            text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .bySentences) { sub, r, _, stop in
                if NSLocationInRange(range.location, r) {
                    found = (sub ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    stop.pointee = true
                }
            }
            return found
        }
    }
}

extension UIFont {
    func withWeight(_ weight: UIFont.Weight) -> UIFont {
        let d = fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]])
        return UIFont(descriptor: d, size: 0)
    }
}
