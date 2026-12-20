import SwiftUI
import Charts
import Combine
import UIKit

struct WritingView: View {
    let task: WritingTask
    @Environment(ProgressStore.self) private var progress

    @State private var pane = 0
    @State private var text = ""
    @State private var baseSeconds = 0
    @State private var sessionStart = Date()
    @State private var now = Date()
    @State private var showFinish = false
    @State private var finished = false
    @State private var loaded = false
    @State private var lastSaved = Date.distantPast

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var used: Int { baseSeconds + Int(now.timeIntervalSince(sessionStart)) }
    private var remaining: Int { task.minutes * 60 - used }
    private var wordCount: Int { text.split(whereSeparator: { $0.isWhitespace }).count }

    var body: some View {
        VStack(spacing: 0) {
            Picker("View", selection: $pane) {
                Text("Task").tag(0)
                Text("Answer").tag(1)
                if task.model != nil && finished { Text("Model").tag(2) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            ZStack {
                taskPane.opacity(pane == 0 ? 1 : 0).allowsHitTesting(pane == 0)
                answerPane.opacity(pane == 1 ? 1 : 0).allowsHitTesting(pane == 1)
                if pane == 2, let model = task.model {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Model answer (band 8–9)").font(.headline)
                            Text(model).font(.body).fixedSize(horizontal: false, vertical: true)
                        }
                        .card()
                        .padding(16)
                    }
                }
            }
        }
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("Task \(task.task)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(remaining >= 0 ? TimeInterval(remaining).clock : "+" + TimeInterval(-remaining).clock)
                    .font(.system(.headline, design: .rounded).monospacedDigit())
                    .foregroundStyle(remaining < 0 ? Theme.bad : .primary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Finish") { finish() }.fontWeight(.semibold)
            }
        }
        .onReceive(ticker) { now = $0 }
        .onAppear(perform: load)
        .onDisappear(perform: save)
        .onChange(of: text) { _, _ in
            if Date().timeIntervalSince(lastSaved) > 3 { save() }
        }
        .sheet(isPresented: $showFinish) {
            WritingFinishSheet(task: task, text: text, seconds: used,
                               onShowModel: { pane = task.model != nil ? 2 : 1 },
                               onStartAgain: {
                                   text = ""
                                   baseSeconds = 0
                                   sessionStart = Date()
                                   now = Date()
                                   finished = false
                                   pane = 0
                                   progress.clearDraft(task.id)
                               })
                .presentationDetents([.medium, .large])
        }
    }

    private var taskPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("You should spend about \(task.minutes) minutes on this task.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(task.prompt).font(.body).fixedSize(horizontal: false, vertical: true)
                    Text("Write at least \(task.minWords) words.").font(.subheadline.weight(.semibold))
                }
                .card()
                if let chart = task.chart { TaskChartView(spec: chart).card() }
                Button("Start writing") { pane = 1 }.buttonStyle(PrimaryButtonStyle())
            }
            .padding(16)
        }
    }

    private var answerPane: some View {
        VStack(spacing: 0) {
            PlainTextEditor(text: $text)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(Color.primary.opacity(0.06)))
                .padding(.horizontal, 16)
            HStack {
                Text("\(wordCount) words")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(wordCount < task.minWords ? Theme.bad : Theme.good)
                Text("/ \(task.minWords)").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text("Spell-check is off, like the real test").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let d = progress.draft(task.id) {
            text = d.text
            baseSeconds = d.secondsUsed
        }
        sessionStart = Date()
        now = Date()
        if Screenshot.current == "writing" {
            pane = 1
            text = "In recent decades, the question of whether governments should fund the arts has become increasingly contested. While some argue that public money is better spent on hospitals and schools, I believe that a modest arts budget brings benefits that justify the cost.\n\nOn the one hand, "
        }
    }

    private func save() {
        guard loaded, Screenshot.current == nil else { return }
        if text.isEmpty && progress.draft(task.id) == nil { return }
        lastSaved = Date()
        progress.saveDraft(task.id, text: text, seconds: used)
    }

    private func finish() {
        save()
        if !finished {
            finished = true
            progress.addTime(Int(Date().timeIntervalSince(sessionStart)))
            progress.markUsed(task.id)
            progress.complete(.writing)
        }
        showFinish = true
    }
}

