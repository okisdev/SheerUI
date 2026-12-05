import SwiftUI

/// The rows of a sidebar, parted into groups by space and moved through with the arrow keys.
public struct SidebarList<Item: Hashable, Rows: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.sidebarHeaderCenter) private var headerCenter
    @Binding private var selection: Item
    @AppStorage("NSTableViewDefaultSizeMode") private var sizeMode = 2
    @FocusState private var focused: Bool
    private let order: [Item]
    private let rows: Rows

    public init(selection: Binding<Item>, order: [Item], @ViewBuilder rows: () -> Rows) {
        _selection = selection
        self.order = order
        self.rows = rows()
    }

    public var body: some View {
        let height = theme.density.length(SidebarScale(mode: sizeMode, theme: theme).height)
        ScrollView {
            VStack(alignment: .leading, spacing: theme.density.length(Metrics.space12)) {
                rows
            }
            .padding(.horizontal, theme.density.length(Metrics.space10))
            .padding(.top, Self.firstRowTop(headerCenter: headerCenter ?? theme.density.pageHeaderCenter, rowHeight: height))
            .padding(.bottom, theme.density.length(Metrics.space10))
        }
        .scrollIndicators(.never)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .simultaneousGesture(TapGesture().onEnded { focused = true })
        #if os(macOS)
        .onMoveCommand { direction in
            let next = Self.step(from: selection, in: order, direction: direction)
            guard next != selection else { return }
            selection = next
        }
        #endif
    }

    /// The first row lines up with the page header where it can, but never rises above `Metrics.sidebarTop`, so the window controls keep clear space under them.
    nonisolated static func firstRowTop(headerCenter: CGFloat, rowHeight: CGFloat) -> CGFloat {
        max(Metrics.sidebarTop - Metrics.titlebarHeight, headerCenter - rowHeight / 2)
    }

    #if os(macOS)
    nonisolated static func step(from selection: Item, in order: [Item], direction: MoveCommandDirection) -> Item {
        steppedSelection(from: selection, in: order, direction: direction, startAtEdge: false) ?? selection
    }
    #endif
}

#if os(macOS)
func steppedSelection<ID: Equatable>(from selection: ID?, in order: [ID], direction: MoveCommandDirection, startAtEdge: Bool = true) -> ID? {
    guard direction == .up || direction == .down else { return selection }
    guard let selection, let index = order.firstIndex(of: selection) else {
        guard startAtEdge else { return selection }
        return direction == .up ? order.last : order.first
    }
    return order[direction == .up ? max(0, index - 1) : min(order.count - 1, index + 1)]
}

#endif

/// The sizes a sidebar row takes from the Sidebar icon size chosen in System Settings > Appearance, as the system's own sidebars do.
struct SidebarScale {
    let font: Font
    let height: CGFloat

    init(mode: Int, theme: Theme) {
        let style: Font.TextStyle
        switch mode {
        case 1: (style, height) = (.subheadline, Metrics.rowControl)
        case 3: (style, height) = (.title3, Metrics.sidebarLargeRow)
        default: (style, height) = (.body, Metrics.sidebarRowHeight)
        }
        var role = theme.type.navigation
        let standard = Theme.standard.type.navigation
        if role.relativeTo == standard.relativeTo {
            role.relativeTo = style
            if role.size == standard.size { role.size = Theme.TypeScale.systemSize(style) }
        }
        font = theme.type.font(role)
    }
}

/// The look of a sidebar row without its action, so a button and a menu share it: a 22 wide leading column, the title, an optional trailing view, on a neutral fill while selected.
public struct SidebarRowLabel<Leading: View, Trailing: View>: View {
    @Environment(\.theme) private var theme
    let title: Text
    let selected: Bool
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing
    @AppStorage("NSTableViewDefaultSizeMode") private var sizeMode = 2

    public init(title: LocalizedStringKey, selected: Bool, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: Text(title), selected: selected, leading: leading, trailing: trailing)
    }

    public init(title: Text, selected: Bool, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.selected = selected
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        let length = theme.density.length
        let scale = SidebarScale(mode: sizeMode, theme: theme)
        HStack(spacing: length(Metrics.space8)) {
            leading
                .font(scale.font)
                .frame(width: length(Metrics.settingsIcon))
            title
                .font(scale.font)
                .lineLimit(1)
            Spacer(minLength: length(Metrics.space4))
            trailing.defaultTextRole(.navigation, theme: theme)
        }
        .foregroundStyle(RowSecondaryInk(resting: selected ? theme.palette.ink : nil))
        .fontWeight(theme.type.navigation.weight == .regular && selected ? .medium : theme.type.navigation.weight)
        .padding(.horizontal, length(Metrics.space10))
        .frame(height: length(scale.height))
        .modifier(RowSurface(selected: selected, radius: theme.radius.sidebarRow))
    }
}

extension SidebarRowLabel where Trailing == EmptyView {
    public init(title: LocalizedStringKey, selected: Bool, @ViewBuilder leading: () -> Leading) {
        self.init(title: Text(title), selected: selected, leading: leading) { EmptyView() }
    }

    public init(title: Text, selected: Bool, @ViewBuilder leading: () -> Leading) {
        self.init(title: title, selected: selected, leading: leading) { EmptyView() }
    }
}

/// A row in a window sidebar: an icon column and the title, on a neutral fill while selected, with an optional trailing view such as a status dot.
public struct SidebarRow<Trailing: View>: View {
    let title: Text
    let systemImage: String
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let trailing: Trailing

    public init(
        title: LocalizedStringKey, systemImage: String, selected: Bool, action: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(title: Text(title), systemImage: systemImage, selected: selected, action: action, trailing: trailing)
    }

    public init(title: Text, systemImage: String, selected: Bool, action: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.systemImage = systemImage
        self.selected = selected
        self.action = action
        self.trailing = trailing()
    }

    public var body: some View {
        Button(action: action) {
            SidebarRowLabel(title: title, selected: selected) {
                Image(systemName: systemImage)
            } trailing: {
                trailing
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension SidebarRow where Trailing == EmptyView {
    public init(title: LocalizedStringKey, systemImage: String, selected: Bool, action: @escaping () -> Void) {
        self.init(title: Text(title), systemImage: systemImage, selected: selected, action: action) { EmptyView() }
    }

    public init(title: Text, systemImage: String, selected: Bool, action: @escaping () -> Void) {
        self.init(title: title, systemImage: systemImage, selected: selected, action: action) { EmptyView() }
    }
}

extension EnvironmentValues {
    /// How far below the sidebar's top the content's page header is centred, in the content's density, so the sidebar's first row lines up with it whatever density the sidebar itself uses.
    @Entry var sidebarHeaderCenter: CGFloat?
}
