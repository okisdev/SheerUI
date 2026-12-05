import Charts
import SwiftUI

public struct DonutChart: View {
    @Environment(\.chartHiddenSeries) private var hidden
    private let parts: [CapacityPart]
    private let total: Double?
    private let format: (Double) -> String
    private let center: Text?
    private let ledger: Bool
    private let layout = ChartLayoutCache<Set<Int>, DonutData>()

    /// - Parameter ledger: Lists every part with its value beside or under the ring; off where the page already lists them.
    public init(parts: [CapacityPart], total: Double? = nil, format: @escaping (Double) -> String, center: Text? = nil, ledger: Bool = true) {
        self.parts = parts
        self.total = total
        self.format = format
        self.center = center
        self.ledger = ledger
    }

    public init(parts: [CapacityPart], total: Double? = nil, format: @escaping (Double) -> String, center: LocalizedStringKey, ledger: Bool = true) {
        self.init(parts: parts, total: total, format: format, center: Text(center), ledger: ledger)
    }

    public var body: some View {
        let data = layout.value(for: hidden) { DonutData(parts: parts, total: total, hidden: hidden) }
        DonutPlot(data: data, parts: parts, format: format, center: center, ledger: ledger)
            .chartAccessibility(summary: data.summary(parts: parts, hidden: hidden, format: format, center: center)) { strings in
                ChartAccessibilityData(parts: parts.visibleChartSeries(hiding: hidden), strings: strings, format: format, unused: data.unusedValue)
            }
            .transaction { $0.animation = nil }
    }
}

struct DonutPlot: View {
    let data: DonutData
    let parts: [CapacityPart]
    let format: (Double) -> String
    let center: Text?
    var ledger = true
    @Environment(\.layoutDirection) private var direction
    @Environment(\.theme) private var theme
    @Environment(\.chartHighlightedSlot) private var sharedSlot
    @State private var highlighted: Int?

    /// The row under the pointer, here or in whatever shares the highlighted slot.
    private func selection(in data: DonutData) -> CapacitySegment? {
        if let sharedSlot { return sharedSlot.wrappedValue.flatMap { slot in data.rows.first { $0.slot == slot } } }
        return highlighted.flatMap { id in data.rows.first { $0.id == id } }
    }

    private func highlight(_ id: Int?, in data: DonutData) {
        highlighted = id
        sharedSlot?.wrappedValue = id.flatMap { id in data.rows.first { $0.id == id }?.slot }
    }

    var body: some View {
        let selected = selection(in: data)
        Group {
            if ledger {
                PartChartLayout(sideBySideAt: 420, horizontalGap: Metrics.space16, verticalGap: Metrics.space8) {
                    ring(data, selected: selected).chartRowBounds(0)
                    CapacityLedger(segments: data.rows, parts: parts, format: format, spacing: 0, rowHeight: Metrics.space24, highlighted: selected?.id)
                        .chartRowBounds(1)
                }
            } else {
                ring(data, selected: selected).aspectRatio(1, contentMode: .fit).chartRowBounds(0).frame(maxWidth: .infinity)
            }
        }
        .overlayPreferenceValue(ChartRowBounds.self) { anchors in
            GeometryReader { geometry in
                let frames = anchors.mapValues { anchor in
                    var frame = geometry[anchor]
                    if direction == .rightToLeft { frame.origin.x = geometry.size.width - frame.maxX }
                    return frame
                }
                Color.clear
                    .modifier(
                        ChartPointerTracking { point in
                            highlight(point.flatMap { data.part(at: $0, plot: frames[0] ?? .zero, ledger: frames[1] ?? .zero) }, in: data)
                        }
                    )
                    .accessibilityHidden(true)
            }
        }
        .transformPreference(ChartRowBounds.self) { $0.removeAll() }
        .transaction { $0.animation = nil }
    }

