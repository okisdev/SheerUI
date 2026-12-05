#if os(macOS)
import AppKit
import SwiftUI

public struct CodeField: View {
    @Environment(\.theme) private var theme
    @Environment(\.displayScale) private var displayScale
    @Binding private var text: String
    private let placeholder: String
    private let hint: Text?
    private let error: String?

    public init(text: Binding<String>, placeholder: String = "", hint: Text? = nil, error: String? = nil) {
        _text = text
        self.placeholder = placeholder
        self.hint = hint
        self.error = error
    }

    public var body: some View {
        let inset = theme.density.length(Metrics.cardInset)
        let font = NSFont.monospacedSystemFont(ofSize: theme.type.body.size, weight: .regular)
        let shape = RoundedRectangle(cornerRadius: theme.radius.row)
        VStack(alignment: .leading, spacing: theme.density.length(Metrics.space6)) {
            CodeEditor(text: $text, placeholder: placeholder, error: error, font: font, inset: inset)
                .frame(height: height(font: font, inset: inset))
                .background(theme.palette.sheet)
                .clipShape(shape)
                .overlay { shape.strokeBorder(theme.palette.hairline, lineWidth: 1 / displayScale).allowsHitTesting(false) }
            if let error {
                Text(verbatim: error)
                    .textRole(.rowMeta)
                    .foregroundStyle(theme.palette.danger)
            }
            if let hint {
                hint.textRole(.rowMeta).foregroundStyle(theme.palette.secondaryInk)
            }
        }
    }

    private func height(font: NSFont, inset: CGFloat) -> CGFloat {
        let lineHeight = NSLayoutManager().defaultLineHeight(for: font)
        let minimum = 3 * lineHeight + 2 * inset
        let maximum = max(minimum, theme.density.length(Metrics.editorHeight))
        let lines = 1 + text.lazy.filter(\.isNewline).prefix(Int(ceil(maximum / lineHeight))).count
        return min(maximum, max(minimum, CGFloat(lines) * lineHeight + 2 * inset))
    }
}

private struct CodeEditor: NSViewRepresentable {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Binding var text: String
    let placeholder: String
    let error: String?
    let font: NSFont
    let inset: CGFloat

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.focusRingType = .none
        scroll.hasHorizontalScroller = true
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let editor = DocumentTextView()
        editor.isRichText = false
        editor.importsGraphics = false
        editor.allowsUndo = true
        editor.drawsBackground = false
        editor.focusRingType = .none
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isHorizontallyResizable = true
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width, .height]
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView = false
        editor.textContainer?.containerSize = editor.maxSize
        editor.textContainer?.lineFragmentPadding = 0
        scroll.documentView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? DocumentTextView else { return }
        editor.text = $text
        editor.isEditable = enabled
        editor.textContainerInset = NSSize(width: inset, height: inset)
        if editor.font != font { editor.font = font }
        editor.textColor = NSColor(theme.palette.ink)
        editor.insertionPointColor = NSColor(theme.palette.ink)
        if editor.string != text { editor.string = text }
        editor.placeholder = placeholder
        editor.placeholderColor = NSColor(theme.palette.tertiaryInk)
        editor.setAccessibilityPlaceholderValue(placeholder)
        editor.setAccessibilityHelp(error)
        editor.needsDisplay = true
    }
}

private final class DocumentTextView: NSTextView {
    var text: Binding<String>?
    var placeholder = ""
    var placeholderColor = NSColor.placeholderTextColor

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty, let font {
            (placeholder as NSString).draw(at: textContainerOrigin, withAttributes: [.font: font, .foregroundColor: placeholderColor])
        }
    }

    override func didChangeText() {
        super.didChangeText()
        text?.wrappedValue = string
    }

    override func insertTab(_ sender: Any?) {
        insertText("    ", replacementRange: selectedRange())
    }
}
#endif
