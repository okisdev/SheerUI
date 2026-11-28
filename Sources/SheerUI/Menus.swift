import SwiftUI

/// A control that opens a menu of the product's own under it: `Button`s and `Toggle`s become rows, a toggle that is on shows the selection fill, `MenuItem` adds a mark, a detail line or a trailing value, and `MenuDivider` parts groups. Choosing a row closes the menu.
public struct PopUpMenu<Label: View, Content: View>: View {
    let content: () -> Content
    let label: Label

    public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.content = content
        self.label = label()
    }

    public var body: some View {
        PopUpPanel(menu: true, content: content) { label }
    }
}

/// A round menu on the same soft fill as `CircleButtonStyle`, for sort, filter and More. Its title is the help tag and the VoiceOver
/// label.
public struct CircleMenu<Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: Text
    let systemImage: String
    var size: CGFloat
    let content: () -> Content
    @State private var hovering = false

    public init(title: Text, systemImage: String, size: CGFloat = Metrics.control, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.size = size
        self.content = content
    }

    public init(title: LocalizedStringKey, systemImage: String, size: CGFloat = Metrics.control, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: Text(title), systemImage: systemImage, size: size, content: content)
    }

    public var body: some View {
        PopUpMenu(content: content) {
            Image(systemName: systemImage)
                .font(.system(size: theme.density.dimension(size) * 0.42, weight: .medium))
                .foregroundStyle(theme.palette.ink)
                .frame(width: theme.density.dimension(size), height: theme.density.dimension(size))
                .background(theme.palette.controlFill(hovering: hovering), in: .circle)
                .contentShape(.circle)
                .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
        }
        .fixedSize()
        .onHover { hovering = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// A capsule naming what is chosen, whose menu holds the choices: the product's own control in place of a system pop up button.
public struct MenuCapsule<Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let current: Text
    var height: CGFloat
    let content: () -> Content
    @State private var hovering = false

    public init(_ current: Text, height: CGFloat = Metrics.rowControl, @ViewBuilder content: @escaping () -> Content) {
        self.current = current
        self.height = height
        self.content = content
    }

    public var body: some View {
        PopUpMenu(content: content) {
            HStack(spacing: theme.density.length(Metrics.space6)) {
                current.textRole(.body).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: theme.density.length(Metrics.smallGlyph), weight: .semibold))
                    .foregroundStyle(theme.palette.secondaryInk)
            }
            .foregroundStyle(theme.palette.ink)
            .padding(.horizontal, theme.density.length(Metrics.space12))
            .frame(height: theme.density.dimension(height))
            .background(theme.palette.controlFill(hovering: hovering), in: .capsule)
            .contentShape(.capsule)
            .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
        }
        .fixedSize()
        .onHover { hovering = $0 }
    }
}

/// A choice among a few values, shown as a capsule naming the chosen one; its menu lists them all with the chosen one selected.
public struct MenuPicker<Value: Hashable>: View {
    let title: Text
    let options: [(value: Value, title: Text)]
    @Binding var selection: Value

    public init(_ title: Text, options: [(value: Value, title: Text)], selection: Binding<Value>) {
        self.title = title
        self.options = options
        _selection = selection
    }

    public init(_ title: LocalizedStringKey, options: [(value: Value, title: LocalizedStringKey)], selection: Binding<Value>) {
        self.init(Text(title), options: options.map { ($0.value, Text($0.title)) }, selection: selection)
    }

    public var body: some View {
        MenuCapsule(options.first { $0.value == selection }?.title ?? Text(verbatim: "")) {
            ForEach(options.indices, id: \.self) { index in
                MenuItem(options[index].title, selected: options[index].value == selection) { selection = options[index].value }
            }
        }
        .accessibilityLabel(title)
    }
}
