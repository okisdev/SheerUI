import SwiftUI

extension EnvironmentValues {
    /// The selected sidebar page's name, set by the shell so a page's header leads with it without the page restating it.
    @Entry public var pageTitle = Text(verbatim: "")
    /// Views the shell puts beside the page's name, such as tabs for related lists.
    @Entry public var pageAccessory: AnyView?
    /// Leaves an opened row for its list; nil in a detail window, which has no list.
    @Entry public var detailBack: (() -> Void)?
    /// Whether a detail fills its own window, whose controls sit at the header's leading edge.
    @Entry public var detailInWindow = false
    @Entry var listRowDisclosure: Binding<Bool>?
    @Entry var listRowReservesDisclosure = false
    @Entry var listRowNested = false
    @Entry fileprivate var selectedListRowID: AnyHashable?
    @Entry fileprivate var marksListSelection = true
    @Entry fileprivate var listRowsUseAnyHashableIDs = false
}

/// Whether a page shows an opened row in place of its list, so a container holding the page can step its own chrome aside.
extension View {
    /// Draws the list rows inside in the compact size, as nested rows and small surfaces such as a popover use.
    public func compactListRows() -> some View {
        environment(\.listRowNested, true)
    }
}

public struct PageShowsDetail: PreferenceKey {
    public static let defaultValue = false
    public static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct DisclosurePresence: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// A page of rows on the sheet: its header (name, count, commands, search), then the rows. Opening a row replaces the list with that row's detail in place, and the name in the detail's header leads back; the list keeps its search and scroll underneath.
public struct ListPage<Commands: View, Rows: View, Detail: View>: View {
    @Environment(\.theme) private var theme
    var meta: Text?
    var search: Binding<String>?
    var searchPrompt: Text?
    var showsDetail = false
    var back: () -> Void = {}
    @ViewBuilder let commands: Commands
    @ViewBuilder let rows: Rows
    @ViewBuilder let detail: Detail
    @Environment(\.pageTitle) private var title

    public init(
        meta: Text? = nil, search: Binding<String>? = nil, searchPrompt: Text? = nil, showsDetail: Bool = false,
        back: @escaping () -> Void = {}, @ViewBuilder commands: () -> Commands, @ViewBuilder rows: () -> Rows, @ViewBuilder detail: () -> Detail
    ) {
        self.meta = meta
        self.search = search
        self.searchPrompt = searchPrompt
        self.showsDetail = showsDetail
        self.back = back
        self.commands = commands()
        self.rows = rows()
        self.detail = detail()
    }

    public var body: some View {
        DrillStack(showsDetail: showsDetail, back: back) {
            rows
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .floatingBarRoom(density: theme.density)
        } detail: {
            detail
                .environment(\.detailBack, back)
                .environment(\.collectsDrillHeader, true)
        }
        .overlayPreferenceValue(DrillHeaderKey.self, alignment: .top) { reported in
            let detailHeader = showsDetail ? reported : nil
            if !showsDetail || detailHeader != nil {
                FloatingGroup {
                    PageHeader(
                        title: detailHeader?.title ?? title, subject: detailHeader?.subject, artwork: detailHeader?.artwork,
                        meta: showsDetail ? nil : meta, back: detailHeader?.back ?? back
                    ) {
                        if let detailHeader {
                            detailHeader.trailing
                        } else {
                            commands
                            if let search {
                                CapsuleSearchField(prompt: searchPrompt ?? Text(String(localized: "Search", bundle: .module)), text: search)
                            }
                        }
                    }
                    .transformEnvironment(\.self) { values in
                        if let detailHeader {
                            values = detailHeader.environment
                            values.collectsDrillHeader = false
                            values.onFloatingBar = true
                        }
                    }
                }
                .environment(\.onFloatingBar, true)
            }
        }
        .transformPreference(DrillHeaderKey.self) { $0 = nil }
        .modifier(DrillScope(value: showsDetail, showsDetail: showsDetail))
    }
}

extension ListPage where Commands == EmptyView {
    public init(
        meta: Text? = nil, search: Binding<String>? = nil, searchPrompt: Text? = nil, showsDetail: Bool = false,
        back: @escaping () -> Void = {}, @ViewBuilder rows: () -> Rows, @ViewBuilder detail: () -> Detail
    ) {
        self.init(
            meta: meta, search: search, searchPrompt: searchPrompt, showsDetail: showsDetail, back: back, commands: { EmptyView() }, rows: rows, detail: detail)
    }
}

extension ListPage where Detail == EmptyView {
    /// A page of rows that open nothing in place, such as items that open in their own windows.
    public init(
        meta: Text? = nil, search: Binding<String>? = nil, searchPrompt: Text? = nil, @ViewBuilder commands: () -> Commands,
        @ViewBuilder rows: () -> Rows
    ) {
        self.init(meta: meta, search: search, searchPrompt: searchPrompt, commands: commands, rows: rows, detail: { EmptyView() })
    }
}

/// The rows of a page: a scrolling column of groups whose text lines up with the header. A grouped list or a `.cards` form inside one joins its scroll and inset as more groups.
public struct GroupedList<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    /// A list that moves a selection builds its groups up front, so the keyboard can scroll to a row in a group not yet on screen; the rows inside each group stay lazy.
    private var selectable = false

