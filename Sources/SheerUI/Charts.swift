import Charts
import SwiftUI

public enum ChartPalette {
    public static func color(_ slot: Int) -> AnyShapeStyle {
        AnyShapeStyle(SeriesStyle(slot: slot))
    }

    public static var other: AnyShapeStyle { AnyShapeStyle(OtherStyle()) }

    /// The slot of a series that sums the parts left out of a chart; it draws in `other`.
    public static let otherSlot = Int.min

    static func marker(_ tone: Color?, in palette: Theme.Palette) -> AnyShapeStyle {
        AnyShapeStyle(tone ?? palette.secondaryInk)
    }

    private struct OtherStyle: ShapeStyle {
        func resolve(in environment: EnvironmentValues) -> Color {
            environment.theme.palette.ink.opacity(0.3)
        }
    }

    private struct SeriesStyle: ShapeStyle {
        let slot: Int

        func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
            environment.theme.palette.series(slot)
        }
    }
}

extension Theme.Palette {
    func series(_ slot: Int) -> AnyShapeStyle {
        slot == ChartPalette.otherSlot ? AnyShapeStyle(ink.opacity(0.3)) : AnyShapeStyle(kind(slot))
    }
}

enum ChartName {
    case verbatim(String), localized(LocalizedStringResource)

    func string(in locale: Locale) -> String {
        switch self {
        case .verbatim(let string): return string
        case .localized(var resource):
            resource.locale = locale
            return String(localized: resource)
        }
    }
}

public struct ChartSeries {
    public var name: Text {
        didSet { accessibilityName = nil }
    }
    private var accessibilityName: ChartName?

    @MainActor func descriptorName(in strings: ChartDescriptorStrings) -> String {
        accessibilityName?.string(in: strings.environment.locale) ?? strings.resolve(name)
    }
    public var slot: Int
    public var points: [(date: Date, value: Double)]

    fileprivate let gaps: Set<Date>?

    public init(name: Text, slot: Int, points: [(date: Date, value: Double)]) {
        self.name = name
        self.slot = slot
        self.points = points
        gaps = nil
    }

    @_disfavoredOverload
    public init(name: String, slot: Int, points: [(date: Date, value: Double)]) {
        self.init(name: Text(verbatim: name), slot: slot, points: points)
        accessibilityName = .verbatim(name)
    }

    public init(name: LocalizedStringResource, slot: Int, points: [(date: Date, value: Double)]) {
        self.init(name: Text(name), slot: slot, points: points)
        accessibilityName = .localized(name)
    }

    @_disfavoredOverload
    public init(name: LocalizedStringKey, slot: Int, points: [(date: Date, value: Double)]) {
        self.init(name: Text(name), slot: slot, points: points)
    }

    public init(name: Text, slot: Int, points: [(date: Date, value: Double?)]) {
        self.name = name
        self.slot = slot
        self.points = points.compactMap { date, value in value.map { (date, $0) } }
        gaps = Set(points.compactMap { $0.value == nil ? $0.date : nil })
    }

    @_disfavoredOverload
    public init(name: String, slot: Int, points: [(date: Date, value: Double?)]) {
        self.init(name: Text(verbatim: name), slot: slot, points: points)
        accessibilityName = .verbatim(name)
    }

    public init(name: LocalizedStringResource, slot: Int, points: [(date: Date, value: Double?)]) {
        self.init(name: Text(name), slot: slot, points: points)
        accessibilityName = .localized(name)
    }

    @_disfavoredOverload
    public init(name: LocalizedStringKey, slot: Int, points: [(date: Date, value: Double?)]) {
        self.init(name: Text(name), slot: slot, points: points)
    }
}

public struct ChartReference {
    public var value: Double
    public var name: Text {
        didSet { accessibilityName = nil }
    }
    private var accessibilityName: ChartName?

    @MainActor func descriptorName(in strings: ChartDescriptorStrings) -> String {
        accessibilityName?.string(in: strings.environment.locale) ?? strings.resolve(name)
    }

    public init(value: Double, name: Text) {
        self.value = value
        self.name = name
    }

    public init(value: Double, name: LocalizedStringResource) {
        self.init(value: value, name: Text(name))
        accessibilityName = .localized(name)
    }

    @_disfavoredOverload
    public init(value: Double, name: LocalizedStringKey) {
        self.init(value: value, name: Text(name))
    }
}

public struct ChartMarker {
    public var date: Date
    public var name: Text
    public var tone: Color?

    public init(date: Date, name: Text) {
        self.init(date: date, name: name, tone: nil)
    }

    public init(date: Date, name: Text, tone: Color?) {
        self.tone = tone
        self.date = date
        self.name = name
    }

    public init(date: Date, name: LocalizedStringKey) {
        self.init(date: date, name: Text(name))
    }

    public init(date: Date, name: LocalizedStringKey, tone: Color?) {
        self.init(date: date, name: Text(name), tone: tone)
    }
}

public struct SampleChart: View {
    @Environment(\.theme) private var theme
    public enum Mode: Sendable, Hashable {
        case stacked
        case area
        /// The first series rises above zero; the remaining series stack below it on the same scale.
        case mirrored
        case mirroredStacked(below: Set<Int>)
        case line
        case step

        fileprivate var isArea: Bool {
            switch self {
            case .area, .stacked, .mirrored, .mirroredStacked: true
            case .line, .step: false
            }
        }

        fileprivate var isMirroredStacked: Bool {
            if case .mirroredStacked = self { return true }
            return false
        }

        fileprivate func stacksBelow(_ index: Int) -> Bool {
            switch self {
            case .mirrored: index > 0
            case .mirroredStacked(let below): below.contains(index)
            case .stacked, .area, .line, .step: false
            }
        }
    }

    @Environment(\.chartHiddenSeries) private var hidden
    @Environment(\.chartPlotHeight) private var plotHeight
    private(set) var presentation: SampleChartPresentation
    private let height: CGFloat?

    public init(
        series: [ChartSeries], mode: Mode = .stacked, ceiling: Double? = nil, minimumPeak: Double = 1,
        span: TimeInterval? = nil, height: CGFloat, valueScale: ChartValueScale = .decimal, format: @escaping (Double) -> String
    ) {
        self.init(
            series: series, mode: mode, ceiling: ceiling, minimumPeak: minimumPeak, span: span, domain: nil, height: height, valueScale: valueScale,
            format: format)
    }

