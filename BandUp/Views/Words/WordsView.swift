import SwiftUI
import UIKit

struct WordsView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let due = progress.dueCardIds().count
        let fresh = progress.newCardIds(content: content).count
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        StatPill(icon: "clock.arrow.circlepath", value: "\(due)", label: "to review")
                        StatPill(icon: "sparkles", value: "\(fresh)", label: "new today")
                        StatPill(icon: "checkmark.seal", value: "\(progress.learnedCount)", label: "learned")
                    }
                    if due + fresh == 0 {
                        Text("All done for today. The next words come back when you're about to forget them.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        NavigationLink(value: Route.wordReview) { Text("Start review") }.buttonStyle(PrimaryButtonStyle())
                    }
                }
                .card(padding: 18)

                VStack(spacing: 0) {
                    NavRow(route: .wordQuiz, icon: "questionmark.circle", title: "Quick quiz", subtitle: "10 questions, about 2 minutes").padding(.vertical, 10)
                    Divider().padding(.leading, 52)
                    NavRow(route: .wordList, icon: "list.bullet", title: "All words",
                           subtitle: "\(content.vocab.count) academic words, \(progress.data.customWords.count) of your own").padding(.vertical, 10)
                }
                .card(padding: 14)
                Text("Tap any word in a reading passage or a listening transcript to add it here.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Words")
    }
}

// MARK: - Quiz