    @Environment(\.inGroupedList) private var nested

    /// A list's groups inset their rows already, so a row such as `EmptyLine` does not inset itself again.
    public var body: some View {
        list.environment(\.insideCard, true)
    }

    @ViewBuilder private var list: some View {
        if nested {
            VStack(alignment: .leading, spacing: theme.density.length(Metrics.space18)) { content }
        } else {
            scroll {
                if selectable {
                    VStack(alignment: .leading, spacing: theme.density.length(Metrics.space18)) { content }
                } else {
                    LazyVStack(alignment: .leading, spacing: theme.density.length(Metrics.space18)) { content }
                }
            }
        }
    }

    /// Moves through row IDs in display order. Mark the current row with `ListRow(selected:)` to scroll it into view and open it with Return.
    /// For data driven groups, use each row's `Identifiable.id` in `selection` and `order`. Use `AnyHashable` to wrap IDs of different types.
    public func selection<ID: Hashable>(_ selection: Binding<ID?>, order: [ID]) -> some View {
        var list = self
        list.selectable = true
        return list.modifier(GroupedListSelection(selection: selection, order: order))
    }

    private func scroll(@ViewBuilder groups: () -> some View) -> some View {
        ScrollView {
            groups()
                .environment(\.inGroupedList, true)
                .padding(.horizontal, theme.density.length(Metrics.pageInset))
                .padding(.top, theme.density.length(Metrics.space4))
                .padding(.bottom, theme.density.length(Metrics.space24))
        }
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgesUnderBars()
    }
}

private struct SelectedRowActions: PreferenceKey {
    let open: (() -> Void)?
    let disclosure: Binding<Bool>?

    static var defaultValue: Self? { nil }
    static func reduce(value: inout Self?, nextValue: () -> Self?) { value = nextValue() ?? value }
}

private struct GroupedListSelection<ID: Hashable>: ViewModifier {
    @Binding var selection: ID?
    let order: [ID]
    @FocusState private var focused: Bool
    @State private var keyboarding = false

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .environment(\.selectedListRowID, selection.map { AnyHashable($0) })
                #if os(macOS)
            .environment(\.marksListSelection, keyboarding)
                #endif
                .environment(\.listRowsUseAnyHashableIDs, ID.self == AnyHashable.self)
                .backgroundPreferenceValue(SelectedRowActions.self) { actions in
                    Color.clear
                        .focusable()
                        .focused($focused)
                        .focusEffectDisabled()
                        #if os(macOS)
                    .onMoveCommand { direction in
                        if let disclosure = actions?.disclosure, direction == .left || direction == .right {
                            disclosure.wrappedValue = direction == .right
                            return
                        }
                        keyboarding = true
                        let next = steppedSelection(from: selection, in: order, direction: direction)
                        if selection != next { selection = next }
                    }
                        #endif
                        .onKeyPress(.return) {
                            guard let selection, order.contains(selection), let open = actions?.open else { return .ignored }
                            open()
                            return .handled
                        }
                }
                .transformPreference(SelectedRowActions.self) { $0 = nil }
                .simultaneousGesture(
                    TapGesture().onEnded {
                        focused = true
                        keyboarding = false
                    }
                )
                .onContinuousHover { phase in
                    if case .active = phase, keyboarding { keyboarding = false }
                }
                .onChange(of: selection, initial: true) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
        }
    }
}

