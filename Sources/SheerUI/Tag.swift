import SwiftUI

/// A short fact beside a row's title, with an optional dot for its category.
public struct Tag: View {
    private let title: Text
    private let dot: Color?
    @Environment(\.theme) private var theme
    @Environment(\.displayScale) private var displayScale

    public init(_ title: Text, dot: Color? = nil) {
        self.title = title
        self.dot = dot
    }

    public init(_ title: LocalizedStringKey, dot: Color? = nil) {
        self.init(Text(title), dot: dot)
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.radius.badge)
        HStack(spacing: theme.density.length(4)) {
            if let dot {
                Circle()
                    .fill(dot)
                    .frame(width: theme.density.length(6), height: theme.density.length(6))
                    .accessibilityHidden(true)
            }
            title
                .textRole(.rowMeta)
                .foregroundStyle(theme.palette.secondaryInk)
                .lineLimit(1)
        }
        .padding(.horizontal, theme.density.length(7))
        .padding(.vertical, theme.density.length(3))
        .frame(minHeight: theme.density.length(22))
        .background(theme.palette.group, in: shape)
        .overlay(shape.strokeBorder(theme.palette.hairline, lineWidth: 1 / displayScale))
    }
}
