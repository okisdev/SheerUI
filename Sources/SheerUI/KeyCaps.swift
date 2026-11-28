import SwiftUI

/// A keyboard shortcut written out as keys, each on a cap of its own, for a page that teaches shortcuts. Beside a command use `KeyHint`, which takes less room.
public struct KeyCaps: View {
    private let keys: [String]
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel

    public init(_ key: KeyEquivalent, modifiers: EventModifiers = .command) {
        keys = KeyHint.parts(for: key, modifiers: modifiers)
    }

    /// Keys given as their glyphs, for a gesture no single shortcut names, such as the arrow keys.
    public init(glyphs: [String]) {
        keys = glyphs
    }

    public var body: some View {
        let side = theme.density.length(20)
        HStack(spacing: theme.density.length(3)) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(verbatim: key)
                    .textRole(.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.secondaryInk)
                    .padding(.horizontal, theme.density.length(5))
                    .frame(minWidth: side, minHeight: side)
                    .background(theme.palette.control, in: .rect(cornerRadius: theme.radius.badge, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: theme.radius.badge, style: .continuous)
                            .strokeBorder(theme.palette.hairline, lineWidth: pixel)
                    }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: keys.joined(separator: " ")))
    }
}
