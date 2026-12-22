import SwiftUI
import UIKit

/// The words of a step whose ingredient is being chosen, and where they are on the text.
struct StepWord: Identifiable, Equatable {
    let range: NSRange
    let word: String
    let rect: CGRect
    var id: Int { range.location }
}

/// A step's text while it is edited, with its ingredients and appliances marked right in it. A tap
/// on a mark asks to change it; any other selected words get "Leagă ingredient" in the edit menu.
struct StepTextView: UIViewRepresentable {
    @Binding var text: String
    let marks: [StepMark]
    let label: String
    /// The keyboard is, or should be, on this step.
    let typing: Bool
    let onTyping: (Bool) -> Void
    let onWord: (StepWord) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        // Never while the keyboard is still composing a letter.
        if view.markedTextRange == nil {
            if view.text != text { view.text = text }
            coordinator.style(view)
        }
        view.accessibilityLabel = label
        if typing != view.isFirstResponder {
            // After this update: the keyboard's callbacks change the draft.
            DispatchQueue.main.async { [weak view] in
                guard let view, coordinator.parent.typing != view.isFirstResponder else { return }
                if coordinator.parent.typing { view.becomeFirstResponder() } else { view.resignFirstResponder() }
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let fit = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: fit.height.rounded(.up))
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: StepTextView
        private var styled: (text: String, marks: [StepMark], size: CGFloat)?

        init(_ parent: StepTextView) { self.parent = parent }

        /// Colours the marks in place, so the cursor and the selection stay where they are.
        func style(_ view: UITextView) {
            let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: view.traitCollection)
            if let styled, styled.text == view.text, styled.marks == parent.marks, styled.size == font.pointSize { return }
            let plain: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(Theme.text)]
            let marked: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: font.pointSize, weight: .semibold),
                .backgroundColor: UIColor(Theme.accent.opacity(0.2)),
            ]
            let storage = view.textStorage
            storage.beginEditing()
            storage.setAttributes(plain, range: NSRange(location: 0, length: storage.length))
            for mark in parent.marks where NSMaxRange(mark.range) <= storage.length { storage.addAttributes(marked, range: mark.range) }
            storage.endEditing()
            view.typingAttributes = plain
            view.invalidateIntrinsicContentSize()
            styled = (text: view.text ?? "", marks: parent.marks, size: font.pointSize)
            view.accessibilityCustomActions = parent.marks.map { mark in action(for: mark.range, in: view) }
        }

        private func action(for range: NSRange, in view: UITextView) -> UIAccessibilityCustomAction {
            let word = Self.word(range, in: view)
            return UIAccessibilityCustomAction(name: "Schimbă ingredientul: \(word)") { [weak self, weak view] _ in
                guard let self, let view else { return false }
                self.choose(range, in: view)
                return true
            }
        }

        private static func word(_ range: NSRange, in view: UITextView) -> String {
            let text = (view.text ?? "") as NSString
            return NSMaxRange(range) <= text.length ? text.substring(with: range) : ""
        }

        private static func textRange(_ range: NSRange, in view: UITextView) -> UITextRange? {
            guard let from = view.position(from: view.beginningOfDocument, offset: range.location),
                  let to = view.position(from: from, offset: range.length) else { return nil }
            return view.textRange(from: from, to: to)
        }

        private func choose(_ range: NSRange, in view: UITextView) {
            let word = Self.word(range, in: view)
            guard !word.isEmpty, let place = Self.textRange(range, in: view) else { return }
            parent.onWord(StepWord(range: range, word: word, rect: view.firstRect(for: place)))
        }

        private func mark(at point: CGPoint, in view: UITextView) -> StepMark? {
            parent.marks.first { mark in
                guard let place = Self.textRange(mark.range, in: view) else { return false }
                return view.selectionRects(for: place).contains { $0.rect.insetBy(dx: -3, dy: -5).contains(point) }
            }
        }

        // MARK: Taps on a mark

        @objc func tapped(_ tap: UITapGestureRecognizer) {
            guard let view = tap.view as? UITextView, let mark = mark(at: tap.location(in: view), in: view) else { return }
            choose(mark.range, in: view)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let view = recognizer.view as? UITextView else { return false }
            return mark(at: touch.location(in: view), in: view) != nil
        }

        /// A tap on a mark does not bring up the keyboard; with the keyboard already up it also moves the cursor.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UITapGestureRecognizer && other.view === recognizer.view && recognizer.view?.isFirstResponder == false
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            recognizer.view?.isFirstResponder == true
        }

        // MARK: Typing

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            textView.invalidateIntrinsicContentSize()
        }

        func textViewDidBeginEditing(_ textView: UITextView) { parent.onTyping(true) }
        func textViewDidEndEditing(_ textView: UITextView) { parent.onTyping(false) }

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard let words = RecipeText.words(in: textView.text ?? "", range) else { return nil }
            let link = UIAction(title: "Leagă ingredient", image: UIImage(systemName: "link")) { [weak self, weak textView] _ in
                guard let self, let textView else { return }
                self.choose(words, in: textView)
            }
            return UIMenu(children: [link] + suggestedActions)
        }
    }
}

/// What a word of a step can stand for, right under it: the recipe's ingredients, then the appliances.
struct StepWordMenu: View {
    let draft: RecipeDraft
    let stepID: UUID
    let word: StepWord
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let choices = draft.linkableLines
        let linked = draft.linkedLines(word, step: stepID)
        let rows = choices.count + (linked.isEmpty ? 0 : 1)
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(choices.enumerated()), id: \.offset) { item in
                    choice(item.element, on: linked.contains(item.element), linked: linked)
                }
                if !linked.isEmpty { clear(linked) }
            }
            .padding(.horizontal, 18)
        }
        .frame(width: 290, height: min(CGFloat(rows) * 48, 360))
        .background(Theme.surface)
        .presentationCompactAdaptation(.popover)
    }

    private func choice(_ line: String, on: Bool, linked: [String]) -> some View {
        Button {
            Haptics.select()
            // "Toate celelalte ingrediente" stands for several; a plain word for one.
            if RecipeText.standsForMany(word.word) {
                draft.link(word, to: draft.linkableLines.filter { ($0 == line) != linked.contains($0) }, step: stepID)
            } else {
                draft.link(word, to: [line], step: stepID)
                dismiss()
            }
        } label: {
            HStack(spacing: 12) {
                Text(Self.title(line)).font(.ktBody).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent) }
            }
            .padding(.vertical, 6)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 0.5) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func clear(_ linked: [String]) -> some View {
        let tool = linked.contains { RecipeText.stepTools.contains($0) }
        return Button {
            Haptics.select()
            draft.link(word, to: [], step: stepID)
            dismiss()
        } label: {
            Text(tool ? "Nu e nevoie" : "Nu e ingredient")
                .font(.ktBody).foregroundStyle(Theme.danger)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private static func title(_ line: String) -> String { line.prefix(1).uppercased() + line.dropFirst() }
}
