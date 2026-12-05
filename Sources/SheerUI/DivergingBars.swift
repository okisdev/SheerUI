import SwiftUI

public struct DivergingBars: View {
    public struct Row {
        public var name: Text
        public var left: Double
        public var right: Double
        public var slot: Int

        public init(name: Text, left: Double, right: Double, slot: Int) {
            self.name = name
            self.left = left
            self.right = right
            self.slot = slot
        }

        public init(name: LocalizedStringKey, left: Double, right: Double, slot: Int) {
            self.init(name: Text(name), left: left, right: right, slot: slot)
        }
    }

    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var layoutDirection
    private let rows: [Row]
    private let format: (Double) -> String

    public init(rows: [Row], format: @escaping (Double) -> String) {
        self.rows = rows
        self.format = format
    }

    public var body: some View {
        let peak = rows.reduce(0) { max($0, nonnegativeValue($1.left), nonnegativeValue($1.right)) }
        let scale = DivergingScale(peak: peak)
        Grid(alignment: .leading, horizontalSpacing: theme.density.length(Metrics.space8), verticalSpacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                let left = nonnegativeValue(row.left)
                let right = nonnegativeValue(row.right)
                GridRow {
                    row.name
                    Text(verbatim: format(layoutDirection == .leftToRight ? left : right))
                        .gridColumnAlignment(.trailing)
                    DivergingPlot(left: left, right: right, slot: row.slot, scale: scale)
                        .environment(\.layoutDirection, .leftToRight)
                        .frame(height: 28)
                        .accessibilityHidden(true)
                    Text(verbatim: format(layoutDirection == .leftToRight ? right : left))
                }
            }
        }
        .lineLimit(1)
        .foregroundStyle(theme.palette.ink)
        .textRole(.rowMeta)
        .monospacedDigit()
        .chartAccessibility(summary: rows.isEmpty ? Text("No data", bundle: .module) : Text("Maximum \(format(peak))", bundle: .module)) { strings in
            ChartAccessibilityData(
                xAxis: .categories(rows.map { strings.resolve($0.name) }), yFormat: format,
                series: [
                    .init(
                        name: strings.localized("Left"), points: rows.enumerated().map { .init(x: Double($0.offset), y: nonnegativeValue($0.element.left)) }
                    ),
                    .init(
                        name: strings.localized("Right"),
                        points: rows.enumerated().map { .init(x: Double($0.offset), y: nonnegativeValue($0.element.right)) })
                ])
        }
        .transaction { $0.animation = nil }
    }
}

struct DivergingScale {
    let limit: Double
    let guideCount: Int

    init(peak: Double) {
        guard peak.isFinite, peak > 0 else {
            limit = 1
            guideCount = 5
            return
        }
        let decade = max(pow(10, floor(log10(peak))), .leastNonzeroMagnitude)
        for (factor, count) in [(1.0, 5), (2, 4), (5, 5), (10, 5)] {
            let edge = factor * decade
            if edge > peak {
                limit = min(edge, .greatestFiniteMagnitude)
                guideCount = count
                return
            }
        }
        limit = min(20 * decade, .greatestFiniteMagnitude)
        guideCount = 4
    }
}

private struct DivergingPlot: View {
    @Environment(\.theme) private var theme
    @Environment(\.displayScale) private var displayScale
    let left: Double
    let right: Double
    let slot: Int
    let scale: DivergingScale

    var body: some View {
        Canvas { context, size in
            let center = size.width / 2
            let hairline = 1 / displayScale
            var guides = Path()
            for tick in 1...scale.guideCount {
                let offset = min(center * CGFloat(tick) / CGFloat(scale.guideCount), max(0, center - hairline / 2))
                for x in [center - offset, center + offset] {
                    guides.move(to: CGPoint(x: x, y: 0))
                    guides.addLine(to: CGPoint(x: x, y: size.height))
                }
            }
            context.stroke(guides, with: .color(theme.palette.hairline), style: StrokeStyle(lineWidth: hairline, dash: [2, 2]))
            let leftWidth = center * (left / scale.limit)
            let rightWidth = center * (right / scale.limit)
            let bar = CGRect(x: center - leftWidth, y: (size.height - 8) / 2, width: leftWidth + rightWidth, height: 8)
            context.fill(Path(bar), with: .style(ChartPalette.color(slot)))
            let axis = CGRect(x: center - hairline / 2, y: 0, width: hairline, height: size.height)
            context.fill(Path(axis), with: .color(theme.palette.secondaryInk))
        }
    }
}
