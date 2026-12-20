import SwiftUI
import UIKit

struct WordsView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let due = progress.dueCardIds().count
        let fresh = progress.newCardIds(content: content).count
        let total = content.vocab.count + progress.data.customWords.count
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        StatPill(icon: "clock.arrow.circlepath", value: "\(due)", label: "to review")
                        StatPill(icon: "sparkles", value: "\(fresh)", label: "new today")
                        StatPill(icon: "checkmark.seal", value: "\(progress.learnedCount)", label: "learned")
                    }
                    NavigationLink(value: Route.wordReview) {
                        Text(due + fresh == 0 ? "All done for today" : "Start review")
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: due + fresh == 0 ? .gray : .accentColor))
                    .disabled(due + fresh == 0)
                }
                .card(padding: 18)

                VStack(spacing: 0) {
                    NavigationLink(value: Route.wordList) {
                        RowLink(icon: "list.bullet", title: "All words", subtitle: "\(total) words · Academic and topic vocabulary")
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 10)
                }
                .card(padding: 14)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Add your own").font(.headline)
                    Text("In any Reading passage, select a word and tap “Add to Words”. It joins your reviews with the sentence it came from.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .card()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Words")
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
                    HStack(spacing: 10) {
                        gradeButton("Again", .again, tint: Theme.bad)
                        gradeButton("Good", .good, tint: .accentColor)
                        gradeButton("Easy", .easy, tint: Theme.good)
                    }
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
        .navigationTitle("Review")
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
        let word = content.vocab.first { $0.id == id }
        let custom = progress.data.customWords.first { $0.id == id }
        let isNew = progress.data.cards[id] == nil
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if isNew { Tag(text: "New") }
                if let topic = word?.topic { Tag(text: topic, color: .secondary) }
                Spacer()
                Button {
                    SpeechPlayer.shared.speakNow(word?.word ?? custom?.word ?? "", voice: "gb-f")
                } label: { Image(systemName: "speaker.wave.2.fill").font(.title3) }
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

    private func gradeButton(_ title: String, _ grade: ProgressStore.Grade, tint: Color) -> some View {
        Button {
            guard let id = queue.first else { return }
            progress.review(id, grade: grade)
            reviewed += 1
            queue.removeFirst()
            if grade == .again { queue.append(id) }
            revealed = false
            if queue.isEmpty {
                progress.complete(.words)
                finished = true
            }
        } label: { Text(title) }
        .buttonStyle(PrimaryButtonStyle(tint: tint, textColor: tint == Color.accentColor ? Theme.onAccent : .white))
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
            if c.box >= 3 { Tag(text: "Known", color: Theme.good) } else { Tag(text: "Learning") }
        } else {
            Tag(text: "New", color: .secondary)
        }
    }
}
