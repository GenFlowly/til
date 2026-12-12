import SwiftUI
import UIKit

/// A growing, borderless text view for one bullet. UIKit-backed so the editor can react to
/// Return and to Backspace in an empty bullet, which SwiftUI's TextField does not report.
struct BulletTextView: UIViewRepresentable {
    let text: String
    let placeholder: String
    let isFocused: Bool
    let accessibilityLabel: String
    let identifier: String
    let tint: UIColor
    var onChange: (String) -> Void
    var onReturn: () -> Void
    var onEmptyBackspace: () -> Void
    var onFocus: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> BulletUITextView {
        let view = BulletUITextView()
        view.delegate = context.coordinator
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: BulletUITextView, context: Context) {
        context.coordinator.parent = self
        if view.text != text { view.text = text }
        view.placeholder = placeholder
        view.tintColor = tint
        view.accessibilityLabel = accessibilityLabel
        view.accessibilityIdentifier = identifier
        view.onEmptyBackspace = { context.coordinator.parent.onEmptyBackspace() }
        view.refreshPlaceholder()
        view.wantsFocus = isFocused
        if isFocused, !view.isFirstResponder {
            view.requestFocus()
        } else if !isFocused, view.isFirstResponder {
            DispatchQueue.main.async { if !view.wantsFocus { view.resignFirstResponder() } }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: BulletUITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 320
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: max(ceil(fitted.height), ceil(uiView.font?.lineHeight ?? 22)))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: BulletTextView
        init(_ parent: BulletTextView) { self.parent = parent }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            if text == "\n" {
                parent.onReturn()
                return false
            }
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            (textView as? BulletUITextView)?.refreshPlaceholder()
            parent.onChange(textView.text)
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused { parent.onFocus() }
        }
    }
}

final class BulletUITextView: UITextView {
    var onEmptyBackspace: (() -> Void)?
    private let placeholderLabel = UILabel()

    var placeholder: String {
        get { placeholderLabel.text ?? "" }
        set { placeholderLabel.text = newValue }
    }

    init() {
        super.init(frame: .zero, textContainer: nil)
        font = .preferredFont(forTextStyle: .body)
        adjustsFontForContentSizeCategory = true
        textColor = UIColor(resource: .textPrimary)
        backgroundColor = .clear
        isScrollEnabled = false
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
        autocapitalizationType = .sentences
        placeholderLabel.font = .preferredFont(forTextStyle: .body)
        placeholderLabel.adjustsFontForContentSizeCategory = true
        placeholderLabel.textColor = UIColor(resource: .textSecondary)
        placeholderLabel.isAccessibilityElement = false
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(placeholderLabel)
        NSLayoutConstraint.activate([
            placeholderLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            placeholderLabel.topAnchor.constraint(equalTo: topAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func refreshPlaceholder() { placeholderLabel.isHidden = !text.isEmpty }

    /// Set from SwiftUI state. Focus is applied as soon as the view can take it: a sheet that is
    /// still animating in has no window yet, and first-responder requests made then are dropped.
    var wantsFocus = false

    func requestFocus(attempt: Int = 0) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.wantsFocus, !self.isFirstResponder else { return }
            if self.window != nil, self.becomeFirstResponder() { return }
            if attempt < 20 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.requestFocus(attempt: attempt + 1) }
            }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, wantsFocus { requestFocus() }
    }

    override func deleteBackward() {
        if text.isEmpty {
            onEmptyBackspace?()
            return
        }
        super.deleteBackward()
    }
}
