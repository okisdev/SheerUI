import SwiftUI

func clampedFraction(_ value: Double) -> Double {
    value.isNaN ? 0 : min(max(value, 0), 1)
}

func nonnegativeValue(_ value: Double) -> Double {
    value.isFinite ? max(0, value) : 0
}

extension Array {
    func visibleChartSeries(hiding hidden: Set<Int>) -> Self {
        guard !hidden.isEmpty else { return self }
        return enumerated().compactMap { hidden.contains($0.offset) ? nil : $0.element }
    }
}

@MainActor
final class ChartLayoutCache<Key: Equatable, Value> {
    private var entry: (key: Key, value: Value)?

    func value(for key: Key, make: () -> Value) -> Value {
        if let entry, entry.key == key { return entry.value }
        let value = make()
        entry = (key, value)
        return value
    }
}

public struct Meter: View {
    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hiddenSeries
    private let value: Double
    private let warning: Bool

    public init(value: Double, warning: Bool = false) {
        self.value = value
        self.warning = warning
    }

    public var body: some View {
        let hidden = hiddenSeries.contains(0)
        GeometryReader { geometry in
            Capsule()
                .fill(warning ? AnyShapeStyle(theme.palette.warning) : theme.palette.accentStyle)
                .frame(width: hidden ? 0 : geometry.size.width * clampedFraction(value))
        }
        .frame(height: theme.density.length(Metrics.space4))
        .background(theme.palette.control, in: .capsule)
        .clipShape(.capsule)
        .chartAccessibility(summary: hidden ? Text("No data", bundle: .module) : Text(clampedFraction(value), format: .percent)) { strings in
            ChartAccessibilityData(
                yFormat: strings.percent.format, series: hidden ? [] : [.init(points: [.init(x: 1, y: clampedFraction(value))])])
        }
        .transaction { $0.animation = nil }
    }
}

public struct ShareBar: View {
    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hiddenSeries
    private let fraction: Double
    private let slot: Int?

    public init(fraction: Double) {
        self.fraction = clampedFraction(fraction)
        self.slot = nil
    }

    public init(fraction: Double, slot: Int) {
        self.fraction = clampedFraction(fraction)
        self.slot = slot
    }

    public var body: some View {
        let hidden = hiddenSeries.contains(0)
        GeometryReader { geometry in
            RoundedRectangle(cornerRadius: 2)
                .fill(slot.map(ChartPalette.color) ?? theme.palette.accentStyle)
                .frame(width: hidden ? 0 : geometry.size.width * fraction)
        }
        .frame(width: theme.density.length(Metrics.meterWidth), height: 4)
        .background(theme.palette.ink.opacity(0.045), in: .rect(cornerRadius: 2))
        .chartAccessibility(summary: hidden ? Text("No data", bundle: .module) : Text(fraction, format: .percent)) { strings in
            ChartAccessibilityData(yFormat: strings.percent.format, series: hidden ? [] : [.init(points: [.init(x: 1, y: fraction)])])
        }
        .transaction { $0.animation = nil }
    }
}

public struct RankedBars: View {
    public struct Row {
        public var name: Text
        public var value: Text
        public var fraction: Double
        public var slot: Int

        public init(name: Text, value: Text, fraction: Double, slot: Int) {
            self.name = name
            self.value = value
            self.fraction = fraction
            self.slot = slot
        }

        public init(name: LocalizedStringKey, value: Text, fraction: Double, slot: Int) {
            self.init(name: Text(name), value: value, fraction: fraction, slot: slot)
        }
    }

    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hiddenSeries
    @State private var expanded = false
    private let rows: [Row]
    private let limit: Int
    private let columns: Int

    public init(rows: [Row], limit: Int = 10) {
        self.init(rows: rows, limit: limit, columns: 1)
    }

    public init(rows: [Row], limit: Int = 10, columns: Int) {
        self.columns = columns
        self.rows = rows
        self.limit = max(0, limit)
    }