/// A group of rows under an optional title, count, and trailing command.
public struct ListGroup<Trailing: View, Content: View>: View {
    @Environment(\.theme) private var theme
    var title: Text?
    var count: Int?
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content
    @State private var reservesDisclosure = false

    public init(title: Text? = nil, count: Int? = nil, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title
        self.count = count
        self.trailing = trailing()
        self.content = content()
    }

    public init(title: LocalizedStringKey, count: Int? = nil, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.init(title: Text(title), count: count, trailing: trailing, content: content)
    }

    @_disfavoredOverload
    public init(title: String? = nil, count: Int? = nil, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.init(title: title.map { Text(verbatim: $0) }, count: count, trailing: trailing, content: content)
    }

    public var body: some View {
        let length = theme.density.length
        VStack(alignment: .leading, spacing: length(Metrics.space8)) {
            if let title {
                HStack(spacing: length(Metrics.space6)) {
                    title.foregroundStyle(theme.palette.ink)
                    if let count { Text(count, format: .number).foregroundStyle(theme.palette.tertiaryInk).monospacedDigit() }
                    Spacer(minLength: length(Metrics.space8))
                    trailing
                }
                .font(theme.type.sectionFont)
                .frame(height: length(Metrics.rowControl))
                #if os(iOS)
                // On a phone a group's name starts where its rows' content starts, as a card's name does.
                .padding(.horizontal, theme.groups == .card ? length(Metrics.cardInset) : 0)
                #endif
                .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row
                        if row.id != rows.last?.id {
                            ListRowSeparator()
                        }
                    }
                }
            }
            .padding(theme.groups == .card ? length(Metrics.space2) : 0)
            .background(theme.groups == .card ? theme.palette.group : .clear, in: .rect(cornerRadius: theme.radius.group, style: .continuous))
            .environment(\.listRowReservesDisclosure, reservesDisclosure)
            .onPreferenceChange(DisclosurePresence.self) { reservesDisclosure = $0 }
        }
    }
}

/// A row that holds rows of its own. A chevron at its leading edge turns as it opens; its children appear beneath it, indented so their dots line up with its title, in the compact row size along a guide line, so they read as part of it rather than as more of the list. Sibling rows in the same group keep the chevron's column so every dot stays on one line.
public struct DisclosureRow<Row: View, Children: View>: View {
    @Environment(\.theme) private var theme
    @Binding var isExpanded: Bool
    @State private var leading = StateDot.size
    let row: Row
    let children: Children
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isExpanded: Binding<Bool>, @ViewBuilder row: () -> Row, @ViewBuilder children: () -> Children) {
        _isExpanded = isExpanded
        self.row = row()
        self.children = children()
    }

    public var body: some View {
        let length = theme.density.length
        VStack(alignment: .leading, spacing: 0) {
            row
                .environment(\.listRowDisclosure, $isExpanded.animation(reduceMotion ? nil : .spring(duration: theme.motion.fold * 1.5, bounce: 0)))
                .onPreferenceChange(ListRowLeading.self) { leading = $0 }
            if isExpanded {
                VStack(alignment: .leading, spacing: 0) { children }
                    .environment(\.listRowDisclosure, nil)
                    .environment(\.listRowReservesDisclosure, false)
                    .environment(\.listRowNested, true)
                    .padding(.leading, length(Metrics.disclosureColumn) + theme.density.dimension(leading) + 2 * length(Metrics.space12))
                    .overlay(alignment: .topLeading) {
                        Rectangle()
                            .fill(theme.palette.hairline)
                            .frame(width: 1)
                            .padding(.leading, length(Metrics.space10) + length(Metrics.disclosureColumn) / 2)
                            .padding(.bottom, length(Metrics.nestedRowHeight) / 2)
                    }
                    .padding(.bottom, length(Metrics.space4))
                    .transition(.opacity)
            }
        }
        .background(isExpanded ? theme.palette.group.opacity(0.025 / 0.035) : .clear, in: .rect(cornerRadius: theme.radius.row))
        .clipShape(.rect(cornerRadius: theme.radius.row).inset(by: theme.groups == .plain ? -Metrics.space8 : 0))
        .preference(key: DisclosurePresence.self, value: true)
    }
}

