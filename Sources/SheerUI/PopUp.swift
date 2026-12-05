#if os(macOS)
import AppKit
import SwiftUI

extension EnvironmentValues {
    /// Closes the pop up this view sits in; outside one it does nothing.
    @Entry public var dismissPopUp: @MainActor () -> Void = {}
    @Entry var menuNavigator: MenuNavigator?
    @Entry var popUpPlacement = PopUpPlacement()
}

/// Where a control's panel opens: `nil` sides are chosen by the room around the control.
struct PopUpPlacement: Equatable {
    var edge: VerticalEdge?
    var alignment: HorizontalEdge?
}

extension View {
    /// Opens the pop ups of the controls inside on the control's `edge`, with the panel's `alignment` edge on the control's, so `.bottom` and `.leading` open downward and to the trailing side. A `nil` keeps the default for that axis, and the panel still turns to the other side when the screen has no room on the chosen one.
    public func popUpPlacement(edge: VerticalEdge? = nil, alignment: HorizontalEdge? = nil) -> some View {
        environment(\.popUpPlacement, PopUpPlacement(edge: edge, alignment: alignment))
    }
}

/// The row the keyboard is on in an open pop up. Rows enter themselves with their place on screen, so the arrow keys follow the order the person sees, and hovering a row moves the keyboard there too.
@MainActor @Observable final class MenuNavigator {
    struct Entry {
        var top: CGFloat
        var activate: @MainActor () -> Void
    }

    private(set) var highlighted: UUID?
    private(set) var byKeyboard = false
    @ObservationIgnored private var entries: [UUID: Entry] = [:]

    func enter(_ id: UUID, _ entry: Entry) { entries[id] = entry }

    func leave(_ id: UUID) {
        entries[id] = nil
        if highlighted == id { highlighted = nil }
    }

    func highlight(_ id: UUID?) {
        highlighted = id
        byKeyboard = false
    }

    @discardableResult func move(_ step: Int) -> Bool {
        let order = entries.sorted { $0.value.top < $1.value.top }.map(\.key)
        guard !order.isEmpty else { return false }
        byKeyboard = true
        if let highlighted, let index = order.firstIndex(of: highlighted) {
            self.highlighted = order[(index + step + order.count) % order.count]
        } else {
            highlighted = step > 0 ? order.first : order.last
        }
        return true
    }

    func activate() -> Bool {
        guard let highlighted, let entry = entries[highlighted] else { return false }
        entry.activate()
        return true
    }
}

/// A control that opens a panel of the product's own under it, such as a picker with a calendar, drawn on the sheet with the card's corners, hairline and shadow.
///
/// The panel is a child window, so it may reach past the window's edge, and it opens above the control when there is no room below. A click outside it, Escape or `dismissPopUp` closes it; the arrow keys move between its menu rows and Return chooses one. Its content gets the control's environment.
public struct PopUpPanel<Label: View, Content: View>: View {
    let content: () -> Content
    let label: Label

    public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.content = content
        self.label = label()
    }

    public var body: some View {
        PopUpTrigger(menu: false, content: content, label: label)
            .buttonStyle(.plain)
    }
}

struct PopUpTrigger<Label: View, Content: View>: View {
    let menu: Bool
    let content: () -> Content
    let label: Label
    @State private var presenter = PopUpPresenter()
    @Environment(\.self) private var environment

    var body: some View {
        Button(action: toggle) { label }
            .defaultTextRole(.body, theme: environment.theme)
            .background(PopUpAnchorView(presenter: presenter))
            .accessibilityAddTraits(.isButton)
    }

    private func toggle() {
        presenter.toggle(environment: environment, menu: menu, content: content)
    }
}

/// The panel's ground: the sheet with the card's corners, and in a menu the rows' styles and inset.
private struct PopUpSurface<Content: View>: View {
    let menu: Bool
    let presentation: PopUpPresentation
    let content: Content
    @Environment(\.theme) private var theme
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PopUpPresenter.radius(theme), style: .continuous)
        Group {
            if menu {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(subviews: content) { MenuContentRow(content: $0) }
                }
                .buttonStyle(MenuButtonStyle())
                .toggleStyle(MenuToggleStyle())
                .labelStyle(MenuLabelStyle())
                .padding(PopUpPresenter.inset)
                .frame(minWidth: 200, maxWidth: 340, alignment: .leading)
                .fixedSize()
            } else {
                content
            }
        }
        .clipShape(shape)
        .containerShape(shape)
        .floatingSurface(shape, opaque: true, shadow: 18)
        .padding(PopUpPresenter.shadowRoom)
        .scaleEffect(presentation.shown || presentation.animation == nil ? 1 : 0.97, anchor: .top)
        .opacity(presentation.shown ? 1 : 0)
        .accessibilityElement(children: .contain)
        .accessibilityFocused($focused)
        .accessibilityHidden(!presentation.shown)
        .onChange(of: presentation.shown, initial: true) { _, shown in focused = shown }
    }
}

