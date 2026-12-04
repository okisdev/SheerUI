import Charts
import SwiftUI
import Testing

@testable import SheerUI

@MainActor
struct ChartSeriesPathTests {
    private func date(_ value: Int) -> Date { Date(timeIntervalSinceReferenceDate: Double(value)) }

    @Test(arguments: [SampleChart.Mode.line, .area, .stacked, .step, .mirrored, .mirroredStacked(below: [0])], [false, true])
    func verticesMatchChartMarkPositions(mode: SampleChart.Mode, forecast: Bool) throws {
        let dates = [0, 2, 3, 6].map(date)
        let series = [[1.0, 3, 3.5, 6], [2, 1, 3, 4]].map { ChartSeries(name: "Series", slot: 1, points: Array(zip(dates, $0))) }
        var chart = SampleChart(series: series, mode: mode, ceiling: 7, height: 160) { String($0) }
        if forecast { chart = chart.forecast(to: 8, name: "Forecast") }
        _ = try #require(ImageRenderer(content: chart.frame(width: 320)).cgImage)
        let readings = chart.presentation.readings(hidden: [])
        let drawing = try #require(readings.drawing)
        let data = readings.data
        let size = drawing.scale.size
        var comparisons = 0
        let reference = Chart {
            ForEach(data.segments) { segment in
                ForEach(segment.points, id: \.date) { point in
                    LineMark(x: .value("Time", point.date), y: .value("Value", point.end), series: .value("Series", segment.id))
                }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: data.domain)
        .chartYScale(domain: data.scale.domain, range: .plotDimension(startPadding: 3, endPadding: 3))
        .chartOverlay { proxy in
            let _ = {
                comparisons += 1
                checkVertices(drawing, data: data, proxy: proxy)
            }()
            Color.clear
        }
        .frame(width: size.width, height: size.height)
        _ = try #require(ImageRenderer(content: reference).cgImage)
        #expect(comparisons > 0)
    }

    private func checkVertices(_ drawing: SampleChartDrawing, data: SampleChartData, proxy: ChartProxy) {
        func position(_ date: Date, _ value: Double) -> CGPoint? {
            proxy.position(for: (x: date, y: min(max(value, data.scale.domain.lowerBound), data.scale.domain.upperBound)))
        }
        for segment in data.segments {
            let path = drawing.paths[segment.series]
            let top = segment.points.compactMap { position($0.date, $0.end) }
            var line: [CGPoint] = []
            for point in top {
                if data.mode == .step, let previous = line.last { line.append(CGPoint(x: point.x, y: previous.y)) }
                line.append(point)
            }
            expectVertices(path.line, line)
            if data.mode == .line || data.mode == .step {
                #expect(path.area.isEmpty)
            } else {
                expectVertices(path.area, top + segment.points.reversed().compactMap { position($0.date, $0.start) })
            }
        }
        if let projection = data.projection {
            expectVertices(
                drawing.forecast, [position(projection.start, projection.startValue), position(projection.crossing, projection.endValue)].compactMap { $0 })
        } else {
            #expect(drawing.forecast.isEmpty)
        }
    }

    private func expectVertices(_ path: Path, _ expected: [CGPoint]) {
        let actual = vertices(path)
        #expect(actual.count == expected.count)
        for (a, b) in zip(actual, expected) {
            #expect(hypot(a.x - b.x, a.y - b.y) <= 0.5)
        }
    }

    private func vertices(_ path: Path) -> [CGPoint] {
        var points: [CGPoint] = []
        path.forEach { element in
            switch element {
            case .move(let p), .line(let p), .curve(let p, _, _), .quadCurve(let p, _): points.append(p)
            case .closeSubpath: break
            }
        }
        return points
    }

    @Test func monotoneControlPointsMatchTheChartOnUnevenIntervals() {
        let samples = zip([0.0, 100, 150, 250, 300], [150.0, 110, 100, 50, 30]).map {
            ChartPathSample(x: $0, start: 0, end: $1, value: $1, run: 0)
        }
        let path = ChartSeriesPath(samples: samples, width: 300, filled: false, radius: 1, y: { CGFloat($0) })
        var controls: [Double] = []
        path.line.forEach {
            if case .curve(_, let first, let second) = $0 { controls += [first.y, second.y] }
        }
        let expected = [134.445, 118.891, 105.555, 105.0, 90.0, 64.445, 42.777, 36.391]
        #expect(controls.count == expected.count)
        for (actual, expected) in zip(controls, expected) { #expect(abs(actual - expected) <= 0.5) }
    }

    @Test func bucketsKeepMeansForDrawingAndPeaksForReadings() throws {
        let values = [1.0, 9, 2, 4, 8, 2, 3, 7]
        let series = ChartSeries(name: "Values", slot: 0, points: Array(zip(values.indices.map(date), values)))
        let data = SampleChartData(series: [series], mode: .line, ceiling: 10, minimumPeak: 1)
        let presentation = SampleChartPresentation(data: data)
        let readings = presentation.readings(hidden: [])
        let scale = SamplePlotScale(time: data.domain, values: data.scale.domain, size: CGSize(width: 4, height: 10), lower: .zero, upper: CGPoint(x: 4, y: 10))
        let drawing = readings.drawing(in: scale)
        let points = vertices(drawing.paths[0].line)
        #expect(points.count == 2)
        #expect(points == [CGPoint(x: 0, y: 4), CGPoint(x: 4, y: 5)])
        #expect(drawing.paths[0].sampledY(at: 2, run: 0) == 4.5)
        for (i, peak) in [9.0, 9, 9, 9, 8, 8, 8, 8].enumerated() {
            #expect(readings.reading(at: date(i), drawing: drawing)?.rows.first?.point.value == peak)
            #expect(presentation.peak(series: 0, at: date(i)) == peak)
        }
        #expect(drawing === readings.drawing(in: scale))
    }

    @Test func peakDotsUseEachVisibleSeriesMaximumAcrossRunsInTheDomain() throws {
        let dates = (0...7).map(date)
        let samples: [[Double?]] = [[100, 1, nil, 9, 9, 2, 1, 100], [0, 0, 3, 2, 1, nil, 0, 0], Array(repeating: nil, count: 8)]
        let series = samples.map { ChartSeries(name: "Series", slot: 0, points: Array(zip(dates, $0))) }
        let domain = date(1)...date(6)
        func drawing(_ chart: SampleChart, hidden: Set<Int> = []) -> SampleChartDrawing {
            let readings = chart.presentation.readings(hidden: hidden)
            return readings.drawing(
                in: SamplePlotScale(
                    time: domain, values: readings.data.scale.domain, size: CGSize(width: 4, height: 120),
                    lower: CGPoint(x: 0, y: 117), upper: CGPoint(x: 4, y: 3)))
        }
        let chart = SampleChart(series: series, mode: .mirroredStacked(below: [1]), domain: domain, peak: true) { String($0) }
        let all = drawing(chart)
        #expect(all.peaks.map(\.row.point.date) == [date(3), date(2)])
        #expect(all.peaks.map(\.row.point.value) == [9, 3])
        for peak in all.peaks {
            let point = peak.row.point
            #expect(peak.bounds.size == CGSize(width: 5, height: 5))
            #expect(peak.center == CGPoint(x: all.scale.x(point.date), y: all.scale.y(point.end)))
            #expect(all.peak(at: peak.center)?.row.point.date == point.date)
            #expect(all.paths[peak.row.id].sampledY(at: peak.center.x, run: peak.row.run) == peak.center.y)
        }
        #expect(drawing(chart, hidden: [0]).peaks.map(\.row.id) == [1])
        #expect(drawing(SampleChart(series: series, domain: domain) { String($0) }).peaks.isEmpty)
    }

    @Test func gapsInsideOneBucketCannotJoinTwoRuns() {
        let samples = (0..<16).map { i in ChartPathSample(x: Double(i) / 4, start: 0, end: Double(i), value: Double(i), run: i / 4) }
        let path = ChartSeriesPath(samples: samples, width: 4, filled: true, radius: 1, y: { CGFloat($0) })
        #expect(path.line.isEmpty && path.area.isEmpty)
        #expect(!path.dots.isEmpty)
        for i in 0..<4 { #expect(path.peak(at: Double(i), run: i) == Double(i * 4 + 3)) }
    }
}
