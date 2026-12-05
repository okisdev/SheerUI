import SwiftUI

#if os(macOS)
import AppKit

/// How wide a window's sidebar is: a fixed width, or a width the person drags within a range, remembered per window.
public struct SidebarWidth: Sendable, Equatable {
    public let ideal: CGFloat
    public let range: ClosedRange<CGFloat>?

    public static let fixed = fixed(Metrics.sidebarWidth)
    public static let resizable = resizable()

    public static func fixed(_ width: CGFloat) -> SidebarWidth {
        SidebarWidth(ideal: width, range: nil)
    }

    public static func resizable(ideal: CGFloat = Metrics.sidebarWidth, range: ClosedRange<CGFloat> = 180...360) -> SidebarWidth {
        SidebarWidth(ideal: min(max(ideal, range.lowerBound), range.upperBound), range: range)
    }

    func clamped(_ width: CGFloat) -> CGFloat {
        guard let range, width.isFinite else { return ideal }
        return min(max(width, range.lowerBound), range.upperBound)
    }
}

/// A window with a sidebar on the window's material beside content on an inset sheet. A resizable sidebar is dragged by its edge and returns to its ideal width on a double click.
public struct SidebarWindow<Sidebar: View, Content: View>: View {
    @Environment(\.theme) private var theme
    private let sidebarWidth: SidebarWidth
    private let minimumSize: CGSize
    private let sidebar: Sidebar
    private let titleBar: AnyView?
    private let content: Content
    @SceneStorage("SheerUI.SidebarWindow.width") private var storedWidth: Double = 0

    public init(
        sidebarWidth: SidebarWidth = .fixed, minimumSize: CGSize = CGSize(width: 860, height: 560), @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder content: () -> Content
    ) {
        self.init(sidebarWidth: sidebarWidth, minimumSize: minimumSize, sidebar: sidebar, titleBar: { EmptyView() }, content: content)
    }

    public init<TitleBar: View>(
        sidebarWidth: SidebarWidth = .fixed, minimumSize: CGSize = CGSize(width: 860, height: 560), @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder titleBar: () -> TitleBar, @ViewBuilder content: () -> Content
    ) {
        self.sidebarWidth = sidebarWidth
        self.minimumSize = minimumSize
        self.sidebar = sidebar()
        self.titleBar = TitleBar.self == EmptyView.self ? nil : AnyView(titleBar())
        self.content = content()
    }

    private var width: CGFloat {
        storedWidth > 0 ? sidebarWidth.clamped(storedWidth) : sidebarWidth.ideal
    }

    public var body: some View {
        let sheetTop = titleBar == nil ? theme.density.length(Metrics.sheetInset) : Metrics.titlebarHeight
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                WindowDragArea()
                    .frame(height: Metrics.titlebarHeight)
                sidebar
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .frame(width: width)
            .environment(\.sidebarHeaderCenter, sheetTop + theme.density.pageHeaderCenter - Metrics.titlebarHeight)
            .overlay(alignment: .trailing) {
                if sidebarWidth.range != nil {
                    SidebarResizeHandle(
                        width: width,
                        resize: { storedWidth = sidebarWidth.clamped($0) },
                        reset: { storedWidth = 0 })
                }
            }
            .zIndex(1)
            VStack(spacing: 0) {
                if let titleBar {
                    FloatingGroup { titleBar }
                        .environment(\.onFloatingBar, true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: Metrics.titlebarHeight)
                        .background { WindowDragArea() }
                }
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .modifier(SheetSurface(insetTop: titleBar == nil))
            }
        }
        .defaultTextRole(.body, theme: theme)
        .windowChromeBackground()
        .ignoresSafeArea()
        .windowChrome()
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .frame(minWidth: minimumSize.width, minHeight: minimumSize.height)
    }
}

struct WindowDragArea: View {
    var body: some View {
        Color.clear
            .contentShape(.rect)
            .gesture(WindowDragGesture())
            .allowsWindowActivationEvents(true)
            .accessibilityHidden(true)
    }
}

