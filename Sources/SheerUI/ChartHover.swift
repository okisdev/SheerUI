import SwiftUI

/// The moment the pointer marks on any time chart inside one hover scope, so every chart of a view marks the same moment.
public struct ChartHover: Equatable, Sendable {
    public var date: Date? {
        didSet { source = nil }
    }

    private(set) var source: UUID?

    init(date: Date, source: UUID) {
        self.date = date
        self.source = source
    }

    public init(date: Date? = nil) {
        self.date = date
    }
}

extension Binding where Value == ChartHover {
    func updateMoment(_ date: Date?, from source: UUID) {
        if let date {
            let moment = ChartHover(date: date, source: source)
            if wrappedValue != moment { wrappedValue = moment }
        } else if wrappedValue.source == source {
            wrappedValue = ChartHover()
        }
    }
}

extension EnvironmentValues {
    @Entry var chartHover: Binding<ChartHover>? = nil
}

extension View {
    /// Shares one pointer moment among every time chart inside this view; the moment clears when the scope disappears.
    public func chartHoverScope() -> some View {
        modifier(ChartHoverScope())
    }
}

@Observable @MainActor private final class ChartHoverState {
    var moment = ChartHover()

    static func binding() -> Binding<ChartHover> {
        Bindable(ChartHoverState()).moment
    }
}

private struct ChartHoverScope: ViewModifier {
    @State private var hover = ChartHoverState.binding()

    func body(content: Content) -> some View {
        content
            .environment(\.chartHover, hover)
            .onDisappear { hover.wrappedValue = ChartHover() }
    }
}

/// Reads and writes the scope's pointer moment, or a moment local to the chart outside any scope.
public struct ChartHoverReader<Content: View>: View {
    let content: (Binding<ChartHover>) -> Content

    public init(@ViewBuilder content: @escaping (Binding<ChartHover>) -> Content) { self.content = content }

    public var body: some View {
        ChartHoverBinding { hover in ChartHoverContent(hover: hover, content: content) }
    }
}

struct ChartHoverBinding<Content: View>: View {
    @Environment(\.chartHover) private var shared
    @State private var local = ChartHoverState.binding()
    @ViewBuilder let content: (Binding<ChartHover>) -> Content

    var body: some View { content(shared ?? local) }
}

private struct ChartHoverContent<Content: View>: View {
    @Binding var hover: ChartHover
    let content: (Binding<ChartHover>) -> Content

    var body: some View { content($hover) }
}

struct ChartPlotHover<Overlay: View>: ViewModifier {
    @State var source = UUID()
    var moment: ((CGPoint) -> Date?)?
    @ViewBuilder var overlay: (CGPoint?, Date?, CGSize) -> Overlay

    @State private var point: CGPoint?

    func body(content: Content) -> some View {
        ChartHoverBinding { hover in
            content
                .modifier(
                    ChartPointerTracking { location in
                        if point != location { point = location }
                        if let moment { hover.updateMoment(location.flatMap(moment), from: source) }
                    }
                )
                .overlay {
                    GeometryReader { geometry in
                        ChartHoverContent(hover: hover) { [point] binding in
                            let date = moment == nil ? nil : binding.wrappedValue.date
                            let ownsMoment = moment == nil || binding.wrappedValue.source == source
                            return overlay(ownsMoment ? point : nil, date, geometry.size)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .onDisappear {
                    if moment != nil { hover.updateMoment(nil, from: source) }
                }
        }
    }
}

@Observable @MainActor final class ChartPointerLocation {
    var point: CGPoint?
}

struct ChartPointerTracking: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    @Environment(ChartPointerLocation.self) private var location: ChartPointerLocation?
    #if os(macOS)
    @State private var region = ChartPointerRegion()
    #else
    @GestureState private var touch: CGPoint?
    @State private var width: CGFloat = 0
    #endif
    let changed: (CGPoint?) -> Void

    func body(content: Content) -> some View {
        #if os(macOS)
        let plot =
            content
            .background { ChartRegionAnchor(region: region).frame(height: 0).allowsHitTesting(false).accessibilityHidden(true) }
            .contentShape(.rect)
        if let location {
            plot.onChange(of: location.point, initial: true) { _, point in
                changed(point.map(leadingPoint))
            }
        } else {
            plot.onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    guard let view = region.view, ChartPointerInput.shared.accepts(view) else { return }
                    ChartPointerInput.shared.enter(view) { changed(nil) }
                    changed(leadingPoint(point))
                case .ended:
                    ChartPointerInput.shared.leave(region.view)
                }
            }
            .onDisappear { ChartPointerInput.shared.leave(region.view) }
        }
        #else
        content
            .contentShape(.rect)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .updating($touch) { value, point, _ in point = value.location },
                isEnabled: location == nil
            )
            .onChange(of: location?.point ?? touch, initial: true) { _, point in
                changed(point.map(leadingPoint))
            }
        #endif
    }

    private func leadingPoint(_ point: CGPoint) -> CGPoint {
        #if os(macOS)
        guard direction == .rightToLeft, let view = region.view else { return point }
        return CGPoint(x: view.bounds.width - point.x, y: point.y)
        #else
        return direction == .rightToLeft ? CGPoint(x: width - point.x, y: point.y) : point
        #endif
    }
}