extension ListGroup where Trailing == EmptyView {
    public init(_ title: Text? = nil, count: Int? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, count: count, trailing: { EmptyView() }, content: content)
    }

    public init(_ title: LocalizedStringKey, count: Int? = nil, @ViewBuilder content: () -> Content) {
        self.init(Text(title), count: count, content: content)
    }

    @_disfavoredOverload
    public init(_ title: String? = nil, count: Int? = nil, @ViewBuilder content: () -> Content) {
        self.init(title.map { Text(verbatim: $0) }, count: count, content: content)
    }
}

extension ListGroup {
    /// A group built from its rows' data rather than from a run of views. A group given its data
    /// counts itself and builds only the rows the person can see, which is what a list of every
    /// process or package needs: the eager form resolves every row on every change.
    public init<Data: RandomAccessCollection, Row: View>(
        _ title: Text? = nil,
        _ data: Data,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder row: @escaping (Data.Element) -> Row
    ) where Data.Element: Identifiable, Content == LazyRows<Data, Row> {
        self.init(title: title, count: data.count, trailing: trailing) {
            LazyRows(data: data, row: row)
        }
    }

    public init<Data: RandomAccessCollection, Row: View>(
        _ title: LocalizedStringKey,
        _ data: Data,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder row: @escaping (Data.Element) -> Row
    ) where Data.Element: Identifiable, Content == LazyRows<Data, Row> {
        self.init(Text(title), data, trailing: trailing, row: row)
    }

    @_disfavoredOverload
    public init<Data: RandomAccessCollection, Row: View>(
        _ title: String? = nil,
        _ data: Data,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder row: @escaping (Data.Element) -> Row
    ) where Data.Element: Identifiable, Content == LazyRows<Data, Row> {
        self.init(title.map { Text(verbatim: $0) }, data, trailing: trailing, row: row)
    }
}

extension ListGroup where Trailing == EmptyView {
    public init<Data: RandomAccessCollection, Row: View>(
        _ title: Text? = nil,
        _ data: Data,
        @ViewBuilder row: @escaping (Data.Element) -> Row
    ) where Data.Element: Identifiable, Content == LazyRows<Data, Row> {
        self.init(title, data, trailing: { EmptyView() }, row: row)
    }

    public init<Data: RandomAccessCollection, Row: View>(
        _ title: LocalizedStringKey,
        _ data: Data,
        @ViewBuilder row: @escaping (Data.Element) -> Row
    ) where Data.Element: Identifiable, Content == LazyRows<Data, Row> {
        self.init(Text(title), data, row: row)
    }

    @_disfavoredOverload
    public init<Data: RandomAccessCollection, Row: View>(
        _ title: String? = nil,
        _ data: Data,
        @ViewBuilder row: @escaping (Data.Element) -> Row
    ) where Data.Element: Identifiable, Content == LazyRows<Data, Row> {
        self.init(title.map { Text(verbatim: $0) }, data, row: row)
    }
}

private extension Identifiable {
    var anyHashableID: AnyHashable { AnyHashable(id) }
}

private struct ListRowSeparator: View {
    @Environment(\.theme) private var theme

    var body: some View {
        switch theme.groups {
        case .card:
            Rectangle()
                .fill(theme.palette.hairline)
                .frame(height: 1)
                .padding(.horizontal, theme.density.length(Metrics.space12))
        case .plain:
            Color.clear.frame(height: Metrics.space2)
        }
    }
}