    private func ring(_ data: DonutData, selected: CapacitySegment?) -> some View {
        Chart {
            ForEach(data.sectors) { sector in
                SectorMark(angle: .value("", sector.fraction), innerRadius: .ratio(DonutData.innerRadius), angularInset: DonutData.sectorInset)
                    .foregroundStyle(sector.style)
                    .opacity(selected == nil || selected?.id == sector.id ? 1 : 0.35)
            }
            if !data.sectors.isEmpty && data.unused > 0 {
                SectorMark(angle: .value("", data.unused), innerRadius: .ratio(DonutData.innerRadius))
                    .foregroundStyle(.clear)
                    .accessibilityHidden(true)
            }
        }
        .chartLegend(.hidden)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .overlay {
            GeometryReader { geometry in
                let radius = min(geometry.size.width, geometry.size.height) / 2
                reading(data, selected: selected)
                    .frame(width: radius, height: radius)
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
            }
        }
    }

    private func reading(_ data: DonutData, selected: CapacitySegment?) -> some View {
        VStack(spacing: Metrics.space2) {
            if let selected {
                selected.name(in: parts).textRole(.rowMeta)
            }
            (selected?.formattedValue(format) ?? center ?? data.formattedTotal(format))
                .textRole(.figure)
                .minimumScaleFactor(0.5)
            if let selected {
                Text(selected.fraction, format: .percent.precision(.significantDigits(1...3)))
                    .textRole(.rowMeta)
                    .foregroundStyle(theme.palette.secondaryInk)
            } else {
                Text("Total", bundle: .module)
                    .textRole(.rowMeta)
                    .foregroundStyle(theme.palette.secondaryInk)
            }
        }
        .foregroundStyle(theme.palette.ink)
        .monospacedDigit()
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

struct DonutData {
    static let innerRadius: CGFloat = 0.62
    static let sectorInset: CGFloat = 0.75
    let rows: [CapacitySegment]
    let sectors: [CapacitySegment]
    let unused: Double
    let unusedValue: Double?
    private let total: Double

    init(parts: [CapacityPart], total: Double?, hidden: Set<Int> = []) {
        let sum = parts.reduce(0) { $0 + nonnegativeValue($1.value) }
        self.total = total.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } ?? sum
        rows = CapacitySegment.folded(parts, total: total ?? 0, hiding: hidden, includingZeros: true)
        sectors = rows.filter { $0.fraction > 0 }
        unused = max(0, 1 - sectors.reduce(0) { $0 + $1.fraction })
        let hiddenTotal = hidden.reduce(0.0) { $0 + (parts.indices.contains($1) ? nonnegativeValue(parts[$1].value) : 0) }
        let remaining = (self.total > sum ? self.total - sum : 0) + hiddenTotal
        unusedValue = !sectors.isEmpty && unused > 0 && remaining > 0 ? remaining : nil
    }

    func summary(parts: [CapacityPart], hidden: Set<Int>, format: @escaping (Double) -> String, center: Text?) -> Text {
        var lines = [center ?? formattedTotal(format), Text("Total", bundle: .module)]
        lines += parts.readings(segments: rows, hiding: hidden, format: format)
        if let unusedValue {
            let value = unusedValue.isFinite ? format(unusedValue) : "≥" + format(.greatestFiniteMagnitude)
            lines.append(Text("\(Text("Unused", bundle: .module)): \(value)", bundle: .module))
        }
        return chartSummary(lines)
    }

    func formattedTotal(_ format: (Double) -> String) -> Text {
        Text(verbatim: total.isFinite ? format(total) : "≥" + format(.greatestFiniteMagnitude))
    }

    func part(at point: CGPoint, plot: CGRect, ledger: CGRect) -> Int? {
        if ledger.contains(point) {
            return chartCell(at: point.y - ledger.minY, length: Metrics.space24, count: rows.count).map { rows[$0].id }
        }
        let dx = point.x - plot.midX
        let dy = point.y - plot.midY
        let distance = hypot(dx, dy)
        let radius = min(plot.width, plot.height) / 2
        guard radius > 0, distance >= radius * Self.innerRadius, distance <= radius else { return nil }
        let turn = atan2(dx, -dy) / (2 * .pi)
        let value = turn < 0 ? turn + 1 : turn
        var end = 0.0
        for sector in sectors {
            let start = end
            end += sector.fraction
            if value < end {
                if sector.fraction == 1 { return sector.id }
                let boundary = min(value - start, end - value) * 2 * .pi
                return boundary >= .pi / 2 || distance * sin(boundary) >= Self.sectorInset ? sector.id : nil
            }
        }
        return nil
    }
}