extension View {
    func chartTooltip(_ label: @escaping (CGPoint, CGSize) -> Text?) -> some View {
        modifier(
            ChartPlotHover { point, _, size in
                if let point, let label = label(point, size) {
                    ChartTooltip(point: point) { label }
                }
            })
    }
}

#if os(macOS)
@MainActor private final class ChartPointerRegion {
    weak var view: NSView?
}

private struct ChartRegionAnchor: NSViewRepresentable {
    let region: ChartPointerRegion

    func makeNSView(context: Context) -> ChartPointerView {
        let view = ChartPointerView()
        region.view = view
        return view
    }

    func updateNSView(_ view: ChartPointerView, context: Context) {}
}

final class ChartPointerView: NSView {
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        guard window !== newWindow else { return }
        if window != nil {
            ChartPointerInput.shared.leave(self)
            ChartPointerInput.shared.detach()
        }
        if newWindow != nil { ChartPointerInput.shared.attach() }
    }
}

@MainActor final class ChartPointerInput: NSObject {
    static let shared = ChartPointerInput()
    private let mouseLocation: () -> CGPoint
    private let pausedClips = NSHashTable<NSClipView>.weakObjects()
    private let liveScrolls = NSHashTable<NSScrollView>.weakObjects()
    private weak var wheelWindow: NSWindow?
    private var wheelInProgress = false
    private var pausedAt: CGPoint?
    private weak var active: NSView?
    private var clear: (() -> Void)?
    private var monitor: Any?
    private var regions = 0

    init(mouseLocation: @escaping () -> CGPoint = { NSEvent.mouseLocation }) {
        self.mouseLocation = mouseLocation
    }

    func attach() {
        regions += 1
        guard regions == 1 else { return }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(boundsChanged), name: NSView.boundsDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(scrollBegan), name: NSScrollView.willStartLiveScrollNotification, object: nil)
        center.addObserver(self, selector: #selector(scrollEnded), name: NSScrollView.didEndLiveScrollNotification, object: nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]) { event in
            if let window = event.window {
                let point = window.convertPoint(toScreen: event.locationInWindow)
                if event.type == .scrollWheel {
                    self.wheelWindow = window
                    let phase = event.momentumPhase.isEmpty ? event.phase : event.momentumPhase
                    self.wheelInProgress = !phase.intersection([.began, .changed, .stationary]).isEmpty
                    self.pausedAt = point
                    if let active = self.active, active.window === window { self.leave(active) }
                } else {
                    self.pointerMoved(to: point)
                }
            }
            return event
        }
    }

    func detach() {
        regions -= 1
        guard regions == 0 else { return }
        NotificationCenter.default.removeObserver(self)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        wheelWindow = nil
        wheelInProgress = false
        pausedAt = nil
        liveScrolls.removeAllObjects()
        pausedClips.removeAllObjects()
    }

    func pointerMoved(to point: CGPoint) {
        guard let pausedAt, point != pausedAt, wheelWindow == nil || !wheelInProgress else { return }
        self.pausedAt = nil
        wheelWindow = nil
        pausedClips.removeAllObjects()
    }

    @objc private func boundsChanged(_ notification: Notification) {
        if let clip = notification.object as? NSClipView { pause(in: clip) }
    }

    @objc private func scrollBegan(_ notification: Notification) {
        guard let scroll = notification.object as? NSScrollView else { return }
        liveScrolls.add(scroll)
        pause(in: scroll.contentView)
    }

    @objc private func scrollEnded(_ notification: Notification) {
        guard let scroll = notification.object as? NSScrollView else { return }
        liveScrolls.remove(scroll)
        pause(in: scroll.contentView)
    }

    private func pause(in clip: NSClipView) {
        pausedClips.add(clip)
        pausedAt = mouseLocation()
        if let active, active.isDescendant(of: clip) { leave(active) }
    }

    func accepts(_ view: NSView) -> Bool {
        guard let window = view.window, window !== wheelWindow else { return false }
        return !pausedClips.allObjects.contains { view.isDescendant(of: $0) }
            && !liveScrolls.allObjects.contains { view.isDescendant(of: $0) }
    }

    func enter(_ view: NSView, clear: @escaping () -> Void) {
        guard active !== view else { return }
        if let active { leave(active) }
        active = view
        self.clear = clear
    }

    func leave(_ view: NSView?) {
        guard let view, active === view else { return }
        active = nil
        let action = clear
        clear = nil
        action?()
    }
}

struct ChartTooltip<Content: View>: NSViewRepresentable {
    let point: CGPoint
    @ViewBuilder let content: Content

    func makeNSView(context: Context) -> Anchor { Anchor() }

    func updateNSView(_ view: Anchor, context: Context) {
        view.point = point
        view.gap = context.environment.theme.density.length(Metrics.space8)
        view.direction = context.environment.layoutDirection
        view.card = (ChartTooltipCard { content }, context.environment)
        view.needsLayout = true
    }

