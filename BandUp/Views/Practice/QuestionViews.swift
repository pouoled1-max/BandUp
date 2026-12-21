import SwiftUI
import UIKit

struct QuestionGroupView: View {
    let group: QuestionGroup
    let sheet: AnswerSheet

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(group.range).font(.headline)
                    Spacer()
                    Tag(text: group.kind)
                }
                Text(group.instructions)
                    .font(.subheadline)
                    .foregroundStyle(Theme.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let map = group.map {
                MapView(spec: map)
            } else if group.style == .select, let options = group.sharedOptions {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(options, id: \.key) { o in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(o.key).font(.subheadline.weight(.semibold)).frame(minWidth: 26, alignment: .leading)
                            Text(o.text).font(.subheadline)
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            ForEach(group.questions) { q in
                QuestionRow(question: q, group: group, sheet: sheet)
                if q.id != group.questions.last?.id { Divider() }
            }
        }
        .card()
    }
}

struct QuestionRow: View {
    let question: Question
    let group: QuestionGroup
    let sheet: AnswerSheet
    @State private var typed = ""
    @FocusState private var focused: Bool

    private var revealed: Bool { sheet.isRevealed(question) }
    private var given: String { sheet.answer(question) }
    private var correct: Bool { Grader.isCorrect(given, question: question, group: group) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(question.number)")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(Color.accentColor)
                    .fixedSize()
                    .frame(minWidth: 26, alignment: .leading)
                Text(question.prompt)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            switch group.style {
            case .choice: choiceButtons
            case .select: if group.map != nil { letterButtons } else { selectMenu }
            case .text: textField
            }
            if revealed { FeedbackView(question: question, group: group, given: given, correct: correct, showsGiven: false) }
        }
        .padding(.vertical, 2)
        .onAppear { typed = given }
    }

    private var choiceButtons: some View {
        VStack(spacing: 8) {
            ForEach(group.options(for: question), id: \.key) { option in
                let selected = given == option.key
                let isAnswer = question.answers.contains(option.key)
                Button {
                    guard !revealed else { return }
                    sheet.answers[question.id] = option.key
                    if sheet.mode == .practice { sheet.checked.insert(question.id) }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if option.key != option.text {
                            Text(option.key).font(.subheadline.weight(.semibold)).fixedSize().frame(minWidth: 22, alignment: .leading)
                        }
                        Text(option.text).font(.subheadline).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if revealed && isAnswer { Image(systemName: "checkmark").foregroundStyle(Theme.good) }
                        else if revealed && selected { Image(systemName: "xmark").foregroundStyle(Theme.bad) }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .foregroundStyle(.primary)
                    .background(background(selected: selected, isAnswer: isAnswer), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selected && !revealed ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: selected && !revealed ? 1.5 : 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityValue(result(selected: selected, isAnswer: isAnswer))
                .sensoryFeedback(.selection, trigger: selected)
            }
        }
    }

    private func result(selected: Bool, isAnswer: Bool) -> String {
        guard revealed else { return "" }
        return isAnswer ? "Correct answer" : (selected ? "Wrong" : "")
    }

    private func background(selected: Bool, isAnswer: Bool) -> Color {
        if revealed {
            if isAnswer { return Theme.good.opacity(0.12) }
            if selected { return Theme.bad.opacity(0.12) }
            return Color.clear
        }
        return selected ? Color.accentColor.opacity(0.10) : Color.clear
    }

    /// Map questions: tap the letter.
    private var letterButtons: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
            ForEach(group.options(for: question), id: \.key) { option in
                let selected = given == option.key
                let isAnswer = question.answers.contains(option.key)
                Button {
                    guard !revealed else { return }
                    sheet.answers[question.id] = option.key
                    if sheet.mode == .practice { sheet.checked.insert(question.id) }
                } label: {
                    HStack(spacing: 2) {
                        Text(option.key).font(.system(.headline, design: .rounded))
                        if revealed && isAnswer { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.good) }
                        else if revealed && selected { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.bad) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(selected && !revealed ? Theme.onAccent : Color.primary)
                    .background(selected && !revealed ? Color.accentColor : background(selected: selected, isAnswer: isAnswer),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.primary.opacity(0.15)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Letter \(option.key)")
                .accessibilityValue(result(selected: selected, isAnswer: isAnswer))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var selectMenu: some View {
        Menu {
            ForEach(group.options(for: question), id: \.key) { option in
                Button(option.label) {
                    sheet.answers[question.id] = option.key
                    if sheet.mode == .practice { sheet.checked.insert(question.id) }
                }
            }
        } label: {
            HStack {
                Text(given.isEmpty ? "Choose" : Grader.displayGiven(given, question: question, group: group))
                    .font(.subheadline.weight(given.isEmpty ? .regular : .semibold))
                    .foregroundStyle(given.isEmpty ? Theme.soft : Color.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Theme.soft)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .frame(minHeight: 44)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .disabled(revealed)
        .accessibilityLabel("Answer to question \(question.number)")
        .accessibilityValue(given.isEmpty ? "Not answered" : Grader.displayGiven(given, question: question, group: group))
    }

    private var typedNothing: Bool { typed.trimmingCharacters(in: .whitespaces).isEmpty }

    private var textField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("Your answer", text: $typed)
                    .accessibilityLabel("Answer to question \(question.number)")
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.asciiCapable)
                    .submitLabel(.done)
                    .focused($focused)
                    .disabled(revealed)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onChange(of: typed) { _, value in sheet.answers[question.id] = value }
                    .onSubmit { if sheet.mode == .practice && !typedNothing { sheet.checked.insert(question.id) } }
                if sheet.mode == .practice && !revealed {
                    Button {
                        focused = false
                        sheet.checked.insert(question.id)
                    } label: {
                        Text("Check").font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                    .disabled(typedNothing)
                }
            }
            if let limit = group.wordLimit, !revealed {
                let n = Grader.countedWords(typed)
                Text(n > limit ? "Too many words (\(n)/\(limit))" : "No more than \(limit == 1 ? "one word" : "\(limit) words")")
                    .font(.caption)
                    .foregroundStyle(n > limit ? Theme.bad : Theme.soft)
            }
        }
    }
}

struct FeedbackView: View {
    let question: Question
    let group: QuestionGroup
    let given: String
    let correct: Bool
    /// Off where the answer is already on screen right above.
    var showsGiven = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(correct ? "Correct" : "Not quite", systemImage: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(correct ? Theme.good : Theme.bad)
            if !correct {
                if showsGiven {
                    Text("You answered: \(given.isEmpty ? "nothing" : Grader.displayGiven(given, question: question, group: group))").font(.subheadline)
                }
                Text("Answer: \(Grader.displayAnswer(question, group: group))").font(.subheadline.weight(.semibold))
            }
            Text(question.explanation)
                .font(.subheadline)
                .foregroundStyle(Theme.soft)
                .fixedSize(horizontal: false, vertical: true)
            if let evidence = question.evidence, !evidence.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Rectangle().fill(Color.accentColor).frame(width: 3)
                    Text("“\(evidence)”")
                        .font(.subheadline.italic())
                        .fixedSize(horizontal: false, vertical: true)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((correct ? Theme.good : Theme.bad).opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Results

struct ResultsView: View {
    let set: QuestionSet
    let attempt: Attempt

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 6) {
                Text("\(attempt.correct)/\(attempt.total)")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                Text("About band \(Bands.format(attempt.band)) if a full test went this way")
                    .font(.subheadline)
                    .foregroundStyle(Theme.soft)
                Text("\(attempt.mode.title) · \(TimeInterval(attempt.seconds).clock)")
                    .font(.footnote)
                    .foregroundStyle(Theme.soft)
            }
            .frame(maxWidth: .infinity)
            .card(padding: 20)

            VStack(alignment: .leading, spacing: 12) {
                Text("By question type").font(.headline)
                ForEach(attempt.byKind.sorted { $0.key < $1.key }, id: \.key) { kind, score in
                    HStack {
                        Text(kind).font(.subheadline)
                        Spacer()
                        Text("\(score.correct)/\(score.total)")
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundStyle(score.correct == score.total ? Theme.good : (score.correct * 2 < score.total ? Theme.bad : .primary))
                    }
                }
            }
            .card()

            SectionTitle(text: "Review")
            ForEach(set.groups) { group in
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(group.range) · \(group.kind)").font(.headline)
                    ForEach(group.questions) { q in
                        let given = attempt.answers[q.id] ?? ""
                        let ok = Grader.isCorrect(given, question: q, group: group)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(ok ? Theme.good : Theme.bad)
                                    .accessibilityLabel(ok ? "Correct" : "Wrong")
                                Text("\(q.number). \(q.prompt)").font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            }
                            if !ok {
                                FeedbackView(question: q, group: group, given: given, correct: false)
                            }
                        }
                        if q.id != group.questions.last?.id { Divider() }
                    }
                }
                .card()
            }
        }
    }
}