/// The rows of a data driven `ListGroup`. It parts its own rows, because a group that let the
/// group part them would have to resolve every row to count them and would never stay lazy.
public struct LazyRows<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    @Environment(\.listRowsUseAnyHashableIDs) private var useAnyHashableIDs
    let data: Data
    @ViewBuilder let row: (Data.Element) -> Row

    public var body: some View {
        LazyVStack(spacing: 0) {
            if useAnyHashableIDs {
                ForEach(data, id: \.anyHashableID, content: listRow)
            } else {
                ForEach(data, content: listRow)
            }
        }
    }

    private func listRow(_ element: Data.Element) -> some View {
        VStack(spacing: 0) {
            if element.id != data.first?.id {
                ListRowSeparator()
            }
            row(element)
        }
    }
}

/// One meta line where rows would be, such as when a search matches nothing; on a phone, the one line of an empty card.
public struct EmptyLine: View {
    @Environment(\.theme) private var theme
    @Environment(\.insideCard) private var insideCard
    let text: Text

    public init(text: Text) {
        self.text = text
    }

    public init(text: LocalizedStringKey) {
        self.init(text: Text(text))
    }

    public var body: some View {
        #if os(iOS)
        // On a phone the line stands where a card's rows would be, as tall as a row; a card insets it, elsewhere it insets itself.
        text.textRole(.rowMeta).foregroundStyle(theme.palette.secondaryInk).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, 3)
            .padding(.horizontal, insideCard ? 0 : theme.density.length(Metrics.pageInset))
        #else
        text
            .textRole(.rowMeta)
            .foregroundStyle(theme.palette.secondaryInk)
            .padding(.horizontal, theme.density.length(Metrics.pageInset))
            .padding(.vertical, theme.density.length(Metrics.space8))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #endif
    }
}

/// A filled dot beside its state word. The word is what VoiceOver reads.
/// The width of a row's leading artwork or dot, so a disclosure can line its children up under the row's title.
struct ListRowLeading: PreferenceKey {
    static let defaultValue = StateDot.size
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

public struct StateDot: View {
    @Environment(\.theme) private var theme
    nonisolated static let size = Metrics.stateDot
    let color: Color

    public init(color: Color) {
        self.color = color
    }

