import SwiftUI

struct PracticeView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(AppState.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CardList(data: Skill.allCases) { skill in
                    NavRow(route: .skill(skill), icon: skill.icon, title: skill.title, subtitle: summary(skill),
                           trailing: progress.estimate(skill).map { Bands.format($0) })
                }
                SectionTitle(text: "Audio rounds")
                VStack(spacing: 0) {
                    audioRow(.listening, "One recording with a quick check, about 5 minutes")
                    Divider().padding(.leading, 52)
                    audioRow(.speaking, "Questions out loud, with time to answer")
                    Divider().padding(.leading, 52)
                    audioRow(.mixed, "Listening, words and speaking, about 20 minutes")
                }
                .card(padding: 14)
                SectionTitle(text: "Review")
                VStack(spacing: 0) {
                    NavRow(route: .mistakes, icon: "arrow.counterclockwise", title: "Mistakes", subtitle: "Questions you got wrong",
                           trailing: progress.openMistakes.isEmpty ? nil : "\(progress.openMistakes.count)").padding(.vertical, 10)
                    Divider().padding(.leading, 52)
                    NavRow(route: .dictation, icon: "keyboard", title: "Dictation", subtitle: "Hear a sentence, type it exactly").padding(.vertical, 10)
                }
                .card(padding: 14)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("Practice")
    }

    private func audioRow(_ mix: DrivingMix, _ detail: String) -> some View {
        Button { app.audio = .init(mix: mix, autoplay: true) } label: {
            HStack(spacing: 14) {
                IconBadge(systemName: mix.icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(mix.title).font(.body.weight(.medium))
                    Text(detail).font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Color.accentColor).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Starts playing")
    }

    private func summary(_ skill: Skill) -> String {
        switch skill {
        case .listening: return "\(Set(content.listening.map { $0.test ?? 1 }).count) tests, \(content.listening.count) recordings"
        case .reading: return "\(content.reading.count) passages"
        case .writing: return "\(content.writing.count) tasks with model answers"
        case .speaking: return "\(content.speaking.part1.count) short topics, \(content.speaking.part2.count) cue cards"
        }
    }
}

/// Everything for one skill.
struct SkillView: View {
    let skill: Skill
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch skill {
                case .listening: listening
                case .reading: reading
                case .writing: writing
                case .speaking: speaking
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle(skill.title)
    }

    @ViewBuilder
    private var listening: some View {
        ForEach(Array(Set(content.listening.map { $0.test ?? 1 })).sorted(), id: \.self) { test in
            SectionTitle(text: "Test \(test)")
            CardList(data: content.listening.filter { ($0.test ?? 1) == test }) { part in
                NavRow(route: .listening(part.id), icon: skill.icon, title: "Part \(part.part) · \(part.title)", subtitle: part.context, trailing: score(part.id))
            }
        }
    }

    @ViewBuilder
    private var reading: some View {
        ForEach(Array(Set(content.reading.map { $0.test ?? 1 })).sorted(), id: \.self) { test in
            SectionTitle(text: "Test \(test)")
            CardList(data: content.reading.filter { ($0.test ?? 1) == test }) { p in
                NavRow(route: .reading(p.id), icon: skill.icon, title: p.title, subtitle: "\(p.topic) · \(p.questions.count) questions", trailing: score(p.id))
            }
        }
    }

    @ViewBuilder
    private var writing: some View {
        ForEach([1, 2], id: \.self) { n in
            SectionTitle(text: n == 1 ? "Task 1 · 20 minutes" : "Task 2 · 40 minutes")
            CardList(data: content.writing.filter { $0.task == n }) { t in
                NavRow(route: .writing(t.id), icon: icon(t), title: t.topic,
                       subtitle: n == 1 ? t.format : t.prompt.components(separatedBy: "\n").first ?? "", trailing: writingState(t.id))
            }
        }
    }

    @ViewBuilder
    private var speaking: some View {
        CardList(data: [Route.quickSpeaking, .speakingLogs]) { r in
            if r == .quickSpeaking {
                NavRow(route: r, icon: "bolt", title: "Quick prompt", subtitle: "One question, one minute")
            } else {
                NavRow(route: r, icon: "waveform", title: "My recordings", subtitle: "Listen back and compare", trailing: progress.data.speakingLogs.isEmpty ? nil : "\(progress.data.speakingLogs.count)")
            }
        }
        SectionTitle(text: "Parts 2 and 3")
        CardList(data: content.speaking.part2) { c in
            NavRow(route: .speakingPart2(c.id), icon: "person.wave.2", title: c.topic, subtitle: c.prompt, done: used(c.id))
        }
        SectionTitle(text: "Part 1")
        CardList(data: content.speaking.part1) { t in
            NavRow(route: .speakingPart1(t.id), icon: skill.icon, title: t.topic, subtitle: "\(t.questions.count) questions", done: used(t.id))
        }
    }

    private func used(_ id: String) -> Bool { progress.data.lastUsedItems[id] != nil }

    private func score(_ id: String) -> String? { progress.best(for: id).map { "\($0.correct)/\($0.total)" } }

    private func writingState(_ id: String) -> String? {
        if let b = progress.revisions(id).first?.band { return Bands.format(b) }
        if !progress.revisions(id).isEmpty { return "Done" }
        return progress.draft(id) != nil ? "Draft" : nil
    }

    private func icon(_ t: WritingTask) -> String {
        if t.process != nil { return "arrow.triangle.2.circlepath" }
        if t.maps != nil { return "map" }
        switch t.chart?.type {
        case "line": return "chart.xyaxis.line"
        case "pie": return "chart.pie"
        case "table": return "tablecells"
        case "bar": return "chart.bar"
        default: return "pencil.line"
        }
    }
}
