import SwiftUI
import Combine

struct WritingView: View {
    let task: WritingTask
    @Environment(ProgressStore.self) private var progress
    @Environment(AppState.self) private var app
    @State private var model: WritingModel
    @State private var pane = 0
    @State private var showChecklist = false
    @State private var confirmClear = false
    @State private var tickedSteps: Set<Int> = []
    @Environment(\.scenePhase) private var scenePhase

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(task: WritingTask) {
        self.task = task
        _model = State(initialValue: WritingModel(task: task))
    }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            Picker("View", selection: $pane) {
                Text("Task").tag(0)
                Text("Answer").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            // Both stay alive, so checking the task doesn't move the cursor.
            ZStack {
                taskPane.opacity(pane == 0 ? 1 : 0).allowsHitTesting(pane == 0).accessibilityHidden(pane != 0)
                answerPane(text: $model.text).opacity(pane == 1 ? 1 : 0).allowsHitTesting(pane == 1).accessibilityHidden(pane != 1)
            }
        }
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(model.remaining >= 0 ? TimeInterval(model.remaining).clock : "+" + TimeInterval(-model.remaining).clock)
                    .font(.system(.headline, design: .rounded).monospacedDigit())
                    .foregroundStyle(model.remaining < 0 ? Theme.bad : .primary)
                    .accessibilityLabel(model.remaining >= 0 ? "Time left" : "Over time")
                    .accessibilityValue(TimeInterval(abs(model.remaining)).clock)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Finish") { app.push(.revision(model.finish(progress))) }
                    .fontWeight(.semibold)
                    .disabled(model.words < 20)
            }
        }
        .onReceive(ticker) { model.tick($0) }
        .onAppear {
            model.load(progress)
            screenshotSetup()
        }
        .onDisappear {
            model.save(progress)
            model.logTime(progress)
        }
        .onChange(of: pane) { _, _ in Keyboard.hide() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.save(progress) }
        }
        .onChange(of: model.text) { _, _ in model.changed(progress) }
        .sheet(isPresented: $showChecklist) { checklist }
        .confirmationDialog("Start again?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear the page", role: .destructive) { model.startAgain(progress); pane = 0 }
            Button("Keep writing", role: .cancel) {}
        } message: { Text("Your finished versions stay in the list.") }
    }

    private var taskPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Spend about \(task.minutes) minutes and write at least \(task.minWords) words.")
                        .font(.subheadline.weight(.medium)).foregroundStyle(Theme.soft)
                    Text(task.prompt).font(.body).fixedSize(horizontal: false, vertical: true)
                }
                .card()
                TaskVisualView(task: task)
                Button(model.text.isEmpty ? "Start writing" : "Continue writing") { pane = 1 }.buttonStyle(PrimaryButtonStyle())
                let count = progress.revisions(task.id).count
                if count > 0 {
                    NavRow(route: .revisions(task.id), icon: "clock.arrow.circlepath", title: "Earlier versions", trailing: "\(count)").card(padding: 14)
                }
                if !model.text.isEmpty {
                    Button("Clear and start again", role: .destructive) { confirmClear = true }
                        .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .padding(16)
        }
    }

    private func answerPane(text: Binding<String>) -> some View {
        VStack(spacing: 0) {
            PlainTextEditor(text: text)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(Color.primary.opacity(0.06)))
                .padding(.horizontal, 16)
            HStack {
                Text("\(model.words) of \(task.minWords) words")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(model.words < task.minWords ? Theme.soft : Theme.good)
                Spacer()
                Button { showChecklist = true } label: { Label("Checklist", systemImage: "checklist").font(.subheadline.weight(.semibold)) }
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
        }
    }

    private var checklist: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Structure").font(.headline).padding(.bottom, 6)
                        ForEach(Array(Rubric.structure(task: task.task).enumerated()), id: \.offset) { i, item in
                            Button {
                                if tickedSteps.contains(i) { tickedSteps.remove(i) } else { tickedSteps.insert(i) }
                            } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Image(systemName: tickedSteps.contains(i) ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.accentColor).accessibilityHidden(true)
                                    Text(item).font(.subheadline).multilineTextAlignment(.leading).foregroundStyle(.primary)
                                    Spacer(minLength: 0)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(tickedSteps.contains(i) ? .isSelected : [])
                        }
                    }
                    .card()
                    BandGuide(task: task.task)
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("Checklist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showChecklist = false } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func screenshotSetup() {
        guard let shot = Screenshot.current else { return }
        if shot == "writing" {
            pane = 1
            model.text = "Artificial intelligence has moved quickly from research laboratories into ordinary offices. While this change creates real difficulties for some workers, I believe that its advantages are greater than its disadvantages.\n\nThe main benefit is that machines can take over work that is repetitive. "
        }
    }
}

