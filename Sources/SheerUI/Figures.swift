import SwiftUI

public struct Figures<Content: View>: View {
    @Environment(\.theme) private var theme
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        FiguresLayout(
            minimum: theme.density.length(Metrics.figureWidth), spacing: theme.density.length(Metrics.space24),
            lineSpacing: theme.density.length(Metrics.space16)
        ) {
            content
        }
    }
}

/// Places figures in rows of equal columns: as many as fit at their minimum width, never more than there are figures, so a short row spreads across the full width.
struct FiguresLayout: Layout {
    let minimum: CGFloat
    let spacing: CGFloat
    let lineSpacing: CGFloat

    static func columns(count: Int, width: CGFloat, minimum: CGFloat, spacing: CGFloat) -> Int {
        guard count > 0 else { return 0 }
        guard width.isFinite else { return count }
        let fit = Int(((width + spacing) / max(1, minimum + spacing)).rounded(.down))
        return max(1, min(count, fit))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let count = CGFloat(max(1, subviews.count))
        let ideal = minimum * count + spacing * (count - 1)
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal
        let rows = arrange(subviews: subviews, width: width)
        let height = rows.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews: subviews, width: bounds.width) {
            for (column, index) in row.indices.enumerated() {
                let x = bounds.minX + CGFloat(column) * (row.columnWidth + spacing)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: row.columnWidth, height: row.height))
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int]
        var columnWidth: CGFloat
        var height: CGFloat
    }

    private func arrange(subviews: Subviews, width: CGFloat) -> [Row] {
        let columns = Self.columns(count: subviews.count, width: width, minimum: minimum, spacing: spacing)
        guard columns > 0 else { return [] }
        let columnWidth = max(0, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
        return stride(from: 0, to: subviews.count, by: columns).map { start in
            let indices = Array(start..<min(start + columns, subviews.count))
            let height = indices.map { subviews[$0].sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height }.max() ?? 0
            return Row(indices: indices, columnWidth: columnWidth, height: height)
        }
    }
}

public struct Figure: View {
    public enum Polarity: Sendable {
        case higherIsWorse, higherIsBetter, neutral

        func tone(for change: Double, in palette: Theme.Palette) -> Color {
            guard change.isFinite, change != 0, self != .neutral else { return palette.secondaryInk }
            return (change > 0) == (self == .higherIsBetter) ? palette.ok : palette.danger
        }
    }

    private let content: FigureContent
    private let action: (() -> Void)?

    public init(label: Text, value: Text, detail: Text? = nil, warning: Bool = false, action: (() -> Void)? = nil) {
        self.init(label: label, value: value, detail: detail, warning: warning, trend: nil, action: action)
    }

    public init(label: LocalizedStringKey, value: Text, detail: Text? = nil, warning: Bool = false, action: (() -> Void)? = nil) {
        self.init(label: Text(label), value: value, detail: detail, warning: warning, action: action)
    }

    public init(label: Text, value: Text, detail: Text? = nil, warning: Bool = false, trend: [Double]?, action: (() -> Void)? = nil) {
        self.init(label: label, value: value, detail: detail, warning: warning, trend: trend, slot: nil, action: action)
    }

    public init(label: LocalizedStringKey, value: Text, detail: Text? = nil, warning: Bool = false, trend: [Double]?, action: (() -> Void)? = nil) {
        self.init(label: Text(label), value: value, detail: detail, warning: warning, trend: trend, action: action)
    }

    public init(label: Text, value: Text, detail: Text? = nil, warning: Bool = false, trend: [Double]?, slot: Int?, action: (() -> Void)? = nil) {
        content = FigureContent(
            label: label, layout: .stacked(value: value, detail: detail, warning: warning),
            sparkline: FigureSparkline(samples: trend ?? [], slot: slot, warning: warning))
        self.action = action
    }

    public init(label: LocalizedStringKey, value: Text, detail: Text? = nil, warning: Bool = false, trend: [Double]?, slot: Int?, action: (() -> Void)? = nil) {
        self.init(label: Text(label), value: value, detail: detail, warning: warning, trend: trend, slot: slot, action: action)
    }

