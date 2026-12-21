import SwiftUI
import UIKit

struct PickedWord: Identifiable, Equatable {
    let word: String
    let sentence: String
    var id: String { word + sentence }
}

/// Text where a tap picks a word and a long press selects as usual.
struct WordTextView: UIViewRepresentable {
    let text: NSAttributedString
    let scrolls: Bool
    var onHighlight: ((NSRange) -> Void)?
    var onTapWord: (PickedWord) -> Void

    init(text: NSAttributedString, scrolls: Bool, onHighlight: ((NSRange) -> Void)? = nil, onTapWord: @escaping (PickedWord) -> Void) {
        self.text = text
        self.scrolls = scrolls
        self.onHighlight = onHighlight
        self.onTapWord = onTapWord
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.isScrollEnabled = scrolls
        tv.backgroundColor = .clear
        tv.textContainer.lineFragmentPadding = 0
        tv.textContainerInset = scrolls ? UIEdgeInsets(top: 12, left: 18, bottom: 60, right: 18) : .zero
        tv.delegate = context.coordinator
        tv.attributedText = text
        context.coordinator.shown = text
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        tv.addGestureRecognizer(tap)
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self
        // The text view adjusts its own copy, so compare with what it was given. Setting it again would drop the selection.
        if let shown = context.coordinator.shown, shown === text || shown.isEqual(to: text) { return }
        context.coordinator.shown = text
        let offset = tv.contentOffset
        tv.attributedText = text
        tv.selectedRange = NSRange(location: 0, length: 0)
        if scrolls {
            tv.layoutIfNeeded()
            tv.setContentOffset(offset, animated: false)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard !scrolls, let width = proposal.width, width > 0, width < .greatestFiniteMagnitude else { return nil }
        return CGSize(width: width, height: uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: WordTextView
        var shown: NSAttributedString?
        init(parent: WordTextView) { self.parent = parent }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let tv = g.view as? UITextView, tv.selectedRange.length == 0,
                  let position = tv.closestPosition(to: g.location(in: tv)) else { return }
            // Ignore taps in the margins or after the end of a line.
            let caret = tv.caretRect(for: position)
            let point = g.location(in: tv)
            guard abs(caret.midX - point.x) < 24, abs(caret.midY - point.y) < caret.height else { return }
            let ns = tv.attributedText.string as NSString
            let index = tv.offset(from: tv.beginningOfDocument, to: position)
            guard let range = Self.wordRange(in: ns, at: index) else { return }
            parent.onTapWord(PickedWord(word: ns.substring(with: range), sentence: Self.sentence(in: ns, at: range.location)))
        }

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard range.length > 0 else { return nil }
            let ns = textView.attributedText.string as NSString
            let selected = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            var actions: [UIMenuElement] = []
            if let highlight = parent.onHighlight {
                actions.append(UIAction(title: "Highlight", image: UIImage(systemName: "highlighter")) { _ in highlight(range) })
            }
            if !selected.isEmpty, selected.split(separator: " ").count <= 3 {
                let picked = PickedWord(word: selected, sentence: Self.sentence(in: ns, at: range.location))
                actions.append(UIAction(title: "Save word", image: UIImage(systemName: "plus.rectangle.on.rectangle")) { [weak self] _ in
                    self?.parent.onTapWord(picked)
                })
            }
            return UIMenu(children: actions + suggestedActions)
        }

        private static let letters: CharacterSet = CharacterSet.letters.union(CharacterSet(charactersIn: "-'’"))

        static func wordRange(in ns: NSString, at index: Int) -> NSRange? {
            func isLetter(_ i: Int) -> Bool {
                guard i >= 0, i < ns.length, let u = UnicodeScalar(ns.character(at: i)) else { return false }
                return letters.contains(u)
            }
            var start = index
            if !isLetter(start) { start -= 1 }
            guard isLetter(start) else { return nil }
            var end = start
            while isLetter(start - 1) { start -= 1 }
            while isLetter(end + 1) { end += 1 }
            let range = NSRange(location: start, length: end - start + 1)
            return range.length >= 2 ? range : nil
        }

        static func sentence(in text: NSString, at location: Int) -> String {
            let paragraph = text.paragraphRange(for: NSRange(location: location, length: 0))
            var found = ""
            text.enumerateSubstrings(in: paragraph, options: .bySentences) { sub, r, _, stop in
                if NSLocationInRange(location, r) {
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

/// Opens when a word is tapped in a passage or transcript.
struct WordSheet: View {
    let picked: PickedWord
    /// Timed mode: no meanings, like the exam.
    var hideMeaning = false
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @State private var result: ProgressStore.SaveWordResult?
    @State private var lookup: LookupTerm?

    var body: some View {
        let bank = content.bankWord(matching: picked.word)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(picked.word).font(.system(.title, design: .serif).weight(.bold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { SpeechPlayer.shared.speakNow(picked.word, voice: "gb-f") } label: {
                        Image(systemName: "speaker.wave.2.fill").font(.title3).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Hear the word")
                }
                if hideMeaning {
                    Text("Meanings are hidden in timed mode. Save the word and check it later.").font(.subheadline).foregroundStyle(Theme.soft)
                } else if let bank {
                    Text(bank.definition).fixedSize(horizontal: false, vertical: true)
                    ArabicText(text: bank.arabic)
                }
                if !picked.sentence.isEmpty {
                    Text(picked.sentence).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
                Button(saveTitle) { withAnimation { result = progress.saveWord(picked.word, context: picked.sentence, content: content) } }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(result != nil)
                    .opacity(result == nil ? 1 : 0.6)
                if !hideMeaning {
                    Button("Look up in the dictionary") { lookup = LookupTerm(term: picked.word) }.buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(20)
        }
        .screenBackground()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheet(item: $lookup) { DictionaryView(term: $0.term).ignoresSafeArea() }
        .sensoryFeedback(.success, trigger: result)
    }

    private var saveTitle: String {
        switch result {
        case nil: return "Save to Words"
        case .added?, .fromBank?: return "Saved"
        case .alreadySaved?: return "Already in your Words"
        case .invalid?: return "Can't save this"
        }
    }
}