    static func dismantleNSView(_ view: Anchor, coordinator: ()) { view.host.removeFromSuperview() }

    final class Anchor: NSView {
        var point = CGPoint.zero
        var gap: CGFloat = 8
        var direction = LayoutDirection.leftToRight
        var card: (view: ChartTooltipCard<Content>, environment: EnvironmentValues)?
        fileprivate let host = TooltipHost(rootView: AnyView(EmptyView()))
        override var isFlipped: Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            host.removeFromSuperview()
            needsLayout = true
        }

        override func layout() {
            super.layout()
            guard let window, let container = window.contentView, let card else { return }
            let bounds = container.convert(window.contentLayoutRect, from: nil)
            let location = convert(CGPoint(x: direction == .rightToLeft ? self.bounds.width - point.x : point.x, y: point.y), to: container)
            let right = bounds.maxX - location.x - gap
            let left = location.x - gap - bounds.minX
            let showOnRight = right >= 220 || right >= left
            let width = min(220, max(0, showOnRight ? right : left))
            host.rootView = AnyView(card.view.environment(\.self, card.environment).frame(width: width).fixedSize(horizontal: false, vertical: true))
            let height = min(host.fittingSize.height, bounds.height)
            let x = showOnRight ? location.x + gap : location.x - gap - width
            let y = ChartAxes.tooltipTop(at: container.isFlipped ? location.y : location.y - height, height: height, in: bounds.minY...bounds.maxY)
            if host.superview !== container {
                host.clipsToBounds = true
                container.addSubview(host, positioned: .above, relativeTo: nil)
            }
            host.frame = CGRect(x: x, y: y, width: width, height: height)
        }
    }
}

private final class TooltipHost: NSHostingView<AnyView> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func accessibilityIsIgnored() -> Bool { true }
}

#else
struct ChartTooltip<Content: View>: View {
    @Environment(\.theme) private var theme
    let point: CGPoint
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geometry in
            let gap = theme.density.length(Metrics.space8)
            let width = min(220, geometry.size.width)
            let leading = min(max(0, point.x - width / 2), geometry.size.width - width)
            ZStack(alignment: .topLeading) {
                Color.clear
                ChartTooltipCard { content }
                    .frame(width: width)
                    .fixedSize(horizontal: false, vertical: true)
                    .alignmentGuide(.top) { [y = point.y] card in
                        let above = y - card.height - gap
                        return -(above >= 0 ? above : y + gap)
                    }
                    .padding(.leading, leading)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif

struct ChartTooltipCard<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(theme.palette.ink)
            .textRole(.rowMeta)
            .padding(theme.density.length(Metrics.space10))
            .background(theme.palette.sheet, in: .rect(cornerRadius: theme.radius.row))
            .overlay { RoundedRectangle(cornerRadius: theme.radius.row).strokeBorder(theme.palette.hairline, lineWidth: 1) }
            .accessibilityHidden(true)
    }
}

func chartCell(at position: CGFloat, length: CGFloat, spacing: CGFloat = 0, count: Int) -> Int? {
    let pitch = length + spacing
    guard length > 0, position >= 0, position < CGFloat(count) * pitch else { return nil }
    let index = Int(position / pitch)
    return position - CGFloat(index) * pitch < length ? index : nil
}

struct ChartRowBounds: PreferenceKey {
    static func hit(at point: CGPoint, frames: [Int: CGRect]) -> (index: Int, point: CGPoint, size: CGSize)? {
        guard let (index, frame) = frames.first(where: { $0.value.contains(point) }) else { return nil }
        return (index, CGPoint(x: point.x - frame.minX, y: point.y - frame.minY), frame.size)
    }

    static var defaultValue: [Int: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, next in next }
    }
}

extension View {
    func chartRowBounds(_ index: Int) -> some View {
        anchorPreference(key: ChartRowBounds.self, value: .bounds) { [index: $0] }
    }

    func chartRowTooltips(domain: ClosedRange<Date>? = nil, _ label: @escaping (Int, CGPoint, CGSize) -> Text?) -> some View {
        overlayPreferenceValue(ChartRowBounds.self) { anchors in
            GeometryReader { geometry in
                let frames = anchors.mapValues { geometry[$0] }
                let plot = frames.values.reduce(CGRect.null) { $0.union($1) }
                if !plot.isNull {
                    Color.clear
                        .frame(width: plot.width, height: plot.height)
                        .chartTooltip { point, _ in
                            let location = CGPoint(x: point.x + plot.minX, y: point.y + plot.minY)
                            guard let hit = ChartRowBounds.hit(at: location, frames: frames) else { return nil }
                            return label(hit.index, hit.point, hit.size)
                        }
                        .modifier(ChartPlotBrush(scale: domain.map { RowTimeScale(domain: $0, width: plot.width) }))
                        .position(x: plot.midX, y: plot.midY)
                        .accessibilityHidden(true)
                }
            }
        }
        .transformPreference(ChartRowBounds.self) { $0.removeAll() }
    }
}