    public var body: some View {
        let indices = rows.indices.filter { !hiddenSeries.contains($0) }
        let visible = indices.prefix(expanded ? indices.count : limit)
        let overflow = max(0, indices.count - limit)
        let peak = indices.reduce(0) { max($0, clampedFraction(rows[$1].fraction)) }
        let length = theme.density.length
        VStack(alignment: .leading, spacing: length(Metrics.space6)) {
            Group {
                if columns == 2, visible.count > 1 {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: length(Metrics.space24)) {
                            let middle = (visible.count + 1) / 2
                            let minimum = length(Metrics.figureWidth)
                            column(visible.prefix(middle), peak: peak).frame(minWidth: minimum, idealWidth: minimum)
                            column(visible.dropFirst(middle), peak: peak).frame(minWidth: minimum, idealWidth: minimum)
                        }
                        column(visible, peak: peak)
                    }
                } else {
                    column(visible, peak: peak)
                }
            }
            .foregroundStyle(theme.palette.ink)
            .lineLimit(1)
            if overflow > 0 {
                Button {
                    expanded.toggle()
                } label: {
                    expanded ? Text("Collapse", bundle: .module) : Text("Show \(overflow) more", bundle: .module)
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.palette.accentStyle)
            }
        }
        .textRole(.rowMeta)
        .chartAccessibility(
            summary: chartSummary(visible.map { Text("\(rows[$0].name): \(rows[$0].value)", bundle: .module) })
        ) { strings in
            ChartAccessibilityData(
                xAxis: .categories(indices.map { strings.resolve(rows[$0].name) }), yFormat: strings.percent.format,
                series: [
                    .init(
                        points: indices.enumerated().map { offset, index in
                            .init(x: Double(offset), y: clampedFraction(rows[index].fraction), label: strings.resolve(rows[index].value))
                        })
                ])
        }
        .accessibilityActions {
            if overflow > 0 {
                Button {
                    expanded.toggle()
                } label: {
                    expanded ? Text("Collapse", bundle: .module) : Text("Show \(overflow) more", bundle: .module)
                }
            }
        }
        .transaction { $0.animation = nil }
    }

    private func column(_ indices: ArraySlice<Int>, peak: Double) -> some View {
        let length = theme.density.length
        return RankedBarLayout(spacing: length(Metrics.space8)) {
            ForEach(indices, id: \.self) { index in
                let row = rows[index]
                let share = clampedFraction(row.fraction)
                row.name.truncationMode(.middle).help(row.name)
                GeometryReader { geometry in
                    RoundedRectangle(cornerRadius: Metrics.space3)
                        .fill(ChartPalette.color(row.slot))
                        .frame(width: geometry.size.width * (peak > 0 ? share / peak : 0))
                }
                .frame(height: Metrics.space8)
                .accessibilityHidden(true)
                HStack(spacing: length(Metrics.space6)) {
                    row.value
                    Text(share, format: .percent.precision(.fractionLength(0...1)))
                }
                .monospacedDigit()
                .foregroundStyle(theme.palette.secondaryInk)
            }
        }
    }
}

private struct RankedBarLayout: Layout {
    let spacing: CGFloat

    struct Cache {
        var name: CGFloat = 0
        var reading: CGFloat = 0
        var heights: [CGFloat] = []
    }

    func makeCache(subviews: Subviews) -> Cache {
        var cache = Cache()
        for index in stride(from: 0, to: subviews.count, by: 3) {
            let name = subviews[index].sizeThatFits(.unspecified)
            let reading = subviews[index + 2].sizeThatFits(.unspecified)
            cache.name = max(cache.name, name.width)
            cache.reading = max(cache.reading, reading.width)
            cache.heights.append(max(name.height, Metrics.space28, reading.height))
        }
        return cache
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let ideal = cache.name + cache.reading + 2 * spacing + Metrics.meterWidth
        return CGSize(
            width: proposal.width ?? ideal, height: cache.heights.reduce(0, +) + CGFloat(max(0, cache.heights.count - 1)) * Metrics.space4)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let gap = min(spacing, bounds.width / 2)
        let available = bounds.width - 2 * gap
        let name = min(cache.name, bounds.width * 0.4, available)
        let reading = min(cache.reading, max(0, available - name - Metrics.space8))
        let bar = available - name - reading
        var y = bounds.minY
        for (row, height) in cache.heights.enumerated() {
            let center = y + height / 2
            let index = row * 3
            subviews[index].place(at: CGPoint(x: bounds.minX, y: center), anchor: .leading, proposal: .init(width: name, height: height))
            subviews[index + 1].place(at: CGPoint(x: bounds.minX + name + gap, y: center), anchor: .leading, proposal: .init(width: bar, height: height))
            subviews[index + 2].place(at: CGPoint(x: bounds.maxX, y: center), anchor: .trailing, proposal: .init(width: reading, height: height))
            y += height + Metrics.space4
        }
    }
}

