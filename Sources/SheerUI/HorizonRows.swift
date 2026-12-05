import SwiftUI

public struct HorizonRows: View {
    public struct Row {
        public var name: Text
        public var slot: Int
        public var points: [(date: Date, value: Double?)]
        public var value: Text?

        public init(name: Text, slot: Int, points: [(date: Date, value: Double?)], value: Text? = nil) {
            self.name = name
            self.slot = slot
            self.points = points
            self.value = value
        }

        public init(name: LocalizedStringKey, slot: Int, points: [(date: Date, value: Double?)], value: Text? = nil) {
            self.init(name: Text(name), slot: slot, points: points, value: value)
        }
    }

    private struct PreparedRow {
        let row: Row
        let runs: [ArraySlice<HorizonSamples.Point>]
        let magnitude: Double
        let summary: Text

        init(_ input: Row, domain: ClosedRange<Date>, format: (Double) -> Text) {
            var row = input
            row.points = HorizonSamples.clipped(row.points, to: domain)
            self.row = row
            runs = row.points.split { $0.value == nil }
            let values = row.points.compactMap(\.value)
            magnitude = values.lazy.map(abs).max() ?? 0
            if let latest = values.last, let peak = values.max() {
                summary = Text("Latest \(format(latest)), peak \(format(peak))", bundle: .module)
            } else {
                summary = Text("No data", bundle: .module)
            }
        }
    }

    @Environment(\.chartHiddenSeries) private var hidden
    private let domain: ClosedRange<Date>
    private let rows: [PreparedRow]
    private let bands: Int
    private let format: (Double) -> Text
    private let valueDescription: ((Double) -> String)?
    private let formatScale: (Double) -> Text

    public init(rows: [Row], domain: ClosedRange<Date>, bands: Int = 3) {
        self.init(rows: rows, domain: domain, bands: bands, valueDescription: nil)
    }

    public init(rows: [Row], domain: ClosedRange<Date>, bands: Int = 3, format: @escaping (Double) -> String) {
        self.init(rows: rows, domain: domain, bands: bands, valueDescription: format)
    }

    private init(rows: [Row], domain: ClosedRange<Date>, bands: Int, valueDescription: ((Double) -> String)?) {
        self.valueDescription = valueDescription
        let formattedText: ((Double) -> Text)? = valueDescription.map { describe in { Text(verbatim: describe($0)) } }
        let format = formattedText ?? { Text($0, format: .number) }
        self.domain = domain
        self.rows = rows.map { PreparedRow($0, domain: domain, format: format) }
        self.bands = bands
        self.format = format
        formatScale = formattedText ?? { Text($0, format: .number.precision(.significantDigits(1...3))) }
    }

    public var body: some View {
        let visible = rows.visibleChartSeries(hiding: hidden)
        let scale = HorizonScale(peak: visible.lazy.map(\.magnitude).max() ?? 0, bands: bands)
        let caption = Text("Each band is 1/\(scale.bands) of \(formatScale(scale.peak))", bundle: .module)
        TimeChartRows(rows: visible, name: \.row.name, value: \.row.value, domain: domain, height: 24, scaleCaption: caption) { prepared, time, point in
            HorizonSamples.value(at: time.date(at: point.x), in: prepared.row.points).map(format)
        } marks: { prepared, time, _ in
            let row = prepared.row
            HorizonBand(slot: row.slot, runs: prepared.runs, time: time, scale: scale)
                .transaction { $0.animation = nil }
        }
        .chartAccessibility(summary: chartSummary(visible.map { Text("\($0.row.name)\n\($0.summary)", bundle: .module) } + (visible.isEmpty ? [] : [caption])))
        { strings in
            ChartAccessibilityData(
                xAxis: .date, yFormat: valueDescription,
                series: visible.map { prepared in
                    .init(
                        name: strings.resolve(prepared.row.name), continuous: prepared.runs.count == 1,
                        points: prepared.row.points.map { .init(x: $0.date.timeIntervalSinceReferenceDate, y: $0.value) })
                })
        }
    }
}

