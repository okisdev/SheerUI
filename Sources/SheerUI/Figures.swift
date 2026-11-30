import SwiftUI

public struct Figures<Content: View>: View {
    @Environment(\.theme) private var theme
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        LazyVGrid(
            columns: [
                GridItem(.adaptive(minimum: theme.density.length(Metrics.figureWidth)), spacing: theme.density.length(Metrics.space24), alignment: .topLeading)
            ], alignment: .leading, spacing: theme.density.length(Metrics.space16)
        ) {
            content
        }
    }
}

public struct Figure: View {
    private let label: Text
    private let value: Text
    private let detail: Text?
    private let warning: Bool
    private let action: (() -> Void)?

    public init(label: Text, value: Text, detail: Text? = nil, warning: Bool = false, action: (() -> Void)? = nil) {
        self.label = label
        self.value = value
        self.detail = detail
        self.warning = warning
        self.action = action
    }

    public init(label: LocalizedStringKey, value: Text, detail: Text? = nil, warning: Bool = false, action: (() -> Void)? = nil) {
        self.init(label: Text(label), value: value, detail: detail, warning: warning, action: action)
    }

    public var body: some View {
        if let action {
            Button(action: action) {
                FigureContent(label: label, value: value, detail: detail, warning: warning)
            }
            .buttonStyle(FigureButtonStyle())
        } else {
            FigureContent(label: label, value: value, detail: detail, warning: warning)
        }
    }
}

private struct FigureContent: View {
    @Environment(\.theme) var theme
    let label: Text
    let value: Text
    let detail: Text?
    let warning: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: theme.density.length(Metrics.space3)) {
            label.textRole(.rowMeta).foregroundStyle(RowSecondaryInk())
            value
                .font(theme.type.fixedFont(.figure, size: Theme.standard.type.figure.size))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(warning ? theme.palette.warning : theme.palette.ink)
            if let detail {
                detail.textRole(.rowMeta).foregroundStyle(RowSecondaryInk())
            }
        }
        .lineLimit(1)
        .padding(theme.density.length(Metrics.space10))
        .frame(minWidth: theme.density.length(Metrics.figureWidth), maxWidth: .infinity, alignment: .topLeading)
        .contentShape(.rect(cornerRadius: theme.radius.row))
        .accessibilityElement(children: .combine)
    }
}

private struct FigureButtonStyle: ButtonStyle {
    @Environment(\.theme) var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.rowInteraction, RowInteraction(hovering: hovering && enabled, pressed: configuration.isPressed))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .onHover { hovering = $0 }
            .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
    }
}