public struct CapacityPart {
    public var name: Text
    public var slot: Int
    public var value: Double

    public init(name: Text, slot: Int, value: Double) {
        self.name = name
        self.slot = slot
        self.value = value
    }

    public init(name: LocalizedStringKey, slot: Int, value: Double) {
        self.init(name: Text(name), slot: slot, value: value)
    }
}

extension Array where Element == CapacityPart {
    func readings(segments: [CapacitySegment], hiding hidden: Set<Int>, format: ((Double) -> String)? = nil) -> [Text] {
        guard !segments.isEmpty else { return [] }
        let visible = visibleChartSeries(hiding: hidden)
        if visible.count <= CapacitySegment.coloredCount {
            return visible.map { part in
                let value = nonnegativeValue(part.value)
                let reading = format.map { Text(verbatim: $0(value)) } ?? Text(value, format: .number)
                return Text("\(part.name): \(reading)", bundle: .module)
            }
        }
        return segments.map { segment in
            let reading = format.map(segment.formattedValue) ?? Text(segment.value, format: .number)
            return Text("\(segment.name(in: self)): \(reading)", bundle: .module)
        }
    }
}

struct CapacitySegment: Identifiable {
    let id: Int
    let slot: Int?
    let value: Double
    let fraction: Double
    var exceedsFiniteRange = false

    var style: AnyShapeStyle {
        ChartPalette.color(slot ?? ChartPalette.otherSlot)
    }

    func name(in parts: [CapacityPart]) -> Text {
        slot == nil ? Text("Other", bundle: .module) : parts[id].name
    }

    func formattedValue(_ format: @escaping (Double) -> String) -> Text {
        ChartAccessibilityText.deferred { (exceedsFiniteRange ? "≥" : "") + format(value) }
    }

    static let coloredCount = 8

    static func folded(_ parts: [CapacityPart], total: Double, hiding hidden: Set<Int> = [], includingZeros: Bool = false) -> [Self] {
        let capacity = nonnegativeValue(total)
        let divisor = max(capacity, parts.lazy.map { nonnegativeValue($0.value) }.max() ?? 0, Double.leastNonzeroMagnitude).binade
        let used = parts.reduce(0) { $0 + nonnegativeValue($1.value) / divisor }
        let limit = max(capacity / divisor, used)
        var result: [Self] = []
        var positiveCount = 0
        var remainder = 0.0
        var remainderFraction = 0.0
        var exceedsFiniteRange = false
        for (index, part) in parts.enumerated() {
            guard nonnegativeValue(part.value) > 0 else {
                if includingZeros && !hidden.contains(index) {
                    result.append(Self(id: index, slot: part.slot, value: 0, fraction: 0))
                }
                continue
            }
            positiveCount += 1
            guard !hidden.contains(index) else { continue }
            let fraction = (part.value / divisor) / limit
            if positiveCount <= coloredCount {
                result.append(Self(id: index, slot: part.slot, value: part.value, fraction: fraction))
            } else {
                if min(remainder, part.value) > Double.greatestFiniteMagnitude - max(remainder, part.value) {
                    exceedsFiniteRange = true
                    remainder = .greatestFiniteMagnitude
                } else {
                    remainder += part.value
                }
                remainderFraction += fraction
            }
        }
        if remainder > 0 {
            result.append(
                Self(id: parts.count, slot: nil, value: remainder, fraction: clampedFraction(remainderFraction), exceedsFiniteRange: exceedsFiniteRange))
        }
        return result
    }
}

