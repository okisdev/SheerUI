import SwiftUI

extension EnvironmentValues {
    /// The selection being delivered to the enclosing brush scope’s handler.
    @Entry public var chartBrush: Binding<ClosedRange<Date>?>?
}

extension View {
    public func chartBrushScope(onSelect: @escaping (ClosedRange<Date>) -> Void) -> some View {
        modifier(ChartBrushScope(onSelect: onSelect))
    }
}

private struct ChartBrushScope: ViewModifier {
    let onSelect: (ClosedRange<Date>) -> Void
    @State private var selection: ClosedRange<Date>?

    func body(content: Content) -> some View {
        content.environment(
            \.chartBrush,
            Binding {
                selection
            } set: { range in
                selection = range
                if let range {
                    onSelect(range)
                    selection = nil
                }
            }
        )
        .onDisappear { selection = nil }
    }
}

extension RowTimeScale {
    func brushRange(from start: CGFloat, to end: CGFloat, direction: LayoutDirection) -> ClosedRange<Date>? {
        let left = max(0, min(width, min(start, end)))
        let right = max(0, min(width, max(start, end)))
        let duration = domain.upperBound.timeIntervalSince(domain.lowerBound)
        guard right - left >= ChartPlotBrush.minimumDistance, duration.isFinite, duration > 0 else { return nil }
        return direction == .rightToLeft ? date(at: width - right)...date(at: width - left) : date(at: left)...date(at: right)
    }
}

struct ChartPlotBrush: ViewModifier {
    nonisolated static let minimumDistance: CGFloat = 8
    let scale: RowTimeScale?
    @Environment(\.chartBrush) private var brush
    @Environment(\.layoutDirection) private var direction
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel
    @GestureState private var drag: DragGesture.Value?
    @State private var cancelled = false
    #if os(macOS)
    @State private var escapeMonitor: Any?
    #endif

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .leading) {
                if !cancelled, let drag, let scale, let preview = range(for: drag) {
                    let x = scale.x(preview.lowerBound)
                    let width = scale.x(preview.upperBound) - x
                    Rectangle()
                        .fill(theme.palette.ink.opacity(0.08))
                        .overlay(alignment: .leading) { edge }
                        .overlay(alignment: .trailing) { edge }
                        .frame(width: width)
                        .padding(.leading, x)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: Self.minimumDistance)
                    .updating($drag) { value, drag, _ in drag = value }
                    #if os(macOS)
                .onChanged { _ in
                    guard escapeMonitor == nil else { return }
                    let window = NSApp.currentEvent?.window
                    escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                        guard event.keyCode == 53, window == nil || event.window === window else { return event }
                        cancelled = true
                        return nil
                    }
                }
                    #endif
                    .onEnded { value in
                        if !cancelled, let range = range(for: value) { brush?.wrappedValue = range }
                        clear()
                    }, isEnabled: brush != nil && scale != nil
            )
            .onChange(of: drag != nil) { _, active in if !active { clear() } }
            .onDisappear(perform: clear)
    }

    private var edge: some View { Rectangle().fill(theme.palette.secondaryInk).frame(width: pixel) }

    private func range(for value: DragGesture.Value) -> ClosedRange<Date>? {
        scale?.brushRange(from: value.startLocation.x, to: value.location.x, direction: direction)
    }

    private func clear() {
        #if os(macOS)
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        escapeMonitor = nil
        #endif
        cancelled = false
    }
}