    public init(
        series: [ChartSeries], mode: Mode = .stacked, ceiling: Double? = nil, minimumPeak: Double = 1,
        span: TimeInterval? = nil, valueScale: ChartValueScale = .decimal, format: @escaping (Double) -> String
    ) {
        self.init(series: series, mode: mode, ceiling: ceiling, minimumPeak: minimumPeak, span: span, domain: nil, valueScale: valueScale, format: format)
    }

    public init(
        series: [ChartSeries], mode: Mode = .stacked, ceiling: Double? = nil, minimumPeak: Double = 1, span: TimeInterval? = nil,
        domain: ClosedRange<Date>? = nil, references: [ChartReference] = [], markers: [ChartMarker] = [], height: CGFloat? = nil,
        valueScale: ChartValueScale = .decimal, format: @escaping (Double) -> String
    ) {
        self.init(
            series: series, mode: mode, ceiling: ceiling, minimumPeak: minimumPeak, span: span, domain: domain, references: references, markers: markers,
            height: height, valueScale: valueScale, peak: false, format: format)
    }

    public init(
        series: [ChartSeries], mode: Mode = .stacked, ceiling: Double? = nil, minimumPeak: Double = 1, span: TimeInterval? = nil,
        domain: ClosedRange<Date>? = nil, references: [ChartReference] = [], markers: [ChartMarker] = [], height: CGFloat? = nil,
        valueScale: ChartValueScale = .decimal, peak: Bool = false, format: @escaping (Double) -> String
    ) {
        let data = SampleChartData(
            series: series, mode: mode, ceiling: ceiling, minimumPeak: minimumPeak, span: span, domain: domain, references: references, markers: markers,
            valueScale: valueScale, peak: peak, format: format)
        presentation = SampleChartPresentation(data: data)
        self.height = height
    }

    @_disfavoredOverload
    public init(
        series: [ChartSeries], mode: Mode = .stacked, ceiling: Double? = nil, minimumPeak: Double = 1,
        span: TimeInterval? = nil, height: CGFloat, format: @escaping (Double) -> String
    ) {
        self.init(series: series, mode: mode, ceiling: ceiling, minimumPeak: minimumPeak, span: span, height: height, valueScale: .decimal, format: format)
    }

    @_disfavoredOverload
    public init(
        series: [ChartSeries], mode: Mode = .stacked, ceiling: Double? = nil, minimumPeak: Double = 1,
        span: TimeInterval? = nil, format: @escaping (Double) -> String
    ) {
        self.init(series: series, mode: mode, ceiling: ceiling, minimumPeak: minimumPeak, span: span, valueScale: .decimal, format: format)
    }

    @_disfavoredOverload
    public init(
        series: [ChartSeries], mode: Mode = .stacked, ceiling: Double? = nil, minimumPeak: Double = 1, span: TimeInterval? = nil,
        domain: ClosedRange<Date>? = nil, references: [ChartReference] = [], markers: [ChartMarker] = [], height: CGFloat? = nil,
        format: @escaping (Double) -> String
    ) {
        self.init(
            series: series, mode: mode, ceiling: ceiling, minimumPeak: minimumPeak, span: span, domain: domain, references: references, markers: markers,
            height: height, valueScale: .decimal, format: format)
    }

    public var legend: ChartLegend {
        let data = presentation.data
        let runs = Dictionary(grouping: data.segments, by: \.series)
        return ChartLegend(
            items: data.series.enumerated().map { index, series in
                let segments = runs[index] ?? []
                return ChartLegend.Item(name: series.name, slot: series.slot) { date in
                    let point =
                        date.map { moment in
                            segments.point(at: moment, mode: data.mode)
                        } ?? segments.last?.points.last
                    let peak = date.flatMap { presentation.peak(series: index, at: $0) }
                    return Text(verbatim: (peak ?? point?.value).map(data.format) ?? "–")
                }
            })
    }

    /// Share the selection with the plot by applying `chartLegendSelection(_:)` to their common ancestor.
    public func legendTable(columns: [Text], values: @escaping (Int) -> [Text]) -> some View {
        SampleLegendTable(series: presentation.data.series, columns: columns, values: values)
    }

    @_disfavoredOverload
    public func legendTable(columns: [LocalizedStringKey], values: @escaping (Int) -> [Text]) -> some View {
        legendTable(columns: columns.map { Text($0) }, values: values)
    }

    public func forecast(to value: Double, name: Text) -> Self {
        forecast(to: ChartReference(value: value, name: name))
    }

    public func forecast(to value: Double, name: LocalizedStringResource) -> Self {
        forecast(to: ChartReference(value: value, name: name))
    }

    @_disfavoredOverload
    public func forecast(to value: Double, name: LocalizedStringKey) -> Self {
        forecast(to: ChartReference(value: value, name: name))
    }

    private func forecast(to target: ChartReference) -> Self {
        var chart = self
        chart.presentation = SampleChartPresentation(data: presentation.data, target: target)
        return chart
    }

    public var body: some View {
        let readings = presentation.readings(hidden: hidden)
        SampleChartPlot(readings: readings)
            .chartPointerOverlay { proxy, frame in
                SampleChartPointer(readings: readings, drawing: readings.drawing(proxy: proxy, size: frame.size), proxy: proxy, frame: frame)
            }
            .frame(height: max(0, plotHeight ?? height ?? theme.density.chartHeight))
            .modifier(
                ChartAccessibilityElement(summary: { readings.summary }) { environment in
                    SampleChartAccessibility(readings: readings, environment: environment).makeChartDescriptor()
                }
            )
            .preference(key: ChartForecastCrossing.self, value: readings.data.crossing)
            .transaction { $0.animation = nil }
    }
}

private struct SampleLegendTable: View {
    @Environment(\.chartLegendSelection) private var selection
    @Environment(\.theme) private var theme
    @State private var local: Set<Int> = []
    let series: [ChartSeries]
    let columns: [Text]
    let values: (Int) -> [Text]