private struct HorizonScale {
    let peak: Double
    let bands: Int

    init(peak: Double, bands: Int) {
        self.peak = peak
        self.bands = max(1, bands)
    }

    func levels(_ value: Double) -> Double {
        peak > 0 ? value / peak * Double(bands) : 0
    }

    func opacity(_ band: Int) -> Double {
        let position = Double(band) / Double(max(1, bands - 1))
        return position <= 0.5 ? 0.25 + 0.5 * position : 0.5 + 0.6 * (position - 0.5)
    }
}

enum HorizonSamples {
    typealias Point = (date: Date, value: Double?)

    static func clipped(_ points: [Point], to domain: ClosedRange<Date>) -> [Point] {
        var samples: [Point] = []
        for point in points.filter({ $0.date.timeIntervalSinceReferenceDate.isFinite }).sorted(by: { $0.date < $1.date }) {
            if samples.last?.date == point.date { samples.removeLast() }
            samples.append((point.date, point.value.flatMap { $0.isFinite ? $0 : nil }))
        }
        var visible = samples.filter { domain.contains($0.date) }
        if visible.first?.date != domain.lowerBound, let value = value(at: domain.lowerBound, in: samples) {
            visible.insert((domain.lowerBound, value), at: 0)
        }
        if visible.last?.date != domain.upperBound, let value = value(at: domain.upperBound, in: samples) {
            visible.append((domain.upperBound, value))
        }
        return visible
    }

    static func value(at date: Date, in samples: [Point]) -> Double? {
        var low = 0
        var high = samples.count
        while low < high {
            let middle = low + (high - low) / 2
            if samples[middle].date < date { low = middle + 1 } else { high = middle }
        }
        guard low < samples.count else { return nil }
        let right = samples[low]
        if right.date == date { return right.value }
        guard low > 0, let end = right.value, let start = samples[low - 1].value else { return nil }
        let left = samples[low - 1].date
        let fraction = date.timeIntervalSince(left) / right.date.timeIntervalSince(left)
        return start * (1 - fraction) + end * fraction
    }
}

private struct HorizonBand: View {
    let slot: Int
    let runs: [ArraySlice<HorizonSamples.Point>]
    let time: RowTimeScale
    let scale: HorizonScale
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Canvas { context, size in
            let hue = ChartPalette.color(slot)
            let height = size.height
            var area = Path()
            var negative = false
            for run in runs {
                guard let first = run.first, let last = run.last else { continue }
                let x = time.x(first.date)
                if run.count == 1, let value = first.value {
                    let level = scale.levels(value) * height
                    area.addRect(CGRect(x: x - 0.5 / displayScale, y: min(0, -level), width: 1 / displayScale, height: abs(level)))
                    negative = negative || value < 0
                } else {
                    area.move(to: CGPoint(x: x, y: 0))
                    for point in run {
                        let level = scale.levels(point.value ?? 0)
                        negative = negative || level < 0
                        area.addLine(to: CGPoint(x: time.x(point.date), y: -height * level))
                    }
                    area.addLine(to: CGPoint(x: time.x(last.date), y: 0))
                    area.closeSubpath()
                }
            }
            context.clip(to: Path(CGRect(origin: .zero, size: size)))
            context.blendMode = .copy
            for band in 0..<scale.bands {
                var positiveLayer = context
                positiveLayer.translateBy(x: 0, y: height * CGFloat(band + 1))
                let fill = GraphicsContext.Shading.style(hue.opacity(scale.opacity(band)))
                positiveLayer.fill(area, with: fill)
                if negative {
                    var negativeLayer = context
                    negativeLayer.translateBy(x: 0, y: -height * CGFloat(band))
                    negativeLayer.fill(area, with: fill)
                }
            }
        }
        .layoutDirectionBehavior(.mirrors)
    }
}