// MARK: - After writing

struct WritingFinishSheet: View {
    let task: WritingTask
    let text: String
    let seconds: Int
    var onShowModel: () -> Void
    var onStartAgain: () -> Void
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    @State private var band = 6.5
    @State private var logged = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Get marked by Claude").font(.headline)
                        Text("Copies your answer with the task and the marking criteria. Paste it in Claude to get a band for each criterion and corrections.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            Button {
                                UIPasteboard.general.string = FeedbackPrompt.writing(task: task, text: text, seconds: seconds)
                                copied = true
                            } label: { Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") }
                            .buttonStyle(PrimaryButtonStyle())
                            ShareLink(item: FeedbackPrompt.writing(task: task, text: text, seconds: seconds)) {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                    .card()

                    BandLogger(title: "Log the band you got", band: $band, logged: logged) {
                        progress.logBand(skill: .writing, itemId: task.id, title: task.title, band: band)
                        logged = true
                    }

                    if task.model != nil {
                        Button("Show model answer") { dismiss(); onShowModel() }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    Button("Clear this answer and start again", role: .destructive) {
                        dismiss()
                        onStartAgain()
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("\(text.split(whereSeparator: { $0.isWhitespace }).count) words · \(TimeInterval(seconds).clock)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct BandLogger: View {
    let title: String
    @Binding var band: Double
    let logged: Bool
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            Text("This keeps your Writing and Speaking progress in the Progress tab.")
                .font(.subheadline).foregroundStyle(.secondary)
            HStack {
                Picker("Band", selection: $band) {
                    ForEach(Bands.scale, id: \.self) { Text(Bands.format($0)).tag($0) }
                }
                .pickerStyle(.menu)
                Spacer()
                Button(logged ? "Saved" : "Save") { onSave() }
                    .buttonStyle(.borderedProminent)
                    .disabled(logged)
            }
        }
        .card()
    }
}

enum FeedbackPrompt {
    static func writing(task: WritingTask, text: String, seconds: Int) -> String {
        let words = text.split(whereSeparator: { $0.isWhitespace }).count
        let first = task.task == 1 ? "Task Achievement" : "Task Response"
        var chartText = ""
        if let c = task.chart {
            chartText = "\nDATA (\(c.title)\(c.unit.map { ", \($0)" } ?? "")):\n"
            for s in c.series {
                let pairs = zip(c.categories, s.values).map { "\($0) = \(format($1))" }.joined(separator: "; ")
                chartText += "- \(s.name): \(pairs)\n"
            }
        }
        return """
        You are an experienced IELTS Academic examiner. Mark my Writing Task \(task.task) answer strictly, using the public IELTS Writing band descriptors.

        TASK
        \(task.prompt)
        \(chartText)
        MY ANSWER (\(words) words, written in \(seconds / 60) minutes)
        \(text)

        Please give me:
        1. A band (in half bands) for each criterion: \(first), Coherence and Cohesion, Lexical Resource, Grammatical Range and Accuracy, with one line of evidence for each.
        2. My overall band for this task.
        3. Every grammar, vocabulary and spelling mistake as "original → correction".
        4. The three changes that would raise my band the most.
        5. My weakest paragraph rewritten at band 8–9 level.
        """
    }

    static func speaking(title: String, items: [(question: String, answer: String, seconds: Int)]) -> String {
        let body = items.enumerated().map { i, item in
            "Q\(i + 1): \(item.question)\nMy answer (\(item.seconds) s, speech-to-text): \(item.answer.isEmpty ? "(no transcript)" : item.answer)"
        }.joined(separator: "\n\n")
        return """
        You are an experienced IELTS Speaking examiner. Below are my answers to \(title), transcribed by speech recognition (punctuation and some words may be wrong, so judge my language, not the transcription errors).

        \(body)

        Please give me:
        1. A band (in half bands) for Fluency and Coherence, Lexical Resource, and Grammatical Range and Accuracy, with one line of evidence each. Pronunciation can't be judged from text, so skip it.
        2. An estimated overall Speaking band.
        3. My grammar and vocabulary mistakes as "original → better".
        4. Better ways to extend my answers, with examples of less common words and phrases I could have used.
        5. A band 8–9 model answer for the question where I was weakest.
        """
    }

    static func format(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(v)
    }
}

// MARK: - Plain editor (no autocorrect, no spell-check, like the computer-delivered test)

struct PlainTextEditor: UIViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.font = UIFont.preferredFont(forTextStyle: .body)
        tv.adjustsFontForContentSizeCategory = true
        tv.autocorrectionType = .no
        tv.spellCheckingType = .no
        tv.autocapitalizationType = .sentences
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.smartInsertDeleteType = .no
        tv.inlinePredictionType = .no
        if #available(iOS 18.0, *) { tv.writingToolsBehavior = .none }
        tv.backgroundColor = .clear
        tv.textContainerInset = UIEdgeInsets(top: 14, left: 10, bottom: 14, right: 10)
        tv.keyboardDismissMode = .interactive
        tv.alwaysBounceVertical = true
        tv.delegate = context.coordinator
        tv.text = text
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self
        if tv.text != text { tv.text = text }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: PlainTextEditor
        init(parent: PlainTextEditor) { self.parent = parent }
        func textViewDidChange(_ textView: UITextView) { parent.text = textView.text }
    }
}

// MARK: - Task 1 visuals

struct TaskChartView: View {
    let spec: ChartSpec

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(spec.title).font(.subheadline.weight(.semibold))
            if let unit = spec.unit { Text(unit).font(.caption).foregroundStyle(.secondary) }
            switch spec.type {
            case "line": lineChart
            case "pie": pies
            case "table": table
            default: barChart
            }
        }
    }

    private var barChart: some View {
        Chart {
            ForEach(spec.series, id: \.name) { s in
                ForEach(Array(s.values.enumerated()), id: \.offset) { i, v in
                    BarMark(x: .value("Category", spec.categories[i]), y: .value("Value", v))
                        .foregroundStyle(by: .value("Series", s.name))
                        .position(by: .value("Series", s.name))
                }
            }
        }
        .chartForegroundStyleScale(range: Theme.series)
        .chartLegend(spec.series.count > 1 ? .visible : .hidden)
        .frame(height: 260)
    }

    private var lineChart: some View {
        Chart {
            ForEach(spec.series, id: \.name) { s in
                ForEach(Array(s.values.enumerated()), id: \.offset) { i, v in
                    LineMark(x: .value("Category", spec.categories[i]), y: .value("Value", v))
                        .foregroundStyle(by: .value("Series", s.name))
                    PointMark(x: .value("Category", spec.categories[i]), y: .value("Value", v))
                        .foregroundStyle(by: .value("Series", s.name))
                        .symbolSize(24)
                }
            }
        }
        .chartForegroundStyleScale(range: Theme.series)
        .frame(height: 260)
    }

    private var pies: some View {
        VStack(spacing: 18) {
            ForEach(spec.series, id: \.name) { s in
                VStack(spacing: 8) {
                    Text(s.name).font(.subheadline.weight(.semibold))
                    Chart {
                        ForEach(Array(s.values.enumerated()), id: \.offset) { i, v in
                            SectorMark(angle: .value("Share", v), innerRadius: .ratio(0.5), angularInset: 1.5)
                                .foregroundStyle(by: .value("Category", spec.categories[i]))
                                .annotation(position: .overlay) {
                                    Text("\(FeedbackPrompt.format(v))%").font(.caption2.weight(.bold)).foregroundStyle(.white)
                                        .shadow(color: .black.opacity(0.45), radius: 1.5)
                                }
                        }
                    }
                    .chartForegroundStyleScale(range: Theme.series)
                    .frame(height: 220)
                }
            }
        }
    }

    private var table: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                GridRow {
                    Text("")
                    ForEach(spec.series, id: \.name) { Text($0.name).font(.caption.weight(.semibold)) }
                }
                Divider()
                ForEach(Array(spec.categories.enumerated()), id: \.offset) { i, cat in
                    GridRow {
                        Text(cat).font(.subheadline)
                        ForEach(spec.series, id: \.name) { s in
                            Text(s.values.indices.contains(i) ? FeedbackPrompt.format(s.values[i]) : "")
                                .font(.system(.subheadline, design: .rounded))
                        }
                    }
                }
            }
        }
    }
}
