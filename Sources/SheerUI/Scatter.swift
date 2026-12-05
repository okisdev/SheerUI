import Charts
import SwiftUI

public struct Scatter: View {
    public struct Point<ID: Hashable>: Identifiable {
        public let id: ID
        public var name: Text
        public var slot: Int
        public var x: Double
        public var y: Double

        public init(id: ID, name: Text, slot: Int, x: Double, y: Double) {
            self.id = id
            self.name = name
            self.slot = slot
            self.x = x
            self.y = y
        }

        public init(id: ID, name: LocalizedStringKey, slot: Int, x: Double, y: Double) {
            self.init(id: id, name: Text(name), slot: slot, x: x, y: y)
        }
    }

    private let plot: AnyView

    public init<ID: Hashable>(
        points: [Point<ID>], x: Text, y: Text, xFormat: @escaping (Double) -> String, yFormat: @escaping (Double) -> String, logX: Bool = false,
        logY: Bool = false
    ) {
        plot = AnyView(ScatterPlot(points: points, x: x, y: y, xFormat: xFormat, yFormat: yFormat, logX: logX, logY: logY))
    }

    public init<ID: Hashable>(
        points: [Point<ID>], x: LocalizedStringKey, y: LocalizedStringKey, xFormat: @escaping (Double) -> String, yFormat: @escaping (Double) -> String,
        logX: Bool = false, logY: Bool = false
    ) {
        self.init(points: points, x: Text(x), y: Text(y), xFormat: xFormat, yFormat: yFormat, logX: logX, logY: logY)
    }

    public init(
        points: [Point<AnyHashable>], x: Text, y: Text, xFormat: @escaping (Double) -> String, yFormat: @escaping (Double) -> String, logX: Bool = false,
        logY: Bool = false
    ) {
        plot = AnyView(ScatterPlot(points: points, x: x, y: y, xFormat: xFormat, yFormat: yFormat, logX: logX, logY: logY))
    }

    public init(
        points: [Point<AnyHashable>], x: LocalizedStringKey, y: LocalizedStringKey, xFormat: @escaping (Double) -> String,
        yFormat: @escaping (Double) -> String,
        logX: Bool = false, logY: Bool = false
    ) {
        self.init(points: points, x: Text(x), y: Text(y), xFormat: xFormat, yFormat: yFormat, logX: logX, logY: logY)
    }

    public var body: some View { plot }
}

