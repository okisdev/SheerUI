import SwiftUI

/// Commands a view inside a page sends up to the end of the page's header row, because the page, not the view, owns that row.
public struct PageCommandsKey: PreferenceKey {
    public static var defaultValue: PageCommands? { nil }
    public static func reduce(value: inout PageCommands?, nextValue: () -> PageCommands?) { value = PageCommands(value, nextValue()) }
}

public struct PageCommands: Equatable {
    public let view: AnyView
    public static func == (lhs: Self, rhs: Self) -> Bool { false }

    /// Both sets of commands in order, or whichever exists.
    init?(_ first: PageCommands?, _ second: PageCommands?) {
        switch (first, second) {
        case (nil, nil): return nil
        case (let only?, nil), (nil, let only?): view = only.view
        case (let first?, let second?):
            view = AnyView(PairedCommands(first: first.view, second: second.view))
        }
    }

    init(view: AnyView) { self.view = view }
}

extension View {
    /// Puts these commands at the trailing end of the header of the page that holds this view, as round glyphs.
    public func pageCommands<Commands: View>(@ViewBuilder _ commands: () -> Commands) -> some View {
        let sent = PageCommands(view: AnyView(commands()))
        return transformPreference(PageCommandsKey.self) { $0 = PageCommands($0, sent) }
    }
}

private nonisolated struct PairedCommands: View {
    @Environment(\.theme) var theme
    let first: AnyView
    let second: AnyView

    var body: some View {
        HStack(spacing: theme.density.length(Metrics.space8)) {
            first
            second
        }
    }
}

/// A page on the sheet: its header written into the sheet (name, count, then the commands of the page and of whatever view inside
/// it sends some), then the content.
public struct Page<Commands: View, Content: View>: View {
    @Environment(\.theme) private var theme
    let title: Text
    var meta: Text?
    @ViewBuilder let commands: Commands
    @ViewBuilder let content: Content

    public init(title: Text, meta: Text? = nil, @ViewBuilder commands: () -> Commands, @ViewBuilder content: () -> Content) {
        self.title = title
        self.meta = meta
        self.commands = commands()
        self.content = content()
    }

    public var body: some View {
        DrillStack(showsDetail: false, back: {}) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .floatingBarRoom(density: theme.density)
        } detail: {
            EmptyView()
        }
        .defaultTextRole(.body, theme: theme)
        .overlayPreferenceValue(PageCommandsKey.self, alignment: .top) { sent in
            FloatingGroup {
                PageHeader(title: title, meta: meta) {
                    commands
                    sent?.view
                }
            }
            .environment(\.onFloatingBar, true)
        }
    }
}

extension Page where Commands == EmptyView {
    public init(title: Text, meta: Text? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, meta: meta, commands: { EmptyView() }, content: content)
    }
}

/// A page whose rows open in place of it: the opened row's view replaces the list, the header turns into the path back (the page's
/// name, then the row's), and Escape or Command [ steps back. The list stays alive underneath with its scroll and search.
public struct DrillPage<Route: Hashable, Commands: View, Root: View, Detail: View>: View {
    @Environment(\.theme) private var theme
    let title: Text
    var meta: Text?
    @Binding var path: [Route]
    let subject: (Route) -> Text
    @ViewBuilder let commands: Commands
    @ViewBuilder let root: Root
    let detail: (Route) -> Detail
    let artwork: (Route) -> Artwork?

    public init(
        title: Text, meta: Text? = nil, path: Binding<[Route]>, subject: @escaping (Route) -> Text, artwork: @escaping (Route) -> Artwork? = { _ in nil },
        @ViewBuilder commands: () -> Commands,
        @ViewBuilder root: () -> Root, @ViewBuilder detail: @escaping (Route) -> Detail
    ) {
        self.title = title
        self.meta = meta
        _path = path
        self.artwork = artwork
        self.subject = subject
        self.commands = commands()
        self.root = root()
        self.detail = detail
    }

    private func back() { if !path.isEmpty { path.removeLast() } }

    public var body: some View {
        let opened = path.last
        let icon = opened.flatMap(artwork)
        let target = DrillTarget(id: opened.map { AnyHashable($0) }, artwork: icon)
        DrillStack(showsDetail: opened != nil, back: back, target: target) {
            root
        } detail: {
            if let opened { detail(opened) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .floatingBarRoom(density: theme.density)
        .defaultTextRole(.body, theme: theme)
        .overlayPreferenceValue(PageCommandsKey.self, alignment: .top) { sent in
            FloatingGroup {
                PageHeader(title: title, subject: opened.map(subject), artwork: icon, meta: opened == nil ? meta : nil, back: { path.removeAll() }) {
                    if opened == nil { commands }
                    sent?.view.id(opened)
                }
            }
            .environment(\.drillID, target?.id)
            .environment(\.onFloatingBar, true)
        }
        .modifier(DrillScope(value: path, showsDetail: opened != nil))
    }
}

extension DrillPage where Commands == EmptyView {
    public init(
        title: Text, meta: Text? = nil, path: Binding<[Route]>, subject: @escaping (Route) -> Text, artwork: @escaping (Route) -> Artwork? = { _ in nil },
        @ViewBuilder root: () -> Root,
        @ViewBuilder detail: @escaping (Route) -> Detail
    ) {
        self.init(title: title, meta: meta, path: path, subject: subject, artwork: artwork, commands: { EmptyView() }, root: root, detail: detail)
    }
}
