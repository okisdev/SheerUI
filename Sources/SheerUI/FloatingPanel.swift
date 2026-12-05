import SwiftUI

/// Work the person keeps beside the page, such as a draft: a small capsule at the trailing bottom corner that grows into a panel from that corner and folds back into it. Place it in an overlay aligned to the bottom trailing corner and drive `isExpanded` from the action that opens it, so the growth animates.
public struct FloatingPanel<Collapsed: View, Expanded: View>: View {
    @Binding private var isExpanded: Bool
    @Binding private var size: CGSize
    private let minimumSize: CGSize
    private let resizable: Bool
    @State private var dragStart: CGSize?
    @State private var hoveringCorner = false
    @Namespace private var glass
    private let collapsed: Collapsed
    private let expanded: Expanded
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        isExpanded: Binding<Bool>, size: CGSize = CGSize(width: 560, height: 480), @ViewBuilder collapsed: () -> Collapsed,
        @ViewBuilder expanded: () -> Expanded
    ) {
        self.init(isExpanded: isExpanded, size: .constant(size), minimumSize: size, resizable: false, collapsed: collapsed(), expanded: expanded())
    }

    /// A panel the person resizes from its leading and top edges and its top leading corner, which sit away from the corner it grows from.
    public init(
        isExpanded: Binding<Bool>, size: Binding<CGSize>, minimumSize: CGSize = CGSize(width: 420, height: 320), @ViewBuilder collapsed: () -> Collapsed,
        @ViewBuilder expanded: () -> Expanded
    ) {
        self.init(isExpanded: isExpanded, size: size, minimumSize: minimumSize, resizable: true, collapsed: collapsed(), expanded: expanded())
    }

    private init(isExpanded: Binding<Bool>, size: Binding<CGSize>, minimumSize: CGSize, resizable: Bool, collapsed: Collapsed, expanded: Expanded) {
        _isExpanded = isExpanded
        _size = size
        self.minimumSize = minimumSize
        self.resizable = resizable
        self.collapsed = collapsed
        self.expanded = expanded
    }

    public var body: some View {
        FloatingGroup {
            ZStack(alignment: .bottomTrailing) {
                if isExpanded {
                    expanded
                        .frame(width: size.width, height: size.height)
                        .overlay(alignment: .topLeading) { resizeHandles }
                        .clipShape(panelShape)
                        .containerShape(panelShape)
                        .morphingSurface("panel", in: glass, shape: panelShape, opaque: true)
                        .transition(floatingTransition(scale: 0.15, reduceMotion: reduceMotion))
                } else {
                    Button {
                        setExpanded(true)
                    } label: {
                        collapsed
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, theme.density.length(14))
                    .frame(minHeight: theme.density.length(Metrics.control) + 6)
                    .fixedSize()
                    .morphingSurface("panel", in: glass, shape: Capsule(), interactive: true)
                    .transition(floatingTransition(scale: 0.6, reduceMotion: reduceMotion))
                }
            }
        }
        .padding(theme.density.length(Metrics.pageInset / 2 + 6))
        #if os(macOS)
        .onExitCommand { if isExpanded { setExpanded(false) } }
        #endif
    }

    @ViewBuilder private var resizeHandles: some View {
        if resizable {
            ZStack(alignment: .topLeading) {
                handle(horizontal: true, vertical: false).frame(width: 6).frame(maxHeight: .infinity)
                    #if os(macOS)
                .pointerStyle(.columnResize)
                    #endif
                handle(horizontal: false, vertical: true).frame(height: 6).frame(maxWidth: .infinity)
                    #if os(macOS)
                .pointerStyle(.rowResize)
                    #endif
                handle(horizontal: true, vertical: true)
                    .frame(width: 22, height: 22)
                    .overlay(alignment: .topLeading) { ResizeGrip(visible: hoveringCorner || dragStart != nil) }
                    .onHover { hoveringCorner = $0 }
                    #if os(macOS)
                .pointerStyle(.frameResize(position: .topLeading))
                    #endif
            }
            .accessibilityHidden(true)
        }
    }

    private func handle(horizontal: Bool, vertical: Bool) -> some View {
        Color.clear
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start = dragStart ?? size
                        dragStart = start
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            size = CGSize(
                                width: horizontal ? max(minimumSize.width, start.width - value.translation.width) : size.width,
                                height: vertical ? max(minimumSize.height, start.height - value.translation.height) : size.height)
                        }
                    }
                    .onEnded { _ in dragStart = nil }
            )
    }

    private var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: theme.radius.card, style: .continuous)
    }

    private func setExpanded(_ value: Bool) {
        withAnimation(reduceMotion ? nil : .spring(duration: theme.motion.sheet + 0.1, bounce: 0.12)) { isExpanded = value }
    }
}

/// Two short arcs inside the panel's top leading corner, following its curve, shown while the pointer is on the corner so the person sees it can be dragged.
private struct ResizeGrip: View {
    let visible: Bool
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let radius = theme.radius.card
        Canvas { context, _ in
            for inset in [CGFloat(5), 9] {
                var arc = Path()
                arc.addArc(
                    center: CGPoint(x: radius, y: radius), radius: radius - inset, startAngle: .degrees(200), endAngle: .degrees(250), clockwise: false)
                context.stroke(arc, with: .color(theme.palette.tertiaryInk), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            }
        }
        .frame(width: radius, height: radius)
        .opacity(visible ? 1 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: theme.motion.hover), value: visible)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