/// The edge between the sidebar and the sheet: a column resize pointer across its whole height, and a short grabber that fades in only while the pointer is on it or it is being dragged.
private struct SidebarResizeHandle: View {
    @Environment(\.theme) var theme
    let width: CGFloat
    let resize: (CGFloat) -> Void
    let reset: () -> Void
    @State private var hovering = false
    @State private var startWidth: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dragging = startWidth != nil
        Capsule()
            .fill(theme.palette.secondaryInk.opacity(dragging ? 0.6 : 0.35))
            .frame(width: theme.density.length(Metrics.space3), height: theme.density.length(Metrics.sidebarRowHeight))
            .opacity(hovering || dragging ? 1 : 0)
            .frame(width: theme.density.length(Metrics.sheetInset))
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .offset(x: theme.density.length(Metrics.sheetInset) / 2)
            .pointerStyle(.columnResize)
            .onHover { hovering = $0 }
            .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering || dragging)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start = startWidth ?? width
                        startWidth = start
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) { resize(start + value.translation.width) }
                    }
                    .onEnded { _ in startWidth = nil }
            )
            .onTapGesture(count: 2, perform: reset)
            .accessibilityElement()
            .accessibilityLabel(Text("Sidebar Width", bundle: .module))
            .accessibilityValue(Text(width, format: .number.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: resize(width + 20)
                case .decrement: resize(width - 20)
                @unknown default: break
                }
            }
    }
}

/// The window's own light, translucent material behind the sidebar, so the desktop shows faintly through the chrome without darkening it, while the page stays solid.
public struct WindowMaterial: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    public func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

extension View {
    /// The window's chrome: its translucent material under a light veil, so the desktop only tints the sidebar instead of darkening it.
    public func windowChromeBackground() -> some View {
        modifier(WindowBackground())
    }
}

private struct WindowBackground: ViewModifier {
    @Environment(\.theme) var theme
    func body(content: Content) -> some View {
        content.background {
            WindowMaterial()
                .overlay(
                    theme.palette.sheet == Theme.standard.palette.sheet
                        ? Color(
                            nsColor: NSColor(name: nil) { appearance in
                                appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                                    ? NSColor.windowBackgroundColor.withAlphaComponent(0.45)
                                    : NSColor.white.withAlphaComponent(0.62)
                            }) : theme.palette.sheet.opacity(0.62)
                )
                .ignoresSafeArea()
        }
    }
}

extension View {
    /// Lets the content run under a hidden title bar and gives the window controls room in the sidebar strip.
    public func windowChrome() -> some View {
        background(WindowChrome())
    }
}

/// Places the window controls as far from the leading edge as from the top of the sidebar strip.
///
/// AppKit lays the controls out for a bare 28 point title bar and does so again whenever the title or toolbar changes, so the controls are moved back each time their frames change.
private struct WindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> ChromeView { ChromeView() }
    func updateNSView(_ view: ChromeView, context: Context) {}

    final class ChromeView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { WindowChromeController.attach(to: window) }
        }
    }
}

/// Keeps the window controls in place for as long as the window lives, so pages that come and go never leave a moment in which AppKit's own layout shows.
@MainActor
final class WindowChromeController {
    private static var key: UInt8 = 0
    private weak var window: NSWindow?
    private var observers: [NSObjectProtocol] = []
    private var frameObservers: [NSObjectProtocol] = []
    private var watched: [ObjectIdentifier] = []
    private var titleObservation: NSKeyValueObservation?
    private var placing = false