    public var body: some View {
        Image(systemName: "circle.fill")
            .font(.system(size: theme.density.length(Self.size)))
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

public enum ListRowRole: Sendable, Equatable {
    case item, button, `static`

    func fill(for interaction: RowInteraction, selected: Bool, in palette: Theme.Palette) -> Color {
        switch self {
        case .item where selected: palette.selected
        case .item, .button, .static: .clear
        }
    }
}

/// A collection item, action, or informational row with a standard label or custom content.
public struct ListRow<Trailing: View, Actions: View>: View {
    public typealias Role = ListRowRole

    @Environment(\.theme) private var theme
    private enum Content {
        case standard(dot: Color?, artwork: Artwork?, title: String, meta: String, metaIsError: Bool, truncation: Text.TruncationMode, trailing: Trailing)
        case custom(Trailing)
    }

    private let content: Content
    let role: Role
    private let selected: Bool
    private let open: (() -> Void)?
    @ViewBuilder let actions: Actions
    @Environment(\.listRowDisclosure) private var disclosure
    @Environment(\.listRowReservesDisclosure) private var reservesDisclosure
    @Environment(\.listRowNested) private var nested
    @Environment(\.selectedListRowID) private var selectedID
    @Environment(\.marksListSelection) private var marksSelection

    public init(
        dot: Color? = nil, artwork: Artwork? = nil, title: String, meta: String, metaIsError: Bool = false, truncation: Text.TruncationMode = .tail,
        role: Role = .item, selected: Bool = false, open: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder actions: () -> Actions
    ) {
        self.content = .standard(
            dot: dot, artwork: artwork, title: title, meta: meta, metaIsError: metaIsError, truncation: truncation, trailing: trailing())
        self.role = role
        self.selected = selected
        self.open = open
        self.actions = actions()
    }

    public init(
        role: Role = .item, selected: Bool = false, open: (() -> Void)? = nil, @ViewBuilder content: () -> Trailing,
        @ViewBuilder actions: () -> Actions
    ) {
        self.content = .custom(content())
        self.role = role
        self.selected = selected
        self.open = open
        self.actions = actions()
    }

    private var primary: (() -> Void)? {
        guard role != .static else { return nil }
        return open ?? disclosure.map { binding in { binding.wrappedValue.toggle() } }
    }

    public var body: some View {
        let isSelected = role == .item && selected
        let margin = theme.groups == .card ? theme.density.length(Metrics.space14) : 0
        let row =
            rowContent
            .modifier(RowSurface(selected: isSelected && marksSelection, radius: theme.radius.row, listRole: role))
            .padding(.horizontal, margin - Metrics.space8)
            .background {
                if isSelected, let selectedID { Color.clear.id(selectedID) }
            }
            .preference(key: SelectedRowActions.self, value: isSelected && selectedID != nil ? SelectedRowActions(open: primary, disclosure: disclosure) : nil)
            .accessibilityElement(children: role == .static ? .contain : .combine)
            .accessibilityActions { if role == .item { actions } }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityValue(
                disclosure.map {
                    $0.wrappedValue ? Text(String(localized: "Expanded", bundle: .module)) : Text(String(localized: "Collapsed", bundle: .module))
                }
                    ?? Text(verbatim: "")
            )
        if let primary, role == .button {
            row.onTapGesture(perform: primary)
                .focusable(interactions: .activate)
                .focusEffectDisabled()
                .onKeyPress(.return) {
                    primary(); return .handled
                }
                .onKeyPress(.space) {
                    primary(); return .handled
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, primary)
        } else if let primary {
            row.onTapGesture(perform: primary)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, primary)
        } else {
            row.accessibilityRemoveTraits(role == .static ? .isButton : [])
        }
    }

    @ViewBuilder var rowContent: some View {
        let length = theme.density.length
        HStack(spacing: length(Metrics.space12)) {
            if let disclosure, role != .static {
                Button {
                    disclosure.wrappedValue.toggle()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: length(Metrics.disclosureGlyph), weight: .semibold))
                        .foregroundStyle(RowSecondaryInk())
                        .rotationEffect(.degrees(disclosure.wrappedValue ? 90 : 0))
                        .frame(width: length(Metrics.disclosureColumn), height: length(Metrics.disclosureColumn))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(disclosure.wrappedValue ? String(localized: "Collapse", bundle: .module) : String(localized: "Expand", bundle: .module))
                .accessibilityLabel(
                    disclosure.wrappedValue ? String(localized: "Collapse", bundle: .module) : String(localized: "Expand", bundle: .module))
            } else if reservesDisclosure || disclosure != nil {
                Color.clear.frame(width: length(Metrics.disclosureColumn), height: 1)
            }
            Group(subviews: actions.buttonStyle(.circle(size: Metrics.rowControl))) { commands in
                let hasActions = role == .item && !commands.isEmpty
                rowLabel(hasActions: hasActions)
                    .environment(\.rowHasCommands, hasActions)
                    .overlay(alignment: .trailing) {
                        if hasActions {
                            HStack(spacing: length(Metrics.space6)) { ForEach(commands) { $0 } }
                                .background { Rectangle().fill(.black).blendMode(.destinationOut) }
                                .modifier(RowCommandVisibility(commands: true))
                        }
                    }
                    .compositingGroup()
            }
        }
        .padding(.horizontal, Metrics.space8)
        .frame(minHeight: nested ? length(Metrics.nestedRowHeight) : length(Metrics.listRowHeight))
    }