    public init(
        label: Text, value: Text, denominator: Text? = nil, change: Double, polarity: Polarity, trend: [Double], slot: Int = 0,
        changeLabel: Text? = nil, action: (() -> Void)? = nil
    ) {
        self.init(
            label: label, reading: ChartReading(value: value, denominator: denominator), change: change, polarity: polarity,
            trend: trend, slot: slot, changeLabel: changeLabel, action: action)
    }

    public init(
        label: LocalizedStringKey, reading: ChartReading, change: Double, polarity: Polarity, trend: [Double], slot: Int = 0,
        changeLabel: Text? = nil, action: (() -> Void)? = nil
    ) {
        self.init(label: Text(label), reading: reading, change: change, polarity: polarity, trend: trend, slot: slot, changeLabel: changeLabel, action: action)
    }

    public init(
        label: Text, reading: ChartReading, change: Double, polarity: Polarity, trend: [Double], slot: Int = 0,
        changeLabel: Text? = nil, action: (() -> Void)? = nil
    ) {
        let badge = changeLabel ?? Text(change, format: .number.precision(.significantDigits(1...3)).sign(strategy: .always(includingZero: false)))
        content = FigureContent(
            label: label, layout: .key(reading: reading, change: change, badge: badge, polarity: polarity),
            sparkline: FigureSparkline(samples: trend, slot: slot, warning: false, height: Metrics.space40))
        self.action = action
    }

    public init(
        label: LocalizedStringKey, value: Text, denominator: Text? = nil, change: Double, polarity: Polarity, trend: [Double], slot: Int = 0,
        changeLabel: Text? = nil, action: (() -> Void)? = nil
    ) {
        self.init(
            label: Text(label), value: value, denominator: denominator, change: change, polarity: polarity, trend: trend, slot: slot,
            changeLabel: changeLabel, action: action)
    }

    public init(
        label: LocalizedStringKey, value: LocalizedStringKey, denominator: LocalizedStringKey? = nil, change: Double, polarity: Polarity, trend: [Double],
        slot: Int = 0, changeLabel: LocalizedStringKey? = nil, action: (() -> Void)? = nil
    ) {
        self.init(
            label: Text(label), value: Text(value), denominator: denominator.map { Text($0) }, change: change, polarity: polarity, trend: trend,
            slot: slot, changeLabel: changeLabel.map { Text($0) }, action: action)
    }

    public var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(FigureButtonStyle())
        } else {
            content
        }
    }
}

struct TrendPoint: Identifiable {
    let id: Int
    let value: Double
    let run: Int
    let showsDot: Bool
}

func normalizedTrend(_ samples: [Double]) -> [TrendPoint] {
    let finite = samples.filter(\.isFinite)
    guard let low = finite.min(), let high = finite.max() else { return [] }
    let scale = (high - low).isFinite ? 1.0 : 0.5
    let lower = low * scale
    let range = high * scale - lower
    let last = samples.lastIndex(where: \.isFinite)
    var run = 0
    return samples.enumerated().compactMap { index, sample in
        guard sample.isFinite else { return nil }
        if index > 0 && !samples[index - 1].isFinite { run = index }
        let isolated = index == run && (index == samples.count - 1 || !samples[index + 1].isFinite)
        return TrendPoint(id: index, value: range > 0 ? (sample * scale - lower) / range : 0.5, run: run, showsDot: isolated || index == last)
    }
}

extension Array where Element == TrendPoint {
    var average: Double? {
        isEmpty ? nil : reduce(0) { $0 + $1.value } / Double(count)
    }
}

private struct FigureContent: View {
    enum Layout {
        case stacked(value: Text, detail: Text?, warning: Bool)
        case key(reading: ChartReading, change: Double, badge: Text, polarity: Figure.Polarity)
    }

    @Environment(\.theme) var theme
    let label: Text
    let layout: Layout
    let sparkline: FigureSparkline