/// The transcript or passage after answering, with the words that give each answer marked. Missed ones stand out.
struct EvidenceView: View {
    let title: String
    let groups: [QuestionGroup]
    let answers: [String: String]
    let source: () -> NSAttributedString
    @State private var marked: NSAttributedString?
    @State private var picked: PickedWord?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 4) {
                Label("You missed this", systemImage: "xmark.square.fill").foregroundStyle(Theme.bad)
                Label("You got this right", systemImage: "checkmark.square.fill").foregroundStyle(Theme.good)
            }
            .font(.footnote.weight(.medium))
            Text("Tap any word to save it.").font(.footnote).foregroundStyle(Theme.soft)
            if let marked { WordTextView(text: marked, scrolls: false, onTapWord: { picked = $0 }) }
        }
        .card()
        .onChange(of: typeSize, initial: true) { _, _ in marked = render() }
        .sheet(item: $picked) { WordSheet(picked: $0) }
    }

    private func render() -> NSAttributedString {
        let out = NSMutableAttributedString(attributedString: source())
        let text = out.string as NSString
        // Missed answers are marked last, so they win where two questions share a sentence.
        for pass in [true, false] {
            for group in groups {
                for q in group.questions {
                    guard let evidence = q.evidence, !evidence.isEmpty else { continue }
                    let ok = Grader.isCorrect(answers[q.id] ?? "", question: q, group: group)
                    let range = text.range(of: evidence)
                    guard ok == pass, range.location != NSNotFound else { continue }
                    let color = UIColor(ok ? Theme.good : Theme.bad)
                    let line: NSUnderlineStyle = ok ? .single : .thick
                    out.addAttributes([.backgroundColor: color.withAlphaComponent(ok ? 0.14 : 0.22),
                                       .underlineStyle: line.rawValue, .underlineColor: color], range: range)
                }
            }
        }
        return out
    }
}