private struct ScatterPlot<ID: Hashable>: View {
    typealias Point = Scatter.Point<ID>
    @Environment(\.chartHiddenSeries) private var hidden
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.pixelLength) private var pixel
    private let points: [Point]
    private let coordinates: [CGPoint?]
    private let x: Text
    private let y: Text
    private let xFormat: (Double) -> String
    private let yFormat: (Double) -> String
    @Environment(\.locale) private var locale
    private let xAxis: ScatterAxis
    private let yAxis: ScatterAxis

    init(
        points: [Point], x: Text, y: Text, xFormat: @escaping (Double) -> String, yFormat: @escaping (Double) -> String, logX: Bool = false, logY: Bool = false
    ) {
        self.points = points
        coordinates = points.map { $0.x.isFinite && $0.y.isFinite ? CGPoint(x: $0.x, y: $0.y) : nil }
        let finite = coordinates.compactMap { $0 }
        self.x = x
        self.y = y
        self.xFormat = xFormat
        self.yFormat = yFormat
        xAxis = ScatterAxis(values: finite.map { Double($0.x) }, logarithmic: logX)
        yAxis = ScatterAxis(values: finite.map { Double($0.y) }, logarithmic: logY)
    }

    var body: some View {
        Chart { ChartContentBuilder.buildBlock() }
            .chartXScale(domain: xAxis.domain, range: .plotDimension(padding: 6), type: xAxis.logarithmic ? .log : .linear)
            .chartYScale(domain: yAxis.domain, range: .plotDimension(padding: 6), type: yAxis.logarithmic ? .log : .linear)
            .chartXAxis { marks(axis: xAxis, dimension: .horizontal, format: xFormat) }
            .chartYAxis { marks(axis: yAxis, dimension: .vertical, format: yFormat) }
            .chartXAxisLabel(position: .bottom, alignment: .center) { x.textRole(.rowMeta) }
            .chartYAxisLabel(position: .leading, alignment: .center) { y.textRole(.rowMeta) }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    if let anchor = proxy.plotFrame {
                        let frame = geometry[anchor]
                        ScatterMarks(
                            input: .init(
                                coordinates: coordinates, hidden: hidden, size: frame.size, logX: xAxis.logarithmic, logY: yAxis.logarithmic,
                                direction: direction),
                            project: { coordinate in
                                guard let point = proxy.position(for: (x: xAxis.plotted(coordinate.x), y: yAxis.plotted(coordinate.y))) else { return nil }
                                return CGPoint(x: leadingX(point.x, width: frame.width), y: point.y)
                            },
                            slot: { points[$0].slot }, label: { Text("\(points[$0].name)\n\(values(for: points[$0]))", bundle: .module) }
                        )
                        .position(x: leadingX(frame.midX, width: geometry.size.width), y: frame.midY)
                    }
                }
            }
            .chartAccessibility(
                summary: visiblePoints.max { $0.y < $1.y }.map { Text("\($0.name)\n\(values(for: $0))", bundle: .module) } ?? Text("No data", bundle: .module)
            ) { strings in
                let xTitle = strings.resolve(x)
                let yTitle = strings.resolve(y)
                return ChartAccessibilityData(
                    xAxis: .number(xTitle, xFormat), yTitle: yTitle, yFormat: yFormat,
                    logX: xAxis.logarithmic ? xAxis.domain : nil, logY: yAxis.logarithmic ? yAxis.domain : nil,
                    series: Dictionary(grouping: visiblePoints, by: \.slot).sorted { $0.key < $1.key }.map { slot, group in
                        .init(
                            name: strings.seriesName(slot),
                            points: group.map { point in
                                var label = strings.resolve(point.name)
                                if xAxis.isFloored(point.x) || yAxis.isFloored(point.y) {
                                    let horizontal = xAxis.reading(point.x, format: xFormat, locale: strings.environment.locale)
                                    let vertical = yAxis.reading(point.y, format: yFormat, locale: strings.environment.locale)
                                    let values = strings.localized("\(xTitle): \(horizontal)\n\(yTitle): \(vertical)")
                                    label = strings.localized("\(label)\n\(values)")
                                }
                                return .init(x: xAxis.plotted(point.x), y: yAxis.plotted(point.y), label: label)
                            })
                    })
            }
            .transaction { $0.animation = nil }
    }

    private func leadingX(_ x: CGFloat, width: CGFloat) -> CGFloat {
        direction == .rightToLeft ? width - x : x
    }

    private var visiblePoints: [Point] {
        points.indices.compactMap { coordinates[$0] != nil && !hidden.contains($0) ? points[$0] : nil }
    }

    private func marks(axis: ScatterAxis, dimension: Axis, format: @escaping (Double) -> String) -> some AxisContent {
        AxisMarks(position: dimension == .horizontal ? .bottom : .leading, values: axis.ticks) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: pixel)).foregroundStyle(theme.palette.hairline)
            AxisTick(stroke: StrokeStyle(lineWidth: pixel)).foregroundStyle(theme.palette.hairline)
            if let number = value.as(Double.self) {
                let anchor: UnitPoint =
                    if dimension == .vertical {
                        .trailing
                    } else if number == axis.domain.lowerBound {
                        .topLeading
                    } else if number == axis.domain.upperBound {
                        .topTrailing
                    } else {
                        .top
                    }
                AxisValueLabel(centered: false, anchor: anchor) {
                    Text(verbatim: ChartAxes.valueLabel(number, format: format)).textRole(.rowMeta).monospacedDigit()
                }
            }
        }
    }

    private func values(for point: Point) -> Text {
        let horizontal = ChartAccessibilityText.deferred { [xAxis, xFormat, locale] in xAxis.reading(point.x, format: xFormat, locale: locale) }
        let vertical = ChartAccessibilityText.deferred { [yAxis, yFormat, locale] in yAxis.reading(point.y, format: yFormat, locale: locale) }
        return Text("\(x): \(horizontal)\n\(y): \(vertical)", bundle: .module).monospacedDigit()
    }
}

struct ScatterMarks: View {
    struct Input: Equatable {
        let coordinates: [CGPoint?]
        let hidden: Set<Int>
        let size: CGSize
        let logX: Bool
        let logY: Bool
        let direction: LayoutDirection
    }

