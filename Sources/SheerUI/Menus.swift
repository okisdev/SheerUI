import SwiftUI

#if os(macOS)

extension View {
    func menuRowsAcceptKeys(_ enabled: Bool) -> some View {
        transformEnvironment(\.menuNavigator) { if !enabled { $0 = nil } }
            .id(enabled)
    }
}

/// A control that opens a menu of the product's own under it: `Button`s and `Toggle`s become rows, a toggle that is on shows the selection fill, `MenuItem` adds a mark, a detail line or a trailing value, and `MenuDivider` parts groups. Choosing a row closes the menu.
public struct PopUpMenu<Label: View, Content: View>: View {
    let content: () -> Content
    let label: Label

    public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.content = content
        self.label = label()
    }

    public var body: some View {
        trigger.buttonStyle(.plain)
    }

    var trigger: some View {
        PopUpTrigger(menu: true, content: content, label: label)
    }
}

public struct CircleMenu<Content: View>: View {
    let title: Text
    let systemImage: String
    var size: CGFloat
    let content: () -> Content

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
        }
        .trigger
        .buttonStyle(.circle(size: size))
        .fixedSize()
        .help(title)
        .accessibilityLabel(title)
    }
}

/// A capsule naming what is chosen, whose menu holds the choices: the product's own control in place of a system pop up button.
public struct MenuCapsule<Content: View>: View {
    let current: Text
    var height: CGFloat?
    let content: () -> Content

    /// With no `height`, the capsule matches its neighbours: a header control's height on a floating page header, a row control's elsewhere.
    public init(_ current: Text, height: CGFloat? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.current = current
        self.height = height
        self.content = content
    }

    public var body: some View {
        PopUpMenu(content: content) {
            MenuCapsuleLabel(current: current, height: height)
        }
        .fixedSize()
    }
}

struct MenuCapsuleLabel: View {
    let current: Text
    var height: CGFloat?
    var accessoryWidth: CGFloat = 0
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.onFloatingBar) private var onFloatingBar
    @State private var hovering = false

    var body: some View {
        HStack(spacing: theme.density.length(Metrics.space6)) {
            current.textRole(.body).lineLimit(1)
            if accessoryWidth == 0 {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: theme.density.length(Metrics.smallGlyph), weight: .semibold))
                    .foregroundStyle(theme.palette.secondaryInk)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(theme.palette.ink)
        .padding(.leading, theme.density.length(Metrics.space12))
        .padding(.trailing, accessoryWidth > 0 ? accessoryWidth : theme.density.length(Metrics.space12))
        .frame(height: theme.density.dimension(height ?? (onFloatingBar ? Metrics.control : Metrics.rowControl)))
        .controlGround(theme.palette.controlFill(hovering: hovering), in: .capsule)
        .contentShape(.capsule)
        .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
        .onHover { hovering = $0 }
    }
}
#endif

/// A choice among a few values, shown as the chosen one; its menu lists them all with the chosen one selected. On the Mac it is a
/// capsule; on a phone it is the value in secondary ink beside the row's label, as a settings row shows it.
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

    private var current: Text { options.first { $0.value == selection }?.title ?? Text(verbatim: "") }

    public var body: some View {
        #if os(macOS)
        MenuCapsule(current) {
            ForEach(options.indices, id: \.self) { index in
                MenuItem(options[index].title, selected: options[index].value == selection) { selection = options[index].value }
            }
        }
        .accessibilityLabel(title)
        #else
        Menu {
            Picker(selection: $selection) {
                ForEach(options.indices, id: \.self) { index in
                    options[index].title.tag(options[index].value)
                }
            } label: {
                title
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: Metrics.space4) {
                current.lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(.secondary)
            .contentShape(.rect)
        }
        .accessibilityLabel(title)
        .accessibilityValue(current)
        #endif
    }
}
