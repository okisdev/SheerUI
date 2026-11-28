import AppKit
import SwiftUI

public struct TabStripItem<ID: Hashable>: Identifiable {
    public let id: ID
    public var title: Text
    public var systemImage: String?
    public var closable: Bool

    public init(id: ID, title: Text, systemImage: String? = nil, closable: Bool = true) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.closable = closable
    }

    public init(id: ID, title: LocalizedStringKey, systemImage: String? = nil, closable: Bool = true) {
        self.init(id: id, title: Text(title), systemImage: systemImage, closable: closable)
    }
}

public struct TabStrip<ID: Hashable, Leading: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace
    private let items: [TabStripItem<ID>]
    @Binding private var selection: ID
    private let close: (ID) -> Void
    private let leading: Leading

    public init(_ items: [TabStripItem<ID>], selection: Binding<ID>, close: @escaping (ID) -> Void, @ViewBuilder leading: () -> Leading) {
        self.items = items
        _selection = selection
        self.close = close
        self.leading = leading()
    }

    /// A divider parts two tabs only where neither is selected, so the selected tab's own shape is the only edge around it.
    static func showsDivider(before index: Int, in ids: [ID], selection: ID) -> Bool {
        index > 0 && index < ids.count && ids[index] != selection && ids[index - 1] != selection
    }

    static func tabWidth(available: CGFloat, count: Int, spacing: CGFloat) -> CGFloat {
        guard count > 0 else { return 0 }
        let share = (available - CGFloat(count - 1) * spacing) / CGFloat(count)
        return min(220, max(120, share))
    }

    public var body: some View {
        let spacing = theme.density.length(Metrics.space4)
        HStack(spacing: theme.density.length(Metrics.space8)) {
            leading.fixedSize(horizontal: true, vertical: false)
            GeometryReader { geometry in
                let width = Self.tabWidth(available: geometry.size.width, count: items.count, spacing: spacing)
                ScrollViewReader { scroll in
                    ScrollView(.horizontal) {
                        HStack(spacing: spacing) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                StripTab(
                                    item: item, selected: selection == item.id, namespace: namespace, select: { selection = item.id }, close: { close(item.id) }
                                )
                                .overlay(alignment: .leading) {
                                    if Self.showsDivider(before: index, in: items.map(\.id), selection: selection) {
                                        TabDivider().offset(x: -spacing / 2 - 0.5)
                                    }
                                }
                                .transition(TabWidthTransition(width: width))
                            }
                        }
                        .frame(minWidth: geometry.size.width, minHeight: geometry.size.height, alignment: .leading)
                        .background { WindowDragArea() }
                        .animation(theme.motion.easeOut(theme.motion.fold, reduceMotion: reduceMotion), value: items.map(\.id))
                        .animation(theme.motion.easeOut(theme.motion.fold, reduceMotion: reduceMotion), value: selection)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                    .onChange(of: selection, initial: true) { _, id in scroll.scrollTo(id) }
                    .onChange(of: geometry.size.width) { scroll.scrollTo(selection) }
                }
            }
        }
        .padding(.horizontal, theme.density.length(Metrics.space8))
        .frame(height: Metrics.titlebarHeight)
        .background { WindowDragArea() }
    }
}

extension TabStrip where Leading == EmptyView {
    public init(_ items: [TabStripItem<ID>], selection: Binding<ID>, close: @escaping (ID) -> Void) {
        self.init(items, selection: selection, close: close) { EmptyView() }
    }
}

private struct TabWidthTransition: Transition {
    let width: CGFloat

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .frame(width: phase.isIdentity ? width : 0, alignment: .leading)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

private struct StripTab<ID: Hashable>: View {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var enabled
    let item: TabStripItem<ID>
    let selected: Bool
    let namespace: Namespace.ID
    let select: () -> Void
    let close: () -> Void

    var body: some View {
        let length = theme.density.length
        let closeTitle = Text("Close Tab", bundle: .module)
        Button(action: select) {
            HStack(spacing: length(Metrics.space6)) {
                if let image = item.systemImage {
                    Image(systemName: image)
                }
                item.title.lineLimit(1)
            }
            .font(theme.type.font(theme.type.navigation))
            .foregroundStyle(RowSecondaryInk(resting: selected ? theme.palette.ink : nil))
            .padding(.leading, length(Metrics.space10))
            .padding(.trailing, length(item.closable ? Metrics.space28 : Metrics.space10))
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .frame(height: length(Metrics.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityActions {
            if item.closable { Button(action: close) { closeTitle } }
        }
        .overlay(alignment: .trailing) {
            if item.closable {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(theme.type.font(theme.type.caption))
                        .foregroundStyle(theme.palette.secondaryInk)
                        .frame(width: length(Metrics.space24), height: length(Metrics.control))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(closeTitle)
                .help(closeTitle)
                .modifier(RowCommandVisibility(commands: true, active: selected))
            }
        }
        .clipped()
        .modifier(RowSurface(selected: selected, radius: theme.radius.row, namespace: namespace, sheet: true))
        .overlay {
            if item.closable && enabled {
                MiddleClickTarget(action: close)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct MiddleClickTarget: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> Target { Target() }

    func updateNSView(_ view: Target, context: Context) { view.action = action }

    final class Target: NSView {
        var action: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent, event.type == .otherMouseDown, event.buttonNumber == 2 else { return nil }
            return super.hitTest(point)
        }

        override func otherMouseDown(with event: NSEvent) {}

        override func otherMouseUp(with event: NSEvent) {
            if event.buttonNumber == 2, bounds.contains(convert(event.locationInWindow, from: nil)) { action?() }
        }
    }
}

private struct TabDivider: View {
    @Environment(\.theme) private var theme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(theme.palette.hairline.opacity(2))
            .frame(width: 1 / displayScale, height: theme.density.length(14))
            .accessibilityHidden(true)
    }
}
