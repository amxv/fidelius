import AppKit
import QuartzCore

final class SecretField: NSTextField {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private let editor = SecretEditor(frame: .zero)
    var isEmpty: Bool { editor.characters.isEmpty }
    var secret: String { String(editor.characters) }

    override class var cellClass: AnyClass? {
        get { SecretCell.self }
        set {}
    }

    fileprivate var fieldEditor: NSTextView { editor }

    private func configure() {
        editor.configureForSecrets()
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.masksToBounds = false
    }

    // Accessibility may read the mask and navigate the field. Direct value
    // writes would bypass the editor's secret replacement path.
    override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
        if selector == #selector(setAccessibilityValue(_:)) || selector == #selector(setAccessibilitySelectedText(_:)) {
            return false
        }
        return super.isAccessibilitySelectorAllowed(selector)
    }

    func setFocused(_ focused: Bool) {
        guard let layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.borderWidth = focused ? 2 : 0
        layer.borderColor = focused ? NSColor.controlAccentColor.cgColor : NSColor.clear.cgColor
        CATransaction.commit()
    }
}

private final class SecretCell: NSTextFieldCell {
    override func fieldEditor(for controlView: NSView) -> NSTextView? {
        (controlView as? SecretField)?.fieldEditor
    }
}

// NSSecureTextField enables Secure Event Input, preventing tools such as Raycast
// from recognizing a remapped modifier. Keep only bullets in AppKit's editor
// and cell so selection, accessibility and pasteboard export see no plaintext.
private final class SecretEditor: NSTextView {
    private(set) var characters: [Character] = []
    private var insertingMask = false

    func configureForSecrets() {
        isFieldEditor = true
        isRichText = false
        allowsUndo = false
        isAutomaticTextCompletionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        smartInsertDeleteEnabled = false
    }

    private func editRange(_ proposed: NSRange) -> NSRange {
        if proposed.location != NSNotFound { return proposed }
        return hasMarkedText() ? markedRange() : selectedRange()
    }

    private func replaceSecret(in range: NSRange, with text: String) -> String? {
        guard range.location <= characters.count, range.length <= characters.count - range.location else { return nil }
        characters.replaceSubrange(range.location..<NSMaxRange(range), with: text)
        return String(repeating: "•", count: text.count)
    }

    private func plainText(_ value: Any) -> String? {
        (value as? NSAttributedString)?.string ?? value as? String
    }

    override func insertText(_ value: Any, replacementRange: NSRange) {
        let range = editRange(replacementRange)
        guard let text = plainText(value), let mask = replaceSecret(in: range, with: text) else { return }
        insertingMask = true
        defer { insertingMask = false }
        super.insertText(mask, replacementRange: range)
    }

    override func setMarkedText(_ value: Any, selectedRange: NSRange, replacementRange: NSRange) {
        let range = editRange(replacementRange)
        guard let text = plainText(value),
              let selection = Range(selectedRange, in: text),
              let mask = replaceSecret(in: range, with: text) else { return }
        let maskedSelection = NSRange(
            location: text[..<selection.lowerBound].count,
            length: text[selection].count
        )
        insertingMask = true
        defer { insertingMask = false }
        super.setMarkedText(mask, selectedRange: maskedSelection, replacementRange: range)
    }

    override func shouldChangeText(in range: NSRange, replacementString text: String?) -> Bool {
        guard super.shouldChangeText(in: range, replacementString: text) else { return false }
        if insertingMask || text == nil { return true }
        // AppKit performs deletions directly. All insertions must pass through
        // the masking path above before the editor accepts them.
        return text == "" && replaceSecret(in: range, with: "") != nil
    }

    override func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    override func copy(_ sender: Any?) {}
    override func cut(_ sender: Any?) {}
}