    let input: Input
    let project: (CGPoint) -> CGPoint?
    let slot: (Int) -> Int
    let label: (Int) -> Text
    @State private var cache = ChartLayoutCache<Input, ScatterSpatialIndex>()

    var body: some View {
        let index = cache.value(for: input) {
            ScatterSpatialIndex(
                input.coordinates.enumerated().map { offset, coordinate in
                    input.hidden.contains(offset) ? nil : coordinate.flatMap(project)
                })
        }
        Canvas { context, _ in
            for (offset, center) in index.locations.enumerated() {
                guard let center else { continue }
                let bounds = CGRect(x: center.x - 3.5, y: center.y - 3.5, width: 7, height: 7)
                context.fill(Path(ellipseIn: bounds), with: .style(ChartPalette.color(slot(offset)).opacity(0.8)))
            }
        }
        .layoutDirectionBehavior(.mirrors)
        .frame(width: input.size.width, height: input.size.height)
        .modifier(
            ChartPlotHover { pointer, _, _ in
                if let pointer, let offset = index.nearest(to: pointer), let center = index.locations[offset] {
                    Circle()
                        .stroke(ChartPalette.color(slot(offset)), lineWidth: 1)
                        .frame(width: 11, height: 11)
                        .position(center)
                    ChartTooltip(point: pointer) { label(offset) }
                }
            }
        )
        .accessibilityHidden(true)
    }
}

struct ScatterAxis {
    let logarithmic: Bool
    let domain: ClosedRange<Double>
    let ticks: [Double]

    init(values: [Double], logarithmic: Bool) {
        self.logarithmic = logarithmic
        let values = values.filter { $0.isFinite && (!logarithmic || $0 > 0) }
        if logarithmic {
            let first = Int(floor(log10(values.min() ?? 1)))
            let last = max(first + 1, Int(ceil(log10(values.max() ?? 10))))
            let bottom = max(.leastNonzeroMagnitude, pow(10, Double(first)))
            let top = min(.greatestFiniteMagnitude, pow(10, Double(last)))
            domain = bottom...top
            let decades = last - first
            let factors = decades <= 2 ? [1, 2, 5] : [1]
            let stride = max(1, (decades + 6) / 7)
            ticks = Swift.stride(from: first, through: last, by: stride).flatMap { exponent in
                factors.compactMap { factor in Double("\(factor)e\(exponent)") }
            }.filter { $0 >= bottom && $0 <= top }
        } else {
            let low = values.min() ?? 0
            let high = values.max() ?? 1
            if low == high {
                let padding = low == 0 ? 1 : max(abs(low) * 0.05, low.ulp)
                domain = max(-.greatestFiniteMagnitude, low - padding)...min(.greatestFiniteMagnitude, high + padding)
            } else {
                domain = low...high
            }
            ticks = ChartAxes.valueTicks(in: domain)
        }
    }

    func reading(_ value: Double, format: (Double) -> String, locale: Locale) -> String {
        let reading = format(value)
        return isFloored(value) ? String(localized: LocalizedStringResource("\(reading) (shown at axis floor)", locale: locale, bundle: .module)) : reading
    }

    func isFloored(_ value: Double) -> Bool { logarithmic && value <= 0 }

    func plotted(_ value: Double) -> Double { isFloored(value) ? domain.lowerBound : value }
}

struct ScatterSpatialIndex {
    let locations: [CGPoint?]
    private let sorted: [(index: Int, center: CGPoint)]

    init(_ locations: [CGPoint?]) {
        self.locations = locations
        sorted = locations.enumerated().compactMap { index, center in
            center.map { (index, $0) }
        }.sorted { $0.center.x < $1.center.x }
    }

    func nearest(to pointer: CGPoint) -> Int? {
        let radius: CGFloat = 12
        var lower = 0
        var upper = sorted.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if sorted[middle].center.x < pointer.x - radius {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        var nearest: Int?
        var distanceSquared = radius * radius
        for (index, center) in sorted[lower...] {
            let dx = center.x - pointer.x
            if dx > radius { break }
            let dy = center.y - pointer.y
            let distance = dx * dx + dy * dy
            if distance < distanceSquared || (distance == distanceSquared && index > (nearest ?? -1)) {
                nearest = index
                distanceSquared = distance
            }
        }
        return nearest
    }
}