/// A command in a menu: a row of its own with an optional mark before the title and a value or key after it. Plain `Button`s and `Toggle`s in a `PopUpMenu` take the same row.
public struct MenuItem<Leading: View, Trailing: View>: View {
    let title: Text
    var detail: Text?
    var selected: Bool
    var role: ButtonRole?
    var closes: Bool
    let action: () -> Void
    let leading: Leading
    let trailing: Trailing

    public init(
        _ title: Text, detail: Text? = nil, selected: Bool = false, role: ButtonRole? = nil, closes: Bool = true, action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading = { EmptyView() }, @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.detail = detail
        self.selected = selected
        self.role = role
        self.closes = closes
        self.action = action
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        MenuRow(selected: selected, destructive: role == .destructive, closes: closes, action: action) {
            HStack(spacing: 10) {
                leading
                VStack(alignment: .leading, spacing: 1) {
                    title.lineLimit(1)
                    if let detail { detail.textRole(.rowMeta).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 12)
                trailing.textRole(.rowMeta).foregroundStyle(.secondary)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel(title)
        .accessibilityValue(detail ?? Text(verbatim: ""))
    }
}

public struct MenuNote: View {
    private let text: Text

    public init(_ text: Text) { self.text = text }

    public init(_ text: LocalizedStringKey) { self.init(Text(text)) }

    public var body: some View {
        text
            .textRole(.rowMeta)
            .foregroundStyle(.secondary)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PopUpPresenter.rowPadding)
    }
}

/// The line between groups of a menu, with room above and below so a highlighted row never meets it.
public struct MenuDivider: View {
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel

    public init() {}

    public var body: some View {
        Rectangle()
            .fill(theme.palette.hairline)
            .frame(height: pixel)
            .padding(.horizontal, 8)
            .padding(.vertical, PopUpPresenter.inset)
            .accessibilityHidden(true)
    }
}

/// A row in a menu: the hover fill while the pointer or keyboard is on it, the selection fill when it is the current choice, and the panel closes once it acts.
struct MenuButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MenuRow(selected: false, destructive: configuration.role == .destructive, closes: true, action: configuration.trigger) { configuration.label }
    }
}

struct MenuToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        MenuRow(selected: configuration.isOn, destructive: false, closes: true, action: { configuration.isOn.toggle() }) { configuration.label }
    }
}

struct MenuLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon.foregroundStyle(.secondary).frame(width: 18)
            configuration.title
        }
    }
}

private struct MenuRow<Label: View>: View {
    let selected: Bool
    let destructive: Bool
    let closes: Bool
    let action: () -> Void
    @ViewBuilder let label: Label
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.dismissPopUp) private var dismiss
    @Environment(\.menuNavigator) private var navigator
    @State private var id = UUID()
    @State private var current = CurrentAction()
    @State private var hovering = false

    var body: some View {
        let highlighted = enabled && (hovering || navigator?.highlighted == id)
        let activate: @MainActor () -> Void = { [enabled, action, closes, dismiss] in
            guard enabled else { return }
            action()
            if closes { dismiss() }
        }
        let _ = current.run = activate
        label
            .textRole(.body)
            .foregroundStyle(!enabled ? theme.palette.tertiaryInk : destructive ? theme.palette.danger : theme.palette.ink)
            .frame(maxWidth: .infinity, minHeight: theme.density.length(28), alignment: .leading)
            .padding(.horizontal, PopUpPresenter.rowPadding)
            .padding(.vertical, theme.density.length(4))
            .concentricBackground(selected ? theme.palette.selected : highlighted ? theme.palette.hover : .clear, radius: theme.radius.row)
            .contentShape(.rect)
            .onHover { inside in
                hovering = inside
                if inside { navigator?.highlight(id) }
            }
            .onTapGesture(perform: activate)
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).minY
            } action: { top in
                if enabled { navigator?.enter(id, .init(top: top, activate: { [current] in current.run() })) } else { navigator?.leave(id) }
            }
            .onDisappear { navigator?.leave(id) }
            .background(ScrollIntoView(active: navigator?.byKeyboard == true && navigator?.highlighted == id))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, activate)
            .preference(key: MenuActions.self, value: [current])
    }

}

