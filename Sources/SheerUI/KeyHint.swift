import SwiftUI

extension EnvironmentValues {
    /// Set by a capsule that ends in a hint, so the hint takes the capsule's shape and sits as far from its end as from its top.
    @Entry var keyHintInCapsule = false
}

/// The keys beside a command, in the order a Mac menu shows them.
public struct KeyHint: View {
    private let key: KeyEquivalent
    private let modifiers: EventModifiers
    @Environment(\.theme) private var theme

    public init(_ key: KeyEquivalent, modifiers: EventModifiers = .command) {
        self.key = key
        self.modifiers = modifiers
    }

    @Environment(\.keyHintInCapsule) private var inCapsule

    public var body: some View {
        let side = theme.density.length(16)
        Text(verbatim: Self.glyphs(for: key, modifiers: modifiers))
            .textRole(.caption)
            .foregroundStyle(theme.palette.tertiaryInk)
            .padding(.horizontal, theme.density.length(inCapsule ? 5 : 4))
            .padding(.vertical, inCapsule ? 0 : theme.density.length(1))
            .frame(minWidth: inCapsule ? side : nil, minHeight: inCapsule ? side : nil)
            .background(theme.palette.control, in: inCapsule ? AnyShape(Capsule()) : AnyShape(.rect(cornerRadius: theme.radius.badge)))
            .fixedSize()
    }

    nonisolated static func glyphs(for key: KeyEquivalent, modifiers: EventModifiers) -> String {
        parts(for: key, modifiers: modifiers).joined()
    }

    /// The modifier glyphs in menu order, then the key's own glyph.
    nonisolated static func parts(for key: KeyEquivalent, modifiers: EventModifiers) -> [String] {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("⌃") }
        if modifiers.contains(.option) { parts.append("⌥") }
        if modifiers.contains(.capsLock) { parts.append("⇪") }
        if modifiers.contains(.shift) { parts.append("⇧") }
        if modifiers.contains(.command) { parts.append("⌘") }
        return parts + [keyGlyph(key)]
    }

    nonisolated private static func keyGlyph(_ key: KeyEquivalent) -> String {
        #if os(macOS)
        if let scalar = key.character.unicodeScalars.first {
            let code = Int(scalar.value)
            let first = NSEvent.SpecialKey.f1.rawValue
            if (first...NSEvent.SpecialKey.f35.rawValue).contains(code) { return "F" + String(code - first + 1) }
        }
        #endif
        let glyph =
            switch key {
            case .upArrow: "↑"
            case .downArrow: "↓"
            case .leftArrow: "←"
            case .rightArrow: "→"
            case .escape: "⎋"
            case .delete: "⌫"
            case .deleteForward: "⌦"
            case .home: "↖"
            case .end: "↘"
            case .pageUp: "⇞"
            case .pageDown: "⇟"
            case .clear: "⌧"
            case .tab: "⇥"
            case .space: "␣"
            case .return: "↩"
            case "\u{3}": "⌤"
            case "\u{19}": "⇤"
            default: key.character.uppercased()
            }
        return glyph
    }
}
