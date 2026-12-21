import SwiftUI
import UIKit

/// AI marking when a key is saved, copy-and-paste marking when it isn't.
struct MarkingCard: View {
    let hasFeedback: Bool
    let jsonPrompt: String
    let copyPrompt: String
    let criteria: [String]
    /// Owned by the screen, so switching panes doesn't lose a request that is running.
    let model: FeedbackModel
    let onFeedback: (AIFeedback) -> Void
    @Environment(ProgressStore.self) private var progress
    @State private var copied = false
    @State private var config: AIConfig?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let config {
                Text(hasFeedback ? "Mark it again" : "AI feedback").font(.headline)
                Text("Sends this answer to \(config.provider == .claude ? "Anthropic" : "your AI service") for a band estimate and corrections.")
                    .font(.subheadline).foregroundStyle(Theme.soft)
                switch model.state {
                case .loading:
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Marking your answer. This can take a minute.").font(.subheadline)
                        Spacer()
                        Button("Cancel") { model.cancel() }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    }
                    .frame(minHeight: 44)
                case .failed(let message):
                    Text(message).font(.subheadline).foregroundStyle(Theme.bad)
                    button("Try again", config)
                case .idle:
                    button(hasFeedback ? "Get new feedback" : "Get feedback", config)
                }
            } else {
                Text("Get it marked").font(.headline)
                Text("Copy your answer with the marking instructions and paste it into any AI chat. To get feedback inside BandUp, add an AI key.")
                    .font(.subheadline).foregroundStyle(Theme.soft)
                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = copyPrompt
                        copied = true
                    } label: { Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(SecondaryButtonStyle())
                    ShareLink(item: copyPrompt) { Label("Share", systemImage: "square.and.arrow.up") }
                        .buttonStyle(SecondaryButtonStyle())
                }
                NavigationLink("Add an AI key", value: Route.aiSettings).font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
        }
        .card()
        .onAppear { config = progress.demo ? nil : AIConfig.current(progress.settings) }
    }

    private func button(_ title: String, _ config: AIConfig) -> some View {
        Button(title) { model.run(config: config, prompt: jsonPrompt, criteria: criteria, onDone: onFeedback) }
            .buttonStyle(PrimaryButtonStyle())
    }
}

struct FeedbackResultView: View {
    let feedback: AIFeedback

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("AI estimate").font(.headline)
                Spacer()
                Text(Bands.format(feedback.overall)).font(.system(.largeTitle, design: .rounded).weight(.bold))
            }
            .accessibilityElement(children: .combine)
            ForEach(feedback.criteria) { c in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(c.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(Bands.format(c.band)).font(.system(.headline, design: .rounded)).foregroundStyle(Color.accentColor)
                    }
                    if !c.comment.isEmpty { Text(c.comment).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
                }
            }
            Text("An estimate from an AI model, not an official score.").font(.footnote).foregroundStyle(Theme.soft)
        }
        .card()
        if !feedback.priorities.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Change these first").font(.headline)
                ForEach(Array(feedback.priorities.enumerated()), id: \.offset) { i, p in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)").font(.system(.subheadline, design: .rounded).weight(.bold)).foregroundStyle(Color.accentColor)
                        Text(p).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .card()
        }
        if !feedback.corrections.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Corrections").font(.headline)
                ForEach(Array(feedback.corrections.enumerated()), id: \.offset) { i, c in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.original).font(.subheadline).foregroundStyle(Theme.bad)
                        Label(c.better, systemImage: "arrow.turn.down.right").font(.subheadline.weight(.medium)).foregroundStyle(Theme.good)
                        if !c.why.isEmpty { Text(c.why).font(.footnote).foregroundStyle(Theme.soft) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("You wrote: \(c.original). Better: \(c.better). \(c.why)")
                    if i < feedback.corrections.count - 1 { Divider() }
                }
            }
            .card()
        }
        if !feedback.strengths.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("What worked").font(.headline)
                ForEach(feedback.strengths, id: \.self) { s in
                    Label(s, systemImage: "checkmark").font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
            .card()
        }
        if let improved = feedback.improved {
            VStack(alignment: .leading, spacing: 8) {
                Text("Improved version").font(.headline)
                Text(improved).font(.subheadline).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            .card()
        }
    }
}

struct FindingsCard: View {
    let text: String
    let task: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Quick check").font(.headline)
                Text("Works offline. It finds common problems, not every mistake.").font(.subheadline).foregroundStyle(Theme.soft)
            }
            ForEach(EssayChecker.check(text, task: task)) { f in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: icon(f.level)).foregroundStyle(color(f.level)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.title).font(.subheadline.weight(.semibold))
                        Text(f.detail).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }

    private func icon(_ l: EssayChecker.Finding.Level) -> String {
        switch l {
        case .fix: return "exclamationmark.circle.fill"
        case .consider: return "lightbulb.fill"
        case .good: return "checkmark.circle.fill"
        }
    }
    private func color(_ l: EssayChecker.Finding.Level) -> Color {
        switch l {
        case .fix: return Theme.bad
        case .consider: return Theme.amber
        case .good: return Theme.good
        }
    }
}