    static func attach(to window: NSWindow) {
        if let controller = objc_getAssociatedObject(window, &key) as? WindowChromeController {
            controller.placeControls()
            return
        }
        let controller = WindowChromeController(window: window)
        objc_setAssociatedObject(window, &key, controller, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private init(window: NSWindow) {
        self.window = window
        if !window.titlebarAppearsTransparent { window.titlebarAppearsTransparent = true }
        if window.titleVisibility != .hidden { window.titleVisibility = .hidden }
        if !window.styleMask.contains(.fullSizeContentView) { window.styleMask.insert(.fullSizeContentView) }
        if window.titlebarSeparatorStyle != .none { window.titlebarSeparatorStyle = .none }
        let names: [Notification.Name] = [
            NSWindow.didResizeNotification,
            NSWindow.didEndLiveResizeNotification,
            NSWindow.didExitFullScreenNotification,
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignKeyNotification,
            NSWindow.didUpdateNotification
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: window, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.placeControls() }
            }
        }
        titleObservation = window.observe(\.title, options: [.new]) { [weak self] window, _ in
            MainActor.assumeIsolated {
                window.standardWindowButton(.closeButton)?.superview?.superview?.layoutSubtreeIfNeeded()
                self?.placeControls()
            }
        }
        placeControls()
    }

    /// Follows the frames of the controls and their containers, and follows the new ones when AppKit replaces them, which it does when it rebuilds the title bar.
    private func watchControls() {
        guard let window else { return }
        let close = window.standardWindowButton(.closeButton)
        let views = [close, close?.superview, close?.superview?.superview].compactMap { $0 }
        let identities = views.map(ObjectIdentifier.init)
        guard identities != watched else { return }
        watched = identities
        for observer in frameObservers { NotificationCenter.default.removeObserver(observer) }
        frameObservers = views.map { view in
            view.postsFrameChangedNotifications = true
            return NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: view, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.placeControls() }
            }
        }
    }

    func placeControls() {
        guard !placing else {
            needsAnotherPass = true
            return
        }
        for _ in 0..<3 {
            needsAnotherPass = false
            placeOnce()
            if !needsAnotherPass { return }
        }
    }

    private var needsAnotherPass = false

    private func placeOnce() {
        guard
            let window,
            let close = window.standardWindowButton(.closeButton),
            let titlebar = close.superview,
            let container = titlebar.superview,
            !window.styleMask.contains(.fullScreen)
        else { return }
        if !titlebar.subviews.contains(where: { $0 is LayoutHook }) {
            let hook = LayoutHook { [weak self] in self?.placeControls() }
            hook.frame = titlebar.bounds
            hook.autoresizingMask = [.width, .height]
            titlebar.addSubview(hook, positioned: .below, relativeTo: nil)
        }
        placing = true
        defer { placing = false }
        watchControls()
        let height = Metrics.titlebarHeight
        var frame = container.frame
        frame.size.height = height
        frame.origin.y = window.frame.height - height
        if container.frame != frame { container.frame = frame }
        if titlebar.frame != container.bounds { titlebar.frame = container.bounds }
        let inset = (height - close.frame.height) / 2
        let shift = inset - close.frame.minX
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            guard let button = window.standardWindowButton(type) else { continue }
            let origin = NSPoint(x: button.frame.minX + shift, y: (height - button.frame.height) / 2)
            if button.frame.origin != origin { button.setFrameOrigin(origin) }
        }
    }

    isolated deinit {
        for observer in observers + frameObservers { NotificationCenter.default.removeObserver(observer) }
    }
}

/// An empty view in the title bar: AppKit lays it out after it lays out the window controls, so the controls are moved back before the title bar is drawn.
private final class LayoutHook: NSView {
    let onLayout: () -> Void

    init(onLayout: @escaping () -> Void) {
        self.onLayout = onLayout
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        onLayout()
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsLayout = true
    }
}

#endif

extension View {
    /// Sets a page on the sheet: the bright rounded surface inset from the window's edges.
    public func sheetSurface() -> some View {
        modifier(SheetSurface())
    }
}

private struct SheetSurface: ViewModifier {
    @Environment(\.theme) var theme
    var insetTop = true
    func body(content: Content) -> some View {
        content
            .background(theme.palette.sheet, in: .rect(cornerRadius: theme.radius.sheet, style: .continuous))
            .clipShape(.rect(cornerRadius: theme.radius.sheet, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: theme.radius.sheet, style: .continuous).strokeBorder(theme.palette.hairline))
            .padding(insetTop ? [.top, .trailing, .bottom] : [.trailing, .bottom], theme.density.length(Metrics.sheetInset))
    }
}
