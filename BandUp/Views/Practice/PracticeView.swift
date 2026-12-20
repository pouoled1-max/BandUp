import SwiftUI

struct PracticeView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(AppState.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(text: "Listening", trailing: "\(content.listening.count) parts")
                VStack(spacing: 0) {
                    ForEach(content.listening) { part in
                        link(.listening(part.id), icon: "headphones", title: "Part \(part.part) · \(part.title)",
                             subtitle: part.context, trailing: scoreText(part.id))
                        Divider().padding(.leading, 52)
                    }
                    link(.dictation, icon: "keyboard", title: "Dictation", subtitle: "Hear a sentence, type it exactly", trailing: nil)
                }
                .card(padding: 14)

                SectionTitle(text: "Reading", trailing: "\(content.reading.count) passages")
                VStack(spacing: 0) {
                    ForEach(Array(content.reading.enumerated()), id: \.element.id) { i, p in
                        link(.reading(p.id), icon: "book", title: p.title, subtitle: "\(p.topic) · \(p.questions.count) questions",
                             trailing: scoreText(p.id))
                        if i < content.reading.count - 1 { Divider().padding(.leading, 52) }
                    }
                }
                .card(padding: 14)

                SectionTitle(text: "Writing")
                VStack(spacing: 0) {
                    let tasks = content.writing.sorted { ($0.task, $0.id) < ($1.task, $1.id) }
                    ForEach(Array(tasks.enumerated()), id: \.element.id) { i, t in
                        link(.writing(t.id), icon: t.task == 1 ? "chart.bar" : "pencil.line", title: t.title,
                             subtitle: firstLine(t.prompt), trailing: progress.draft(t.id) != nil ? "Draft" : nil)
                        if i < tasks.count - 1 { Divider().padding(.leading, 52) }
                    }
                }
                .card(padding: 14)

                SectionTitle(text: "Speaking")
                VStack(spacing: 0) {
                    ForEach(content.speaking.part1) { t in
                        link(.speakingPart1(t.id), icon: "mic", title: "Part 1 · \(t.topic)", subtitle: "\(t.questions.count) questions", trailing: nil)
                        Divider().padding(.leading, 52)
                    }
                    ForEach(Array(content.speaking.part2.enumerated()), id: \.element.id) { i, c in
                        link(.speakingPart2(c.id), icon: "person.wave.2", title: "Part 2 + 3 · \(c.topic)", subtitle: c.prompt, trailing: nil)
                        if i < content.speaking.part2.count - 1 { Divider().padding(.leading, 52) }
                    }
                }
                .card(padding: 14)

                SectionTitle(text: "Review")
                VStack(spacing: 0) {
                    link(.mistakes, icon: "exclamationmark.circle", title: "Mistakes", subtitle: "Questions you got wrong",
                         trailing: progress.openMistakes.isEmpty ? nil : "\(progress.openMistakes.count)")
                    Divider().padding(.leading, 52)
                    link(.history, icon: "clock.arrow.circlepath", title: "History", subtitle: "Every test and practice you did", trailing: nil)
                }
                .card(padding: 14)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Practice")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { app.showDriving = true } label: { Image(systemName: "car.fill") }
                    .accessibilityLabel("Driving mode")
            }
        }
    }

    private func link(_ route: Route, icon: String, title: String, subtitle: String?, trailing: String?) -> some View {
        NavigationLink(value: route) {
            RowLink(icon: icon, title: title, subtitle: subtitle, trailing: trailing)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 10)
    }

    private func scoreText(_ id: String) -> String? {
        guard let best = progress.best(for: id) else { return "New" }
        return "\(best.correct)/\(best.total)"
    }

    private func firstLine(_ text: String) -> String {
        text.split(separator: "\n").first.map(String.init) ?? text
    }
}