/// What each band looks like, in plain words.
struct BandGuide: View {
    let task: Int
    @State private var band = 7.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What a band looks like").font(.headline)
            Picker("Band", selection: $band) {
                ForEach([5.0, 6.0, 7.0, 8.0], id: \.self) { Text("Band \(Int($0))").tag($0) }
            }
            .pickerStyle(.segmented)
            ForEach(Rubric.writing(task: task)) { c in
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.name).font(.subheadline.weight(.semibold))
                    Text(c.text(for: band)).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("A short summary for self-review. The full public descriptors are on ielts.org.").font(.footnote).foregroundStyle(Theme.soft)
        }
        .card()
    }
}

// MARK: - One finished version

struct RevisionView: View {
    let task: WritingTask
    let revisionId: UUID
    @Environment(ProgressStore.self) private var progress
    @State private var pane = 0
    @State private var bands: [String: Double] = [:]
    @State private var marking = FeedbackModel()

    private var revision: WritingRevision? { progress.data.revisions.first { $0.id == revisionId } }

    var body: some View {
        VStack(spacing: 0) {
            Picker("View", selection: $pane) {
                Text("Review").tag(0)
                Text("My answer").tag(1)
                Text("Model").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let revision {
                        switch pane {
                        case 0: review(revision)
                        case 1: Text(revision.text).textSelection(.enabled).lineSpacing(4).fixedSize(horizontal: false, vertical: true).card()
                        default: modelAnswer(revision)
                        }
                    }
                }
                .padding(16)
            }
        }
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(revision.map { "\($0.words) words · \(TimeInterval($0.seconds).clock)" } ?? "Review")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if bands.isEmpty { bands = revision?.selfBands ?? [:] } }
    }

    @ViewBuilder
    private func review(_ r: WritingRevision) -> some View {
        if let f = r.feedback { FeedbackResultView(feedback: f) }
        FindingsCard(text: r.text, task: task.task)
        MarkingCard(hasFeedback: r.feedback != nil,
                    jsonPrompt: FeedbackPrompt.writingJSON(task: task, text: r.text, seconds: r.seconds),
                    copyPrompt: FeedbackPrompt.writing(task: task, text: r.text, seconds: r.seconds),
                    criteria: Rubric.writing(task: task.task).map(\.name),
                    model: marking) { feedback in
            var updated = progress.data.revisions.first { $0.id == r.id } ?? r
            updated.feedback = feedback
            progress.save(updated)
            progress.setBand(id: r.id, skill: .writing, itemId: task.id, title: task.title, band: feedback.overall, source: .ai)
        }
        SelfRating(criteria: Rubric.writing(task: task.task), bands: $bands, saved: r.selfBands) {
            var updated = r
            updated.selfBands = bands
            progress.save(updated)
            if r.feedback == nil, let band = updated.band {
                progress.setBand(id: r.id, skill: .writing, itemId: task.id, title: task.title, band: band, source: .selfRated)
            }
        }
        BandLogger(skill: .writing, itemId: task.id, title: task.title, id: r.id)
        VStack(alignment: .leading, spacing: 10) {
            Text("Check these yourself").font(.headline)
            ForEach(Rubric.commonErrors, id: \.self) { e in
                Label(e, systemImage: "magnifyingglass").font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
        if progress.revisions(task.id).count > 1 {
            NavRow(route: .revisions(task.id), icon: "clock.arrow.circlepath", title: "Compare versions", trailing: "\(progress.revisions(task.id).count)").card(padding: 14)
        }
    }

    @ViewBuilder
    private func modelAnswer(_ r: WritingRevision) -> some View {
        if let model = task.model {
            VStack(alignment: .leading, spacing: 10) {
                Text("Model answer").font(.headline)
                Text("\(WordCount.count(model)) words, written for BandUp at about band 8. Yours has \(r.words).").font(.subheadline).foregroundStyle(Theme.soft)
                Text(model).lineSpacing(4).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            .card()
            VStack(alignment: .leading, spacing: 8) {
                Text("Compare").font(.headline)
                ForEach(["How does the model open? Is your introduction as direct?",
                         task.task == 1 ? "Where is the overview, and which features does it choose?" : "How is each main idea explained and supported?",
                         "Find three phrases you could use in your next answer.",
                         "Which sentence types does it use that you didn't?"], id: \.self) { q in
                    Label(q, systemImage: "arrow.right").font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
            .card()
        }
    }
}

/// For a band from a teacher, a mock test or an AI chat.
struct BandLogger: View {
    let skill: Skill
    let itemId: String
    let title: String
    let id: UUID
    @Environment(ProgressStore.self) private var progress
    @State private var band = 6.5
    @State private var saved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Marked by someone else?").font(.headline)
            HStack {
                Picker("Band", selection: $band) {
                    ForEach(Bands.scale, id: \.self) { Text("Band \(Bands.format($0))").tag($0) }
                }
                .pickerStyle(.menu)
                Spacer()
                Button(saved ? "Saved" : "Save band") {
                    progress.setBand(id: id, skill: skill, itemId: itemId, title: title, band: band, source: .marked)
                    saved = true
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(saved)
            }
        }
        .card()
        .onChange(of: band) { _, _ in saved = false }
    }
}

// MARK: - All versions of one task

struct RevisionsView: View {
    let task: WritingTask
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let list = progress.revisions(task.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if list.isEmpty {
                    ContentUnavailableView("No versions yet", systemImage: "doc.text", description: Text("Finish an answer and it's kept here."))
                } else {
                    CardList(data: list) { r in
                        NavRow(route: .revision(r.id), icon: "doc.text", title: r.date.formatted(date: .abbreviated, time: .shortened),
                               subtitle: "\(r.words) words · \(TimeInterval(r.seconds).clock)", trailing: r.band.map { Bands.format($0) })
                    }
                    if list.count > 1 { comparison(new: list[0], old: list[1]) }
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle(task.topic)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func comparison(new: WritingRevision, old: WritingRevision) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Latest against the one before").font(.headline)
            StatRow {
                change("Words", new.words - old.words)
                change("Minutes", (new.seconds - old.seconds) / 60)
                if let a = new.band, let b = old.band {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(String(format: "%+.1f", a - b)).font(.system(.headline, design: .rounded))
                        Text("Band").font(.caption).foregroundStyle(Theme.soft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Divider()
            Text("New words are highlighted.").font(.footnote).foregroundStyle(Theme.soft)
            Text(TextDiff.highlightAdditions(old: old.text, new: new.text)).font(.subheadline).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func change(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value > 0 ? "+\(value)" : "\(value)").font(.system(.headline, design: .rounded))
            Text(label).font(.caption).foregroundStyle(Theme.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum TextDiff {
    /// Word positions in `new` that are not in `old`.
    static func additions(old: String, new: String) -> Set<Int> {
        let a = old.split(whereSeparator: \.isWhitespace).map(String.init)
        let b = new.split(whereSeparator: \.isWhitespace).map(String.init)
        var out: Set<Int> = []
        for change in b.difference(from: a) {
            if case .insert(let offset, _, _) = change { out.insert(offset) }
        }
        return out
    }

    static func highlightAdditions(old: String, new: String) -> AttributedString {
        let added = additions(old: old, new: new)
        var out = AttributedString()
        var index = 0
        for (p, paragraph) in new.components(separatedBy: "\n").enumerated() {
            if p > 0 { out += AttributedString("\n") }
            for (w, word) in paragraph.split(whereSeparator: \.isWhitespace).enumerated() {
                if w > 0 { out += AttributedString(" ") }
                var piece = AttributedString(String(word))
                if added.contains(index) { piece.backgroundColor = Color.accentColor.opacity(0.20) }
                out += piece
                index += 1
            }
        }
        return out
    }
}