    var body: some View {
        switch layout {
        case .stacked(let value, let detail, let warning):
            VStack(alignment: .leading, spacing: Metrics.space16) {
                VStack(alignment: .leading, spacing: Metrics.space6) {
                    label.textRole(.rowMeta).foregroundStyle(RowSecondaryInk())
                    VStack(alignment: .leading, spacing: Metrics.space4) {
                        value.textRole(.figure).monospacedDigit().contentTransition(.numericText())
                            .foregroundStyle(warning ? theme.palette.warning : theme.palette.ink)
                        if let detail {
                            detail.textRole(.rowMeta).foregroundStyle(RowSecondaryInk()).help(detail)
                        }
                    }
                }
                sparkline.transaction { $0.animation = nil }
            }
            #if os(iOS)
            // Three figures share a phone's width, so a label or detail takes a second line rather than losing its end, and the
            // figure starts on the page's margin line because nothing hovers it.
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            #else
            .lineLimit(1)
            .padding(theme.density.length(Metrics.space10))
            #endif
            .frame(minWidth: theme.density.length(Metrics.figureWidth), maxWidth: .infinity, alignment: .topLeading)
            .contentShape(.rect(cornerRadius: theme.radius.row))
            .accessibilityElement(children: .combine)
        case .key(let reading, let change, let badge, let polarity):
            VStack(alignment: .leading, spacing: Metrics.space16) {
                VStack(alignment: .leading, spacing: Metrics.space6) {
                    HStack(alignment: .firstTextBaseline) {
                        label.foregroundStyle(theme.palette.secondaryInk)
                        Spacer(minLength: theme.density.length(Metrics.space4))
                        if change.isFinite {
                            let tone = polarity.tone(for: change, in: theme.palette)
                            badge.monospacedDigit()
                                .foregroundStyle(tone)
                                .padding(.horizontal, theme.density.length(Metrics.space6))
                                .padding(.vertical, theme.density.length(Metrics.space2))
                                .background(tone.opacity(0.12), in: .rect(cornerRadius: theme.radius.badge))
                                .layoutPriority(1)
                        }
                    }
                    .textRole(.rowMeta)
                    reading.contentTransition(.numericText())
                }
                sparkline.transaction { $0.animation = nil }
            }
            .lineLimit(1)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct FigureSparkline: View {
    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hidden
    @Environment(\.pixelLength) private var pixel
    let points: [TrendPoint]
    let average: Double?
    let domain: ClosedRange<Double>
    let slot: Int?
    let warning: Bool
    let height: CGFloat

    init(samples: [Double], slot: Int?, warning: Bool, height: CGFloat = Metrics.space24) {
        self.height = height
        points = normalizedTrend(samples)
        average = points.average
        domain = samples.count > 1 ? 0...Double(samples.count - 1) : -1...1
        self.slot = slot
        self.warning = warning
    }

    var body: some View {
        if !hidden.contains(0), let average {
            let hue = warning ? ChartPalette.marker(theme.palette.warning, in: theme.palette) : ChartPalette.color(slot ?? 0)
            GeometryReader { geometry in
                let size = geometry.size
                let start = 1.5
                let width = max(0, size.width - 2 * start)
                let height = max(0, size.height - 2 * start)
                let samples = points.map { point in
                    let x = (Double(point.id) - domain.lowerBound) / (domain.upperBound - domain.lowerBound) * width + start
                    return ChartPathSample(x: x, start: 0, end: point.value, value: point.value, run: point.run, dot: point.showsDot)
                }
                let path = ChartSeriesPath(samples: samples, width: size.width, filled: true, radius: 1.5) { start + (1 - $0) * height }
                Canvas { context, _ in
                    for value in [0.0, average] {
                        let y = start + (1 - value) * height
                        var rule = Path()
                        rule.move(to: CGPoint(x: 0, y: y))
                        rule.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(
                            rule, with: .color(theme.palette.ink.opacity(0.12)), style: StrokeStyle(lineWidth: pixel, dash: value == 0 ? [] : [2, 2]))
                    }
                    path.draw(in: context, hue: hue, opacity: 0.12, stroke: StrokeStyle(lineWidth: 1.25))
                }
                .flipsForRightToLeftLayoutDirection(true)
            }
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct FigureButtonStyle: ButtonStyle {
    @Environment(\.theme) var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.rowInteraction, RowInteraction(hovering: hovering && enabled, pressed: configuration.isPressed))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .onHover { hovering = $0 }
            .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
    }
}