    @ViewBuilder private func rowLabel(hasActions: Bool) -> some View {
        let length = theme.density.length
        switch content {
        case .standard(let dot, let artwork, let title, let meta, let metaIsError, let truncation, let trailing):
            HStack(spacing: length(Metrics.space12)) {
                Group {
                    if let artwork {
                        ArtworkView(artwork, size: nested ? Metrics.nestedRowArtwork : Metrics.rowArtwork, badge: dot)
                            .drillElement(.artwork)
                    } else if let dot {
                        StateDot(color: dot)
                    }
                }
                .preference(
                    key: ListRowLeading.self, value: artwork != nil ? (nested ? Metrics.nestedRowArtwork : Metrics.rowArtwork) : StateDot.size)
                VStack(alignment: .leading, spacing: length(nested ? Metrics.space2 : Metrics.space3)) {
                    Text(title)
                        .foregroundStyle(theme.palette.ink)
                        .font(nested ? theme.type.font(.rowTitle, standardStyle: .callout) : theme.type.font(theme.type.rowTitle))
                        .lineLimit(1)
                        .truncationMode(truncation)
                        .drillElement(.title)
                    if !meta.isEmpty {
                        Text(meta)
                            .textRole(.rowMeta)
                            .foregroundStyle(metaIsError ? AnyShapeStyle(theme.palette.danger) : AnyShapeStyle(RowSecondaryInk()))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: length(Metrics.space8))
                trailing
                    .defaultTextRole(.rowTitle, theme: theme)
                    .foregroundStyle(RowSecondaryInk())
                    .modifier(RowCommandVisibility(commands: false, hasActions: hasActions))
            }
        case .custom(let content):
            HStack(spacing: length(Metrics.space12)) { content }
                .textRole(.rowTitle)
                .foregroundStyle(theme.palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension ListRow where Actions == EmptyView {
    public init(
        dot: Color? = nil, artwork: Artwork? = nil, title: String, meta: String, metaIsError: Bool = false, truncation: Text.TruncationMode = .tail,
        role: Role = .item, selected: Bool = false, open: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            dot: dot, artwork: artwork, title: title, meta: meta, metaIsError: metaIsError, truncation: truncation, role: role, selected: selected, open: open,
            trailing: trailing,
            actions: { EmptyView() })
    }

    public init(role: Role = .item, selected: Bool = false, open: (() -> Void)? = nil, @ViewBuilder content: () -> Trailing) {
        self.init(role: role, selected: selected, open: open, content: content, actions: { EmptyView() })
    }
}

extension ListRow {
    public init(
        dot: Color?, artwork: Artwork?, title: String, meta: String, metaIsError: Bool, truncation: Text.TruncationMode,
        selected: Bool, open: (() -> Void)?, @ViewBuilder trailing: () -> Trailing, @ViewBuilder actions: () -> Actions
    ) {
        self.init(
            dot: dot, artwork: artwork, title: title, meta: meta, metaIsError: metaIsError, truncation: truncation, role: .item, selected: selected, open: open,
            trailing: trailing, actions: actions)
    }

    public init(selected: Bool, open: (() -> Void)?, @ViewBuilder content: () -> Trailing, @ViewBuilder actions: () -> Actions) {
        self.init(role: .item, selected: selected, open: open, content: content, actions: actions)
    }
}

extension ListRow where Actions == EmptyView {
    public init(
        dot: Color?, artwork: Artwork?, title: String, meta: String, metaIsError: Bool, truncation: Text.TruncationMode,
        selected: Bool, open: (() -> Void)?, @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            dot: dot, artwork: artwork, title: title, meta: meta, metaIsError: metaIsError, truncation: truncation, role: .item, selected: selected, open: open,
            trailing: trailing)
    }

    public init(selected: Bool, open: (() -> Void)?, @ViewBuilder content: () -> Trailing) {
        self.init(role: .item, selected: selected, open: open, content: content)
    }
}

extension EnvironmentValues {
    @Entry var rowHasCommands = false
}

private struct RowTrailing: ViewModifier {
    @Environment(\.rowHasCommands) private var hasCommands

    func body(content: Content) -> some View {
        content.modifier(RowCommandVisibility(commands: false, hasActions: hasCommands))
    }
}

extension View {
    /// Marks a custom row's trailing values, such as its time and tags, so they give way as one to the row's commands on hover instead of being cut by them.
    public func rowTrailing() -> some View {
        modifier(RowTrailing())
    }

    /// A glyph button among a row's commands, drawn as the row's round commands are: the name is its help tag and its accessibility label.
    public func rowGlyph(_ name: Text) -> some View {
        self.labelStyle(.iconOnly)
            .help(name)
            .accessibilityLabel(name)
    }

    public func rowGlyph(_ name: LocalizedStringKey) -> some View {
        rowGlyph(Text(name))
    }
}