    var body: some View {
        let hidden = selection ?? $local
        VStack(spacing: 0) {
            row(cells: columns) { Color.clear }
                .foregroundStyle(theme.palette.secondaryInk)
                .accessibilityAddTraits(.isHeader)
            ForEach(series.indices, id: \.self) { index in
                let item = series[index]
                let isHidden = hidden.wrappedValue.contains(index)
                Button {
                    ChartLegend.toggle(index, count: series.count, hidden: &hidden.wrappedValue)
                } label: {
                    row(cells: values(index)) {
                        HStack(spacing: Metrics.space6) {
                            Circle().fill(ChartPalette.color(item.slot)).frame(width: Metrics.space6, height: Metrics.space6)
                                .accessibilityHidden(true)
                            item.name
                        }
                    }
                    .opacity(isHidden ? 0.4 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isHidden ? [] : .isSelected)
            }
        }
        .textRole(.rowMeta)
        .foregroundStyle(theme.palette.ink)
        .monospacedDigit()
        .lineLimit(1)
    }

    private func row(cells: [Text], @ViewBuilder leading: () -> some View) -> some View {
        HStack(spacing: Metrics.space8) {
            leading().frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            ForEach(columns.indices, id: \.self) { column in
                (cells.indices.contains(column) ? cells[column] : Text(verbatim: ""))
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(height: Metrics.space28)
        .contentShape(.rect)
    }
}

/// The crossing date for the last visible series, or the current date if it has reached the target.
public struct ChartForecastCrossing: PreferenceKey {
    public static var defaultValue: Date? { nil }
    public static func reduce(value: inout Date?, nextValue: () -> Date?) { value = nextValue() ?? value }
}

struct SampleChartScale {
    var domain: ClosedRange<Double>

    init(segments: [SampleChartData.Segment], mode: SampleChart.Mode, ceiling: Double?, minimumPeak: Double, references: [ChartReference]) {
        let edges = segments.lazy.flatMap(\.points).map(\.end)
        let upperPeak = max(0, edges.max() ?? 0)
        let lowerPeak = max(0, -(edges.min() ?? 0))
        let limit = Double.greatestFiniteMagnitude / 2
        let upper = min(upperPeak, limit)
        let lower = min(lowerPeak, limit)
        let peak = mode.isMirroredStacked ? max(upper, lower) : upper + lower
        let fixed = ceiling.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let extent = fixed ?? max(peak, nonnegativeValue(minimumPeak))
        let safeExtent = extent > 0 ? (mode.isMirroredStacked ? min(extent, limit) : extent) : 1
        let lowerShare = mode == .mirrored ? (peak > 0 ? lower / peak : 0.5) : 0
        var bottom = -safeExtent * lowerShare
        var top = safeExtent * (1 - lowerShare)
        for reference in references where reference.value.isFinite {
            bottom = min(bottom, reference.value)
            top = max(top, reference.value)
        }
        domain = Self.valueDomain(bottom...top, mode: mode)
    }

    fileprivate static func valueDomain(_ bounds: ClosedRange<Double>, mode: SampleChart.Mode) -> ClosedRange<Double> {
        guard mode.isMirroredStacked else { return bounds }
        let peak = max(abs(bounds.lowerBound), abs(bounds.upperBound))
        return -peak...peak
    }
}

struct SampleChartData {
    struct Column {
        let date: Date
        let samples: [Double?]
    }

    struct Point {
        let date: Date
        let start: Double
        let end: Double
        let value: Double
    }

    struct Segment: Identifiable {
        let id: Int
        let series: Int
        let points: [Point]
    }

    let mode: SampleChart.Mode
    let showsPeak: Bool
    let series: [ChartSeries]
    private let valueScale: ChartValueScale
    let format: (Double) -> String
    private(set) var segments: [Segment]
    let references: [ChartReference]
    let markers: [ChartMarker]
    let showsTimeAxis: Bool
    let recordingStart: Date?
    let columns: [Column]
    private(set) var scale: SampleChartScale
    private(set) var domain: ClosedRange<Date>
    private(set) var projection: SampleChartProjection?
    private(set) var crossing: Date?
    let moments: [Date]

    init(
        series: [ChartSeries], mode: SampleChart.Mode, ceiling: Double?, minimumPeak: Double, span: TimeInterval? = nil,
        domain requestedDomain: ClosedRange<Date>? = nil, references: [ChartReference] = [], markers: [ChartMarker] = [],
        valueScale: ChartValueScale = .decimal, peak: Bool = false, format: @escaping (Double) -> String = { $0.formatted() }
    ) {
        self.mode = mode
        showsPeak = peak
        self.series = series
        self.valueScale = valueScale
        self.format = format
        var values: [Date: [Double?]] = [:]
        let empty = [Double?](repeating: nil, count: series.count)
        for (index, item) in series.enumerated() {
            for point in item.points where point.date.timeIntervalSinceReferenceDate.isFinite {
                let sum = (values[point.date]?[index] ?? 0) + nonnegativeValue(point.value)
                values[point.date, default: empty][index] = min(sum, .greatestFiniteMagnitude)
            }
            for gap in item.gaps ?? [] where gap.timeIntervalSinceReferenceDate.isFinite {
                values[gap, default: empty][index] = nil
            }
        }
        let all = values.sorted { $0.key < $1.key }.map { Column(date: $0.key, samples: $0.value) }
        let oldest = all.first?.date ?? Date(timeIntervalSinceReferenceDate: 0)
        let newest = all.last?.date ?? oldest
        if let requestedDomain, requestedDomain.lowerBound.timeIntervalSinceReferenceDate.isFinite,
            requestedDomain.upperBound.timeIntervalSinceReferenceDate.isFinite
        {
            domain = requestedDomain
        } else if let span, span.isFinite && span > 0 {
            domain = newest.addingTimeInterval(-span)...newest
        } else if newest > oldest {
            domain = oldest...newest
        } else {
            domain = oldest.addingTimeInterval(-0.5)...newest.addingTimeInterval(0.5)
        }
        columns = all.filter { [domain] in domain.contains($0.date) }
        showsTimeAxis = requestedDomain != nil || !mode.isArea
        let firstSample = all.first { $0.samples.contains { $0 != nil } }?.date
        recordingStart = firstSample.flatMap { [domain] date in
            requestedDomain != nil && date > domain.lowerBound && domain.contains(date) ? date : nil
        }
        self.references = references.filter { $0.value.isFinite }
        self.markers = markers.filter { [domain] in $0.date.timeIntervalSinceReferenceDate.isFinite && domain.contains($0.date) }
        moments = self.markers.isEmpty ? columns.map(\.date) : Set(columns.map(\.date) + self.markers.map(\.date)).sorted()
        segments = Self.makeSegments(series: series, mode: mode, columns: columns, history: all)
        scale = SampleChartScale(segments: segments, mode: mode, ceiling: ceiling, minimumPeak: minimumPeak, references: self.references)
    }

    private static func makeSegments(series: [ChartSeries], mode: SampleChart.Mode, columns: [Column], history: [Column]) -> [Segment] {
        var segments: [Segment] = []
        for (index, item) in series.enumerated() {
            var maximumInterval = TimeInterval.infinity
            if item.gaps == nil {
                let dates = history.compactMap { $0.samples[index] == nil ? nil : $0.date }
                let intervals = zip(dates, dates.dropFirst()).map { $1.timeIntervalSince($0) }.sorted()
                if !intervals.isEmpty { maximumInterval = 1.5 * intervals[(intervals.count - 1) / 2] }
            }
            let runs = gapSegments(columns: columns, series: index, gaps: item.gaps, maximumInterval: maximumInterval)
            for run in runs {
                var points: [Point] = []
                var previous: (index: Int, value: Double)?
                for column in run {
                    guard let sample = columns[column].samples[index] else { continue }
                    let first = mode.isArea && mode != .area ? previous.map { $0.index + 1 } ?? column : column
                    for i in first...column {
                        let date = columns[i].date
                        var value = sample
                        if i < column, let previous {
                            let origin = columns[previous.index].date
                            let fraction = date.timeIntervalSince(origin) / columns[column].date.timeIntervalSince(origin)
                            value = previous.value + (sample - previous.value) * fraction
                        }
                        points.append(Point(date: date, start: 0, end: value, value: value))
                    }
                    previous = (column, sample)
                }
                segments.append(Segment(id: segments.count, series: index, points: points))
            }
        }
        return stacked(segments, mode: mode)
    }

    private static func stacked(_ segments: [Segment], mode: SampleChart.Mode) -> [Segment] {
        guard mode.isArea, mode != .area else { return segments }
        var above: [Date: Double] = [:]
        var below: [Date: Double] = [:]
        return segments.map { segment in
            let downward = mode.stacksBelow(segment.series)
            let points = segment.points.map { point in
                let start = downward ? below[point.date, default: 0] : above[point.date, default: 0]
                let end = start + (downward ? -point.value : point.value)
                if downward { below[point.date] = end } else { above[point.date] = end }
                return Point(date: point.date, start: start, end: end, value: point.value)
            }
            return Segment(id: segment.id, series: segment.series, points: points)
        }
    }

    static func gapSegments(columns: [Column], series: Int, gaps: Set<Date>?, maximumInterval: TimeInterval) -> [[Int]] {
        var runs: [[Int]] = []
        var previous: Date?
        for (i, column) in columns.enumerated() {
            if gaps?.contains(column.date) == true { previous = nil }
            guard column.samples[series] != nil else { continue }
            if let previous, column.date.timeIntervalSince(previous) <= maximumInterval {
                runs[runs.count - 1].append(i)
            } else {
                runs.append([i])
            }
            previous = column.date
        }
        return runs
    }

    func nearest(to date: Date) -> Column? {
        columns.nearest(to: date, by: \.date)
    }

    func hoverDate(at date: Date) -> Date {
        guard let first = moments.first, let last = moments.last, (first...last).contains(date) else { return date }
        return moments.nearest(to: date, by: \.self) ?? date
    }

    var valueTicks: [Double] { ChartAxes.valueTicks(in: scale.domain, valueScale: valueScale) }

    func axisLabel(_ value: Double) -> String {
        ChartAxes.valueLabel(mode.isMirroredStacked ? abs(value) : value, format: format)
    }

    func forecasts(to target: ChartReference, now: Date = .now) -> [Int: SampleChartForecast] {
        guard target.value.isFinite else { return [:] }
        let horizon = 3 * domain.upperBound.timeIntervalSince(domain.lowerBound)
        var forecasts: [Int: SampleChartForecast] = [:]
        for index in series.indices {
            guard let forecast = SampleChartForecast(columns: columns, series: index, target: target, now: now) else { continue }
            if case .projected(let projection) = forecast, projection.crossing.timeIntervalSince(domain.upperBound) > horizon { continue }
            forecasts[index] = forecast
        }
        return forecasts
    }

    func displaying(hidden: Set<Int>, forecasts: [Int: SampleChartForecast] = [:]) -> Self {
        var drawing = self
        if !hidden.isEmpty {
            drawing.segments = Self.stacked(segments.filter { !hidden.contains($0.series) }, mode: mode)
        }
        guard !forecasts.isEmpty else { return drawing }
        let lastVisible = series.indices.last { !hidden.contains($0) }
        let ends = Dictionary(grouping: segments, by: \.series)
        for (index, forecast) in forecasts {
            if case .reached(let date) = forecast, index == lastVisible { drawing.crossing = date }
            guard case .projected(var projection) = forecast, let end = ends[index]?.last?.points.last else { continue }
            let sign = mode.stacksBelow(index) ? -1.0 : 1.0
            let start = sign * projection.startValue
            let finish = sign * projection.endValue
            let low = min(drawing.scale.domain.lowerBound, start, finish, end.start + start, end.start + finish)
            let high = max(drawing.scale.domain.upperBound, start, finish, end.start + start, end.start + finish)
            guard low.isFinite, high.isFinite else { continue }
            drawing.domain = domain.lowerBound...max(drawing.domain.upperBound, projection.crossing)
            drawing.scale.domain = SampleChartScale.valueDomain(low...high, mode: mode)
            if index == lastVisible, let visibleEnd = drawing.segments.last(where: { $0.series == index })?.points.last {
                projection.startValue = visibleEnd.start + start
                projection.endValue = visibleEnd.start + finish
                drawing.projection = projection
                drawing.crossing = projection.crossing
            }
        }
        return drawing
    }
}

extension Array {
    func insertionIndex<Value: Comparable>(for value: Value, by key: KeyPath<Element, Value>) -> Int {
        var lower = 0
        var upper = count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if self[middle][keyPath: key] < value { lower = middle + 1 } else { upper = middle }
        }
        return lower
    }

    func nearest(to date: Date, by key: KeyPath<Element, Date>) -> Element? {
        let i = insertionIndex(for: date, by: key)
        guard i > 0 else { return first }
        guard i < count else { return last }
        return date.timeIntervalSince(self[i - 1][keyPath: key]) <= self[i][keyPath: key].timeIntervalSince(date) ? self[i - 1] : self[i]
    }
}

private extension Array where Element == SampleChartData.Segment {
    func point(at date: Date, mode: SampleChart.Mode) -> SampleChartData.Point? {
        segment(at: date)?.point(at: date, mode: mode)
    }

    func segment(at date: Date) -> SampleChartData.Segment? {
        let i = insertionIndex(for: date, by: \.endDate)
        guard i < count, let first = self[i].points.first, first.date <= date else { return nil }
        return self[i]
    }
}

extension SampleChartData.Segment {
    fileprivate var endDate: Date { points[points.count - 1].date }

    func point(at date: Date, mode: SampleChart.Mode) -> SampleChartData.Point? {
        guard let first = points.first, let last = points.last, (first.date...last.date).contains(date) else { return nil }
        let i = points.insertionIndex(for: date, by: \.date)
        let next = points[i]
        if next.date == date { return next }
        let previous = points[i - 1]
        if mode == .step { return previous }
        let t = date.timeIntervalSince(previous.date) / next.date.timeIntervalSince(previous.date)
        func interpolate(_ a: Double, _ b: Double) -> Double { a * (1 - t) + b * t }
        return .init(
            date: date, start: interpolate(previous.start, next.start), end: interpolate(previous.end, next.end), value: interpolate(previous.value, next.value)
        )
    }
}

struct SampleChartProjection {
    let series: Int
    let target: ChartReference
    let start: Date
    let crossing: Date
    var startValue: Double
    var endValue: Double
}

enum SampleChartForecast {
    case reached(Date)
    case projected(SampleChartProjection)

    init?(columns: [SampleChartData.Column], series: Int, target: ChartReference, now: Date) {
        let samples = columns.compactMap { column in column.samples[series].map { (date: column.date, value: $0) } }
        guard let first = samples.first, let last = samples.last, target.value.isFinite else { return nil }
        if last.value == target.value {
            self = .reached(now)
            return
        }
        guard first.date < last.date else { return nil }
        let duration = last.date.timeIntervalSince(first.date)
        let magnitude = samples.map(\.value).max() ?? 0
        guard magnitude > 0, duration.isFinite else { return nil }
        let n = Double(samples.count)
        let x = samples.map { $0.date.timeIntervalSince(last.date) / duration }
        let y = samples.map { $0.value / magnitude }
        let meanX = x.reduce(0, +) / n
        let meanY = y.reduce(0, +) / n
        var covariance = 0.0
        var variance = 0.0
        for i in x.indices {
            covariance += (x[i] - meanX) * (y[i] - meanY)
            variance += (x[i] - meanX) * (x[i] - meanX)
        }
        let slope = covariance / variance
        guard slope.isFinite, slope != 0 else { return nil }
        if slope > 0 ? last.value > target.value : last.value < target.value {
            self = .reached(now)
            return
        }
        let intercept = meanY - slope * meanX
        let delta = (target.value / magnitude - intercept) / slope * duration
        let crossing = last.date.addingTimeInterval(delta)
        guard crossing > last.date, crossing.timeIntervalSinceReferenceDate.isFinite, (intercept * magnitude).isFinite else { return nil }
        self = .projected(
            .init(
                series: series, target: target, start: last.date, crossing: crossing, startValue: intercept * magnitude,
                endValue: target.value))
    }
}

struct SampleChartReading {
    struct Row: Identifiable {
        let id: Int
        let run: Int
        let point: SampleChartData.Point
    }

    struct Side {
        let rows: [Row]
        let total: Double

        init(rows: [Row]) {
            self.rows = rows
            total = min(rows.reduce(0) { $0 + $1.point.value }, .greatestFiniteMagnitude)
        }
    }

    let points: [Row]
    let rows: ArraySlice<Row>
    let more: Int
    let sides: (above: Side, below: Side)?

    let markers: [ChartMarker]
    var showsTooltip: Bool { sides != nil || !rows.isEmpty || !markers.isEmpty }

    init(points: [Row], markers: [ChartMarker], mode: SampleChart.Mode) {
        self.points = points
        self.markers = markers
        if case .mirroredStacked(let below) = mode, !points.isEmpty {
            sides = (
                Side(rows: points.filter { !below.contains($0.id) }),
                Side(rows: points.filter { below.contains($0.id) })
            )
            rows = []
            more = 0
            return
        }
        sides = nil
        let sorted = points.filter { $0.point.value != 0 }.sorted {
            $0.point.value == $1.point.value ? $0.id < $1.id : $0.point.value > $1.point.value
        }
        rows = sorted.prefix(8)
        more = sorted.count - rows.count
    }
}

@MainActor final class SampleChartPresentation {
    let data: SampleChartData
    private let forecasts: [Int: SampleChartForecast]
    private var cached: (hidden: Set<Int>, readings: SampleChartReadings)?

    init(data: SampleChartData, target: ChartReference? = nil) {
        self.data = data
        forecasts = target.map { data.forecasts(to: $0) } ?? [:]
    }

    func peak(series: Int, at date: Date) -> Double? {
        cached?.readings.peak(series: series, at: date)
    }

    func readings(hidden: Set<Int>) -> SampleChartReadings {
        if let cached, cached.hidden == hidden { return cached.readings }
        let drawing = data.displaying(hidden: hidden, forecasts: forecasts)
        let readings = SampleChartReadings(data: drawing)
        cached = (hidden, readings)
        return readings
    }
}

final class SampleChartReadings {
    let data: SampleChartData
    let runs: [[SampleChartData.Segment]]
    private let markers: [Date: [ChartMarker]]
    @MainActor private(set) var drawing: SampleChartDrawing?

    init(data: SampleChartData) {
        self.data = data
        let grouped = Dictionary(grouping: data.segments, by: \.series)
        runs = data.series.indices.map { grouped[$0] ?? [] }
        markers = Dictionary(grouping: data.markers, by: \.date)
    }

    @MainActor lazy var summary: Text = chartSummary(
        runs.enumerated().compactMap { index, runs in
            guard let latest = runs.last?.points.last?.value, let peak = runs.lazy.flatMap(\.points).map(\.value).max() else { return nil }
            let latestValue = ChartAccessibilityText.deferred { [data] in data.format(latest) }
            let peakValue = latest == peak ? latestValue : ChartAccessibilityText.deferred { [data] in data.format(peak) }
            let values = Text("Latest \(latestValue), peak \(peakValue)", bundle: .module)
            return chartSummary([data.series[index].name, values])
        })

    @MainActor func drawing(proxy: ChartProxy, size: CGSize) -> SampleChartDrawing? {
        guard let lower = proxy.position(for: (x: data.domain.lowerBound, y: data.scale.domain.lowerBound)),
            let upper = proxy.position(for: (x: data.domain.upperBound, y: data.scale.domain.upperBound)), lower.x.isFinite, lower.y.isFinite, upper.x.isFinite,
            upper.y.isFinite
        else { return nil }
        return drawing(in: SamplePlotScale(time: data.domain, values: data.scale.domain, size: size, lower: lower, upper: upper))
    }

    @MainActor func drawing(in scale: SamplePlotScale) -> SampleChartDrawing {
        if let drawing, drawing.scale == scale { return drawing }
        let drawing = SampleChartDrawing(readings: self, scale: scale)
        self.drawing = drawing
        return drawing
    }

    @MainActor func peak(series: Int, at date: Date) -> Double? {
        guard let drawing, let segment = runs[series].segment(at: date) else { return nil }
        return drawing.paths[series].peak(at: drawing.scale.x(date), run: segment.id)
    }

    func points(at date: Date) -> [SampleChartReading.Row] {
        runs.compactMap { segments in
            guard let segment = segments.segment(at: date), let point = segment.point(at: date, mode: data.mode) else { return nil }
            return SampleChartReading.Row(id: segment.series, run: segment.id, point: point)
        }
    }

    func reading(at date: Date, points: [SampleChartReading.Row]? = nil, drawing: SampleChartDrawing? = nil) -> SampleChartReading? {
        let index = data.moments.insertionIndex(for: date, by: \.self)
        guard index < data.moments.count, data.moments[index] == date else { return nil }
        var rows = points ?? self.points(at: date)
        if let drawing {
            let x = drawing.scale.x(date)
            for i in rows.indices {
                let id = rows[i].id
                if let peak = drawing.paths[id].peak(at: x, run: rows[i].run) {
                    let point = rows[i].point
                    rows[i] = .init(id: id, run: rows[i].run, point: .init(date: point.date, start: point.start, end: point.end, value: peak))
                }
            }
        }
        return SampleChartReading(points: rows, markers: markers[date] ?? [], mode: data.mode)
    }
}

struct SamplePlotScale: Equatable {
    let time: ClosedRange<Date>
    let values: ClosedRange<Double>
    let size: CGSize
    let lower: CGPoint
    let upper: CGPoint

    func x(_ date: Date) -> CGFloat {
        let span = time.upperBound.timeIntervalSince(time.lowerBound)
        guard span > 0 else { return lower.x }
        let fraction: Double
        if span.isFinite {
            fraction = date.timeIntervalSince(time.lowerBound) / span
        } else {
            let start = time.lowerBound.timeIntervalSinceReferenceDate / 2
            fraction = (date.timeIntervalSinceReferenceDate / 2 - start) / (time.upperBound.timeIntervalSinceReferenceDate / 2 - start)
        }
        return lower.x + fraction * (upper.x - lower.x)
    }

    func y(_ value: Double) -> CGFloat {
        let clamped = min(max(value, values.lowerBound), values.upperBound)
        let factor = (values.upperBound - values.lowerBound).isFinite ? 1.0 : 0.5
        let start = values.lowerBound * factor
        let fraction = (clamped * factor - start) / (values.upperBound * factor - start)
        return lower.y + fraction * (upper.y - lower.y)
    }
}

final class SampleChartDrawing {
    struct Peak {
        let row: SampleChartReading.Row
        let center: CGPoint

        var bounds: CGRect { CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5) }
    }

    let scale: SamplePlotScale
    let paths: [ChartSeriesPath]
    let peaks: [Peak]
    let forecast: Path

    init(readings: SampleChartReadings, scale: SamplePlotScale) {
        self.scale = scale
        let data = readings.data
        var peaks: [Peak] = []
        paths = readings.runs.map { segments in
            var samples: [ChartPathSample] = []
            var peak: SampleChartReading.Row?
            var peakIndex: Int?
            for segment in segments {
                for point in segment.points {
                    if data.showsPeak, point.value > (peak?.point.value ?? -.infinity) {
                        peak = .init(id: segment.series, run: segment.id, point: point)
                        peakIndex = samples.count
                    }
                    samples.append(
                        ChartPathSample(
                            x: scale.x(point.date), start: min(max(point.start, -.greatestFiniteMagnitude), .greatestFiniteMagnitude),
                            end: min(max(point.end, -.greatestFiniteMagnitude), .greatestFiniteMagnitude), value: point.value, run: segment.id))
                }
            }
            if let peak {
                peaks.append(Peak(row: peak, center: CGPoint(x: scale.x(peak.point.date), y: scale.y(peak.point.end))))
            }
            return ChartSeriesPath(
                samples: samples, width: scale.size.width, filled: data.mode.isArea, stepped: data.mode == .step, radius: sqrt(12 / .pi),
                peakIndex: peakIndex, y: scale.y)
        }
        self.peaks = peaks
        var forecast = Path()
        if let projection = data.projection {
            forecast.move(to: CGPoint(x: scale.x(projection.start), y: scale.y(projection.startValue)))
            forecast.addLine(to: CGPoint(x: scale.x(projection.crossing), y: scale.y(projection.endValue)))
        }
        self.forecast = forecast
    }

    func peak(at point: CGPoint) -> Peak? {
        var closest: Peak?
        var distance: CGFloat = 2.5
        for peak in peaks {
            let offset = hypot(point.x - peak.center.x, point.y - peak.center.y)
            if offset <= distance {
                closest = peak
                distance = offset
            }
        }
        return closest
    }
}

struct ChartPlotGeometry: PreferenceKey {
    let proxy: ChartProxy
    let bounds: Anchor<CGRect>
    static var defaultValue: Self? { nil }
    static func reduce(value: inout Self?, nextValue: () -> Self?) { value = nextValue() ?? value }
}

extension View {
    func chartPointerOverlay<Overlay: View>(@ViewBuilder _ overlay: @escaping (ChartProxy, CGRect) -> Overlay) -> some View {
        environment(\.chartHover, nil)
            .overlayPreferenceValue(ChartPlotGeometry.self) { plot in
                if let plot {
                    GeometryReader { geometry in overlay(plot.proxy, geometry[plot.bounds]) }
                }
            }
            .transformPreference(ChartPlotGeometry.self) { $0 = nil }
    }
}

private struct SampleChartPlot: View {
    @Environment(\.theme) private var theme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.locale) private var locale
    let readings: SampleChartReadings
    private var data: SampleChartData { readings.data }