public struct CapacityBar: View {
    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hiddenSeries
    private let parts: [CapacityPart]
    private let total: Double

    private let layout = ChartLayoutCache<Set<Int>, [CapacitySegment]>()

    public init(parts: [CapacityPart], total: Double) {
        self.parts = parts
        self.total = total
    }

    public var body: some View {
        let segments = layout.value(for: hiddenSeries) { CapacitySegment.folded(parts, total: total, hiding: hiddenSeries) }
        GeometryReader { geometry in
            let gap = min(Metrics.space1, geometry.size.width / CGFloat(max(segments.count - 1, 1)))
            let available = max(0, geometry.size.width - gap * CGFloat(max(segments.count - 1, 0)))
            HStack(spacing: gap) {
                ForEach(segments) { segment in
                    Rectangle()
                        .fill(segment.style)
                        .frame(width: available * segment.fraction)
                }
            }
        }
        .frame(height: Metrics.space12)
        .background(theme.palette.ink.opacity(0.045))
        .clipShape(.rect(cornerRadius: Metrics.space4))
        .chartAccessibility(
            summary: chartSummary(
                [Text(clampedFraction(segments.reduce(0) { $0 + $1.fraction }), format: .percent)] + parts.readings(segments: segments, hiding: hiddenSeries))
        ) { strings in
            ChartAccessibilityData(parts: parts.visibleChartSeries(hiding: hiddenSeries), strings: strings)
        }
        .transaction { $0.animation = nil }
    }
}

/// Every part keeps its name; parts folded into the bar's overflow segment use a neutral dot.
public struct CapacityLegend: View {
    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hiddenSeries
    private let parts: [CapacityPart]
    private let colored: Set<Int>
    private let format: (Double) -> String

    public init(parts: [CapacityPart], format: @escaping (Double) -> String) {
        self.parts = parts
        self.format = format
        colored = Set(parts.indices.lazy.filter { nonnegativeValue(parts[$0].value) > 0 }.prefix(CapacitySegment.coloredCount))
    }

    public var body: some View {
        let length = theme.density.length
        let columnWidth: CGFloat = 260
        let columnSpacing = length(Metrics.space16)
        let columns = [GridItem(.adaptive(minimum: columnWidth, maximum: columnWidth), spacing: columnSpacing, alignment: .leading)]
        LazyVGrid(columns: columns, alignment: .leading, spacing: length(Metrics.space8)) {
            ForEach(parts.indices.filter { !hiddenSeries.contains($0) }, id: \.self) { index in
                let part = parts[index]
                HStack(spacing: length(Metrics.space8)) {
                    Circle()
                        .fill(colored.contains(index) ? ChartPalette.color(part.slot) : ChartPalette.other)
                        .frame(width: length(Metrics.space6), height: length(Metrics.space6))
                        .accessibilityHidden(true)
                    part.name
                        .lineLimit(1)
                    Text(verbatim: format(nonnegativeValue(part.value)))
                        .lineLimit(1)
                        .layoutPriority(1)
                        .monospacedDigit()
                        .foregroundStyle(theme.palette.secondaryInk)
                }
                .frame(minHeight: Metrics.space24)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: 4 * columnWidth + 3 * columnSpacing, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(theme.palette.ink)
        .textRole(.rowMeta)
        .transaction { $0.animation = nil }
    }
}

extension ChartAccessibilityData {
    @MainActor init(parts: [CapacityPart], strings: ChartDescriptorStrings, format: ((Double) -> String)? = nil, unused: Double? = nil) {
        var names = parts.map { strings.resolve($0.name) }
        var points = parts.enumerated().map { Point(x: Double($0.offset), y: nonnegativeValue($0.element.value)) }
        if let unused {
            names.append(strings.localized("Unused"))
            points.append(Point(x: Double(points.count), y: min(unused, .greatestFiniteMagnitude)))
        }
        self.init(xAxis: .categories(names), yFormat: format, series: [.init(points: points)])
    }
}