private struct MenuActions: PreferenceKey {
    static var defaultValue: [CurrentAction] { [] }
    static func reduce(value: inout [CurrentAction], nextValue: () -> [CurrentAction]) { value += nextValue() }
}

private struct MenuContentRow: View {
    let content: Subview
    @State private var actions: [CurrentAction] = []

    var body: some View {
        content
            .modifier(accessibility)
            .onPreferenceChange(MenuActions.self) { actions = $0 }
    }

    private var accessibility: AccessibilityAttachmentModifier {
        if actions.count == 1, let action = actions.first {
            return content.accessibilityAction(.default) { action.run() }.modifier
        }
        return content.accessibilityHidden(false, isEnabled: false).modifier
    }
}

/// Scrolls a row the keyboard moved to into view when it sits in a scrolling list, such as a long font list.
private struct ScrollIntoView: NSViewRepresentable {
    let active: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        if active { view.scrollToVisible(view.bounds) }
    }
}

/// The row's action as of its latest body, so Return runs what a click would.
@MainActor private final class CurrentAction: Equatable {
    nonisolated static func == (lhs: CurrentAction, rhs: CurrentAction) -> Bool { lhs === rhs }
    var run: @MainActor () -> Void = {}
}

@MainActor @Observable private final class PopUpPresentation {
    let navigator = MenuNavigator()
    let animation: Animation?
    private(set) var shown = false

    init(animation: Animation?) { self.animation = animation }

    func open() {
        withAnimation(animation) { shown = true }
    }

    func close(completion: @escaping () -> Void) {
        withAnimation(animation, completionCriteria: .removed) {
            shown = false
        } completion: {
            completion()
        }
    }
}

/// Opens and closes one control's panel.
@MainActor final class PopUpPresenter {
    static let inset: CGFloat = 6
    static let shadowRoom: CGFloat = 24
    static let rowPadding: CGFloat = 8
    static func radius(_ theme: Theme) -> CGFloat { theme.radius.row + inset }

    weak var anchor: NSView?
    private var panel: PopUpWindow?
    private var placement = PopUpPlacement()
    private var direction = LayoutDirection.leftToRight

    isolated deinit { close() }
    private var presentation: PopUpPresentation?
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []

    func toggle<Content: View>(environment: EnvironmentValues, menu: Bool, @ViewBuilder content: () -> Content) {
        if panel != nil {
            close()
            return
        }
        guard let anchor, let window = anchor.window else { return }
        placement = environment.popUpPlacement
        direction = environment.layoutDirection
        let animation: Animation? = environment.accessibilityReduceMotion ? nil : .spring(duration: environment.theme.motion.fold, bounce: 0)
        let presentation = PopUpPresentation(animation: animation)
        self.presentation = presentation
        let root = PopUpSurface(menu: menu, presentation: presentation, content: content())
            .environment(\.dismissPopUp) { [weak self, weak presentation] in
                if let presentation, self?.presentation === presentation { self?.close() }
            }
            .environment(\.menuNavigator, presentation.navigator)
            .transformEnvironment(\.self) { host in
                let accessibilityEnabled = host.accessibilityEnabled
                host = environment
                host.accessibilityEnabled = accessibilityEnabled || environment.accessibilityEnabled
                host.onFloatingBar = false
                host.inGroupedList = false
            }
        let hosting = PopUpHostingView(rootView: root)
        let size = hosting.fittingSize
        let panel = PopUpWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .popUpMenu
        panel.contentView = hosting
        panel.setFrameOrigin(origin(for: size, at: window.convertToScreen(anchor.convert(anchor.bounds, to: nil)), in: window))
        hosting.resized = { [weak self, weak panel, weak hosting] in
            guard let self, let panel, let hosting, let anchor = self.anchor, let window = anchor.window else { return }
            let size = hosting.fittingSize
            let frame = CGRect(origin: self.origin(for: size, at: window.convertToScreen(anchor.convert(anchor.bounds, to: nil)), in: window), size: size)
            if frame != panel.frame { panel.setFrame(frame, display: true) }
        }
        window.addChildWindow(panel, ordered: .above)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
        watch(panel)
        hosting.layoutSubtreeIfNeeded()
        presentation.open()
    }