    private var ticks: [ChartAxes.TimeTick] {
        guard data.showsTimeAxis else { return [] }
        var calendar = calendar
        calendar.timeZone = timeZone
        return ChartAxes.timeTicks(in: data.domain, calendar: calendar, locale: locale)
    }

    private var labelHeight: CGFloat { max(14, theme.type.rowMeta.size + 3) }
    private var header: CGFloat { data.recordingStart == nil ? 0 : labelHeight }

    var body: some View {
        let ticks = ticks
        let axisLines = ticks.contains { $0.label.contains("\n") } ? 2 : 1
        GeometryReader { geometry in
            chart(ticks: ticks, height: geometry.size.height)
        }
        .padding(.bottom, ticks.isEmpty ? 0 : CGFloat(axisLines) * labelHeight + 3)
    }

    private func chart(ticks: [ChartAxes.TimeTick], height: CGFloat) -> some View {
        let inset = ChartAxes.referenceHeadroom(
            values: data.references.map(\.value), domain: data.scale.domain, height: height, labelHeight: labelHeight, header: header)
        let valueTicks = data.valueTicks
        return Chart {
            if let date = data.recordingStart {
                let label = Text("Recording starts", bundle: .module)
                RuleMark(x: .value(label, date))
                    .foregroundStyle(theme.palette.ink.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1 / displayScale))
            }
            ForEach(data.references.indices, id: \.self) { index in
                let reference = data.references[index]
                RuleMark(y: .value(reference.name, reference.value))
                    .foregroundStyle(theme.palette.secondaryInk)
                    .lineStyle(StrokeStyle(lineWidth: 1 / displayScale, dash: [4, 3]))
                    .accessibilityHidden(true)
            }
            ForEach(data.markers.indices, id: \.self) { index in
                let marker = data.markers[index]
                PointMark(x: .value(marker.name, marker.date), y: .value(marker.name, 0))
                    .symbolSize(CGSize(width: 5, height: 5))
                    .foregroundStyle(ChartPalette.marker(marker.tone, in: theme.palette))
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: valueTicks) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1 / displayScale))
                    .foregroundStyle(theme.palette.ink.opacity(0.07))
                if let value = value.as(Double.self) {
                    AxisValueLabel(anchor: valueTicks.count > 1 && value == valueTicks.last ? .topLeading : nil) {
                        Text(verbatim: data.axisLabel(value)).textRole(.rowMeta).monospacedDigit().accessibilityHidden(true)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartXScale(domain: data.domain)
        .chartYScale(domain: data.scale.domain, range: .plotDimension(startPadding: 3, endPadding: inset))
        .chartBackground { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    let frame = geometry[anchor]
                    if let drawing = readings.drawing(proxy: proxy, size: frame.size) {
                        SampleChartCanvas(readings: readings, drawing: drawing)
                            .frame(width: frame.width, height: frame.height)
                            .position(x: frame.midX, y: frame.midY)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    let frame = geometry[anchor]
                    timeLabels(ticks, proxy: proxy, frame: frame)
                    if let date = data.recordingStart, let position = proxy.position(forX: date) {
                        let x = frame.minX + position
                        let leading = x < frame.midX
                        let width = leading ? frame.maxX - x : x - frame.minX
                        Text("Recording starts", bundle: .module)
                            .textRole(.rowMeta)
                            .foregroundStyle(theme.palette.secondaryInk)
                            .lineLimit(1)
                            .padding(.horizontal, 3)
                            .frame(width: max(0, width), alignment: leading ? .leading : .trailing)
                            .position(x: x + (leading ? width / 2 : -width / 2), y: frame.minY + theme.type.rowMeta.size / 2 + 1)
                            .accessibilityHidden(true)
                    }
                    referenceLabels(proxy: proxy, frame: frame)
                }
            }
            .preference(key: ChartPlotGeometry.self, value: proxy.plotFrame.map { .init(proxy: proxy, bounds: $0) })
        }
    }

    private func timeLabels(_ ticks: [ChartAxes.TimeTick], proxy: ChartProxy, frame: CGRect) -> some View {
        let labels = ticks.compactMap { tick in proxy.position(forX: tick.date).map { (x: $0, text: tick.label) } }.sorted { $0.x < $1.x }
        return ChartTimeLabels(labels: labels)
            .frame(width: frame.width, height: 2 * labelHeight)
            .position(x: frame.midX, y: frame.maxY + 3 + labelHeight)
            .accessibilityHidden(true)
    }

    private func referenceLabels(proxy: ChartProxy, frame: CGRect) -> some View {
        let targets = data.references.map { (proxy.position(forY: $0.value) ?? 0) - labelHeight / 2 - 2 }
        let first = header + labelHeight / 2
        let positions = ChartAxes.labelPositions(targets, in: first...max(first, frame.height - labelHeight / 2), spacing: labelHeight)
        return ForEach(data.references.indices, id: \.self) { index in
            data.references[index].name
                .textRole(.rowMeta)
                .foregroundStyle(theme.palette.secondaryInk)
                .lineLimit(1)
                .frame(width: frame.width, alignment: .trailing)
                .position(x: frame.midX, y: frame.minY + positions[index])
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SampleChartCanvas: View {
    let readings: SampleChartReadings
    let drawing: SampleChartDrawing
    private var data: SampleChartData { readings.data }

    var body: some View {
        Canvas { context, _ in
            let stroke = StrokeStyle(lineWidth: data.mode.isArea ? 1.25 : 1.5, lineCap: .round, lineJoin: .round)
            for (series, path) in zip(data.series, drawing.paths) {
                path.draw(in: context, hue: ChartPalette.color(series.slot), opacity: 0.22, stroke: stroke)
            }
            if let projection = data.projection {
                context.stroke(
                    drawing.forecast, with: .style(ChartPalette.color(data.series[projection.series].slot)),
                    style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
            for peak in drawing.peaks {
                context.fill(Path(ellipseIn: peak.bounds), with: .style(ChartPalette.color(data.series[peak.row.id].slot)))
            }
        }
        .allowsHitTesting(false)
    }
}

private struct SampleChartPointer: View {
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel
    let readings: SampleChartReadings
    let drawing: SampleChartDrawing?
    private var data: SampleChartData { readings.data }
    let proxy: ChartProxy
    let frame: CGRect

    var body: some View {
        Color.clear
            .frame(width: frame.width, height: frame.height)
            .modifier(
                ChartPlotHover(moment: { point in
                    drawing?.peak(at: point)?.row.point.date ?? proxy.value(atX: point.x, as: Date.self).map(data.hoverDate)
                }) { pointer, date, _ in
                    let peak = pointer.flatMap { drawing?.peak(at: $0)?.row }
                    if let date = peak?.point.date ?? date, data.domain.contains(date), let x = proxy.position(forX: date) {
                        Rectangle().fill(theme.palette.secondaryInk)
                            .frame(width: pixel, height: frame.height)
                            .position(x: x, y: frame.height / 2)
                        let points = readings.points(at: date)
                        ForEach(points) { row in
                            let value = min(max(row.point.end, data.scale.domain.lowerBound), data.scale.domain.upperBound)
                            if let y = drawing?.paths[row.id].sampledY(at: x, run: row.run) ?? proxy.position(forY: value) {
                                Circle().fill(ChartPalette.color(data.series[row.id].slot))
                                    .frame(width: 5, height: 5)
                                    .position(x: x, y: y)
                            }
                        }
                        if let pointer, let reading = readings.reading(at: date, points: points, drawing: drawing) {
                            if peak != nil || reading.showsTooltip {
                                ChartTooltip(point: pointer) {
                                    SampleChartTooltip(series: data.series, date: date, reading: reading, peak: peak, format: data.format)
                                }
                            }
                        }
                    }
                }
            )
            .modifier(ChartPlotBrush(scale: RowTimeScale(domain: data.domain, width: frame.width)))
            .position(x: frame.midX, y: frame.midY)
            .accessibilityHidden(true)
    }
}

struct SampleChartTooltip: View {
    @Environment(\.theme) private var theme
    let series: [ChartSeries]
    let date: Date
    let reading: SampleChartReading
    var peak: SampleChartReading.Row? = nil
    let format: (Double) -> String

    private var length: (CGFloat) -> CGFloat { theme.density.length }

    var body: some View {
        VStack(alignment: .leading, spacing: length(Metrics.space6)) {
            Text(date, format: .dateTime.month(.abbreviated).day().hour().minute().second())
                .foregroundStyle(theme.palette.secondaryInk)
            if let peak {
                layer(peak)
            } else if let sides = reading.sides {
                side(sides.above, title: Text("Total above zero", bundle: .module))
                side(sides.below, title: Text("Total below zero", bundle: .module))
            } else {
                ForEach(reading.rows, content: layer)
                if reading.more > 0 { chartOverflowLabel(reading.more) }
            }
            ForEach(reading.markers.indices, id: \.self) { reading.markers[$0].name }
        }
    }

    private func side(_ side: SampleChartReading.Side, title: Text) -> some View {
        VStack(alignment: .leading, spacing: length(Metrics.space6)) {
            HStack(spacing: length(Metrics.space8)) {
                title
                Spacer(minLength: length(Metrics.space8))
                Text(verbatim: format(side.total)).monospacedDigit()
            }
            .foregroundStyle(theme.palette.secondaryInk)
            ForEach(side.rows, content: layer)
        }
    }

    private func layer(_ row: SampleChartReading.Row) -> some View {
        HStack(spacing: length(Metrics.space8)) {
            Circle().fill(ChartPalette.color(series[row.id].slot)).frame(width: length(Metrics.space6), height: length(Metrics.space6))
            series[row.id].name.lineLimit(1)
            Spacer(minLength: length(Metrics.space8))
            Text(verbatim: format(row.point.value)).monospacedDigit()
        }
    }
}

struct ChartTimeLabels: View {
    let labels: [(x: CGFloat, text: String)]
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            let texts = labels.map { context.resolve(Text(verbatim: $0.text).monospacedDigit()) }
            let widths = zip(labels, texts).map { ($0.x, $1.measure(in: CGSize(width: .infinity, height: size.height)).width) }
            let ranges = ChartAxes.timeLabelRanges(widths, width: size.width)
            for (text, range) in zip(texts, ranges) {
                guard let range else { continue }
                let x = context.environment.layoutDirection == .rightToLeft ? size.width - range.upperBound : range.lowerBound
                context.draw(text, in: CGRect(x: x, y: 0, width: range.upperBound - range.lowerBound, height: size.height))
            }
        }
        .textRole(.rowMeta)
        .foregroundStyle(theme.palette.secondaryInk)
    }
}