struct WordQuizView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var model = QuizModel()
    @State private var startedAt = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if model.finished { result } else if let q = model.current { question(q) }
            }
            .padding(16)
        }
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("Quick quiz")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard model.questions.isEmpty else { return }
            model.start(content: content, progress: progress)
            if Screenshot.current != nil, let q = model.current { model.choose((q.answer + 1) % 4, progress: progress) }
        }
        .onDisappear {
            SpeechPlayer.shared.stop()
            progress.addTime(Int(Date().timeIntervalSince(startedAt)))
        }
    }

    @ViewBuilder
    private func question(_ q: QuizQuestion) -> some View {
        ProgressView(value: Double(model.index), total: Double(model.questions.count)).tint(.accentColor)
            .accessibilityLabel("Question \(model.index + 1) of \(model.questions.count)")
        VStack(alignment: .leading, spacing: 8) {
            if let d = q.detail { Text(d).font(.subheadline).foregroundStyle(.secondary) }
            Text(q.prompt).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
        }
        .card()
        VStack(spacing: 10) {
            ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in optionButton(q, i, option) }
        }
        if let chosen = model.chosen {
            VStack(alignment: .leading, spacing: 8) {
                Label(chosen == q.answer ? "Correct" : "The answer is “\(q.word.word)”", systemImage: chosen == q.answer ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.headline).foregroundStyle(chosen == q.answer ? Theme.good : Theme.bad)
                Text(q.word.definition).font(.subheadline)
                Text(q.word.arabic).font(.body).environment(\.layoutDirection, .rightToLeft)
                Text(q.word.example).font(.subheadline.italic()).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .card()
            Button(model.index + 1 < model.questions.count ? "Next" : "See result") { withAnimation { model.next() } }.buttonStyle(PrimaryButtonStyle())
        }
    }

    private func optionButton(_ q: QuizQuestion, _ i: Int, _ option: String) -> some View {
        let revealed = model.chosen != nil
        let isAnswer = i == q.answer
        let isChosen = model.chosen == i
        return Button { model.choose(i, progress: progress) } label: {
            HStack {
                Text(option).font(.body.weight(.medium))
                Spacer()
                if revealed && isAnswer { Image(systemName: "checkmark").foregroundStyle(Theme.good) }
                else if revealed && isChosen { Image(systemName: "xmark").foregroundStyle(Theme.bad) }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(revealed && isAnswer ? Theme.good.opacity(0.14) : (revealed && isChosen ? Theme.bad.opacity(0.14) : Theme.card),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.primary.opacity(0.10)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(revealed)
        .accessibilityValue(revealed && isAnswer ? "Correct answer" : "")
        .sensoryFeedback(.selection, trigger: isChosen)
    }

    @ViewBuilder
    private var result: some View {
        VStack(spacing: 6) {
            Text("\(model.correct)/\(model.questions.count)").font(.system(size: 52, weight: .bold, design: .rounded))
            Text(model.missed.isEmpty ? "Every word right." : "Words you missed come back in today's review.").font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 20)
        if !model.missed.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(model.missed) { w in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.word).font(.headline)
                        Text(w.definition).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .card()
        }
        Button("Another round") { model.start(content: content, progress: progress) }.buttonStyle(PrimaryButtonStyle())
        Button("Done") { dismiss() }.buttonStyle(SecondaryButtonStyle())
    }
}

// MARK: - Review

struct WordReviewView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss

    @State private var queue: [String] = []
    @State private var revealed = false
    @State private var reviewed = 0
    @State private var startedAt = Date()
    @State private var finished = false
    @State private var lookup: String?
    @State private var prepared = false

    var body: some View {
        VStack(spacing: 16) {
            if finished || (prepared && queue.isEmpty) {
                Spacer()
                Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundStyle(Color.accentColor)
                Text("Done").font(.title.weight(.bold))
                Text("\(reviewed) cards reviewed").foregroundStyle(.secondary)
                Spacer()
                Button("Back") { dismiss() }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 16)
            } else if let id = queue.first {
                Text("\(queue.count) left").font(.subheadline).foregroundStyle(.secondary).padding(.top, 8)
                card(for: id)
                    .padding(.horizontal, 16)
                Spacer(minLength: 0)
                if revealed {
                    HStack(spacing: 8) { ForEach(SM2.Grade.allCases, id: \.self) { gradeButton($0, id) } }
                        .padding(.horizontal, 16)
                } else {
                    Button("Show answer") { withAnimation(.easeOut(duration: 0.2)) { revealed = true } }
                        .buttonStyle(PrimaryButtonStyle())
                        .padding(.horizontal, 16)
                }
            }
        }
        .padding(.bottom, 16)
        .screenBackground()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("Words")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: prepare)
        .onDisappear {
            SpeechPlayer.shared.stop()
            progress.addTime(Int(Date().timeIntervalSince(startedAt)))
        }
        .sheet(item: Binding(get: { lookup.map { LookupTerm(term: $0) } }, set: { lookup = $0?.term })) { t in
            DictionaryView(term: t.term).ignoresSafeArea()
        }
    }

    private func prepare() {
        guard !prepared else { return }
        prepared = true
        queue = progress.dueCardIds() + progress.newCardIds(content: content)
        if queue.isEmpty { progress.complete(.words) }
        if Screenshot.current == "words-card" { revealed = true }
    }

    @ViewBuilder
    private func card(for id: String) -> some View {
        let word = content.word(id)
        let custom = progress.data.customWords.first { $0.id == id }
        let isNew = progress.data.cards[id] == nil
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if isNew { Tag(text: "New") }
                if let topic = word?.topic { Tag(text: topic, color: .secondary) }
                Spacer()
                Button {
                    SpeechPlayer.shared.speakNow(word?.word ?? custom?.word ?? "", voice: "gb-f")
                } label: { Image(systemName: "speaker.wave.2.fill").font(.title3).frame(width: 44, height: 44) }
                .accessibilityLabel("Hear the word")
            }
            Text(word?.word ?? custom?.word ?? id)
                .font(.system(size: 38, weight: .bold, design: .serif))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if let pos = word?.pos { Text(pos).font(.subheadline.italic()).foregroundStyle(.secondary) }

            if revealed {
                Divider()
                if let w = word {
                    Text(w.definition).font(.title3).fixedSize(horizontal: false, vertical: true)
                    Text(w.arabic)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .environment(\.layoutDirection, .rightToLeft)
                    HStack(alignment: .top, spacing: 8) {
                        Rectangle().fill(Color.accentColor).frame(width: 3)
                        Text(w.example).font(.body.italic()).fixedSize(horizontal: false, vertical: true)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Button { SpeechPlayer.shared.speakNow(w.example, voice: "au-m") } label: {
                        Label("Hear the example", systemImage: "play.circle")
                    }
                    .font(.subheadline)
                } else if let c = custom {
                    TextField("Add a meaning", text: Binding(get: { c.meaning ?? "" }, set: { progress.setMeaning($0, for: c) }), axis: .vertical)
                        .font(.title3)
                    if !c.context.isEmpty {
                        Text("“\(c.context)”").font(.body.italic()).fixedSize(horizontal: false, vertical: true)
                    }
                    Button { lookup = c.word } label: { Label("Look up meaning", systemImage: "character.book.closed") }
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .card(padding: 20)
    }

    /// Shows when the word comes back, so the choice is easy to understand.
    private func gradeButton(_ grade: SM2.Grade, _ id: String) -> some View {
        let days = SM2.nextInterval(progress.data.cards[id], grade: grade)
        return Button { self.grade(id, grade) } label: {
            VStack(spacing: 2) {
                Text(grade.title).font(.headline)
                Text(SM2.label(days: days)).font(.caption).opacity(0.85)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 58)
            .foregroundStyle(grade == .good ? Theme.onAccent : Color.accentColor)
            .background(grade == .good ? Color.accentColor : Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(grade.title), comes back in \(SM2.label(days: days))")
    }

    private func grade(_ id: String, _ grade: SM2.Grade) {
        progress.review(id, grade: grade)
        reviewed += 1
        queue.removeFirst()
        if grade == .again { queue.append(id) }
        revealed = false
        // Ten cards are a full words step. The rest can wait or be finished now.
        if reviewed == 10 { progress.complete(.words) }
        if queue.isEmpty {
            progress.complete(.words)
            finished = true
        }
    }
}

struct LookupTerm: Identifiable {
    let term: String
    var id: String { term }
}

struct DictionaryView: UIViewControllerRepresentable {
    let term: String
    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: term)
    }
    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}

// MARK: - List

struct WordListView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @State private var search = ""

    private var filtered: [VocabWord] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return content.vocab }
        return content.vocab.filter { $0.word.lowercased().contains(q) || $0.definition.lowercased().contains(q) || $0.arabic.contains(q) }
    }

    var body: some View {
        List {
            if !progress.data.customWords.isEmpty && search.isEmpty {
                Section("My words") {
                    ForEach(progress.data.customWords) { w in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(w.word).font(.body.weight(.semibold))
                            if let m = w.meaning { Text(m).font(.subheadline).foregroundStyle(.secondary) }
                            if !w.context.isEmpty { Text(w.context).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) { progress.removeCustomWord(w) }
                        }
                    }
                }
            }
            let topics = Array(Set(filtered.map(\.topic))).sorted()
            ForEach(topics, id: \.self) { topic in
                Section(topic) {
                    ForEach(filtered.filter { $0.topic == topic }) { w in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(w.word).font(.body.weight(.semibold))
                                    Text(w.pos).font(.caption.italic()).foregroundStyle(.secondary)
                                }
                                Text(w.definition).font(.subheadline).foregroundStyle(.secondary)
                                Text(w.arabic).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            status(w.id)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { SpeechPlayer.shared.speakNow(w.word, voice: "gb-f") }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .searchable(text: $search, prompt: "Search words or meanings")
        .navigationTitle("All words")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func status(_ id: String) -> some View {
        if let c = progress.data.cards[id] {
            if c.isLearned { Tag(text: "Learned", color: Theme.good) } else { Tag(text: "Learning") }
        } else {
            Tag(text: "New", color: .secondary)
        }
    }
}