    func close() {
        guard let panel, let presentation else { return }
        self.panel = nil
        self.presentation = nil
        panel.ignoresMouseEvents = true
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        presentation.close {
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
    }

    /// On the placement's edge when the screen has room there. Without one: under the control when the panel fits inside the window there; in a window too small to hold it, such as a menu bar popover, under the control when the screen has room there; else on whichever side has more room, so a control at the window's foot opens upward. The panel's edge meets the control's on the placement's side, read in the layout direction; without one the leading edges meet, or the trailing edges when the panel would pass the side of the same frame the vertical placement used: the window, or the screen when the window is too small. The panel stays inside the screen's visible frame, never over the menu bar.
    private func origin(for size: CGSize, at control: CGRect, in window: NSWindow) -> CGPoint {
        Self.origin(
            for: size, at: control, window: window.frame, visible: window.screen?.visibleFrame ?? .infinite, placement: placement, direction: direction)
    }

    static func origin(
        for size: CGSize, at control: CGRect, window: CGRect, visible: CGRect, placement: PopUpPlacement, direction: LayoutDirection
    ) -> CGPoint {
        let room = shadowRoom
        let gap: CGFloat = 4
        let height = size.height - room * 2
        let windowBelow = control.minY - max(window.minY, visible.minY)
        let windowAbove = min(window.maxY, visible.maxY) - control.maxY
        let screenBelow = control.minY - visible.minY
        let screenAbove = visible.maxY - control.maxY
        let fitsInWindow = height + gap <= windowBelow || height + gap <= windowAbove
        let below =
            switch placement.edge {
            case .bottom: height + gap <= screenBelow || screenBelow >= screenAbove
            case .top: !(height + gap <= screenAbove || screenAbove >= screenBelow)
            case nil:
                fitsInWindow
                    ? height + gap <= windowBelow || windowBelow >= windowAbove
                    : height + gap <= screenBelow || screenBelow >= screenAbove
            }
        let minX = fitsInWindow ? max(window.minX, visible.minX) : visible.minX
        let maxX = fitsInWindow ? min(window.maxX, visible.maxX) : visible.maxX
        let start = control.minX - room
        let end = control.maxX - size.width + room
        let rightToLeft = direction == .rightToLeft
        let leading = rightToLeft ? end : start
        let trailing = rightToLeft ? start : end
        let leadingFits = rightToLeft ? leading + room >= minX : leading + size.width - room <= maxX
        let x =
            switch placement.alignment {
            case .leading: leading
            case .trailing: trailing
            case nil: leadingFits ? leading : trailing
            }
        var origin = CGPoint(x: x, y: below ? control.minY - gap - size.height + room : control.maxY + gap - room)
        origin.x = min(max(origin.x, visible.minX - room), visible.maxX - size.width + room)
        origin.y = min(max(origin.y, visible.minY - room), visible.maxY - size.height + room)
        return origin
    }

    private func watch(_ panel: PopUpWindow) {
        let mouse = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self, weak panel] event in
            guard let self else { return event }
            if let panel, event.window === panel {
                if !panel.contentLayoutRect.insetBy(dx: Self.shadowRoom, dy: Self.shadowRoom).contains(event.locationInWindow) { self.close() }
                return event
            }
            if let anchor = self.anchor, event.window === anchor.window, anchor.bounds.contains(anchor.convert(event.locationInWindow, from: nil)) {
                return event
            }
            self.close()
            return nil
        }
        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak panel] event in
            guard let self, let panel, event.window === panel || event.window === panel.parent else { return event }
            switch event.keyCode {
            case 53:
                self.close()
                return nil
            case 125:
                return self.presentation?.navigator.move(1) == true ? nil : event
            case 126:
                return self.presentation?.navigator.move(-1) == true ? nil : event
            case 36, 76:
                return self.presentation?.navigator.activate() == true ? nil : event
            default: return event
            }
        }
        let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        monitors = [mouse, keys, outside].compactMap { $0 }
        let closing: [(Notification.Name, AnyObject?)] = [
            (NSMenu.didBeginTrackingNotification, nil), (NSApplication.didResignActiveNotification, nil)
        ]
        observers = closing.map { name, object in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }
        }
    }
}

/// Tells the presenter when the content's size changes, such as a picker opening a calendar, so the panel follows it from the edge nearest the control.
private final class PopUpHostingView<Content: View>: NSHostingView<Content> {
    var resized: (() -> Void)?

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        if let resized { DispatchQueue.main.async(execute: resized) }
    }
}

private final class PopUpWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// The AppKit view behind a control's label, so its panel opens under it.
private struct PopUpAnchorView: NSViewRepresentable {
    let presenter: PopUpPresenter

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        presenter.anchor = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { presenter.anchor = view }

    func makeCoordinator() -> PopUpPresenter { presenter }

    static func dismantleNSView(_ view: NSView, coordinator: PopUpPresenter) { coordinator.close() }
}
#endif
