import Foundation
import SwiftUI
import Testing

@testable import SheerUI

struct DataDisplayTests {
    private func chartScale(
        values: [[Double]], mode: SampleChart.Mode, ceiling: Double?, minimumPeak: Double, references: [ChartReference] = []
    ) -> SampleChartScale {
        let series = (0..<(values.first?.count ?? 0)).map { index in
            ChartSeries(
                name: "Series", slot: index, points: values.enumerated().map { (Date(timeIntervalSinceReferenceDate: Double($0.offset)), $0.element[index]) })
        }
        return SampleChartData(series: series, mode: mode, ceiling: ceiling, minimumPeak: minimumPeak, references: references).scale
    }

    @Test func stackedScaleUsesTheLargestColumnSum() {
        let scale = chartScale(values: [[8, 2], [3, 9]], mode: .stacked, ceiling: nil, minimumPeak: 1)
        #expect(scale.domain == 0...12)
    }

    @Test(arguments: [SampleChart.Mode.line, .step])
    func unstackedScaleUsesTheHighestIndividualSample(mode: SampleChart.Mode) {
        let scale = chartScale(values: [[8, 2], [3, 9]], mode: mode, ceiling: nil, minimumPeak: 1)
        #expect(scale.domain == 0...9)
    }

    @Test func quietChartUsesTheMinimumPeak() {
        let scale = chartScale(values: [[2, 3]], mode: .stacked, ceiling: nil, minimumPeak: 20)
        #expect(scale.domain == 0...20)
    }

    @Test func fixedCeilingKeepsTheNaturalScale() {
        let scale = chartScale(values: [[20], [150]], mode: .stacked, ceiling: 100, minimumPeak: 200)
        #expect(scale.domain == 0...100)
    }

    @Test func emptyAndZeroChartsKeepANonzeroScale() {
        #expect(chartScale(values: [], mode: .stacked, ceiling: nil, minimumPeak: 0).domain == 0...1)
        #expect(chartScale(values: [[0, 0]], mode: .mirrored, ceiling: nil, minimumPeak: 10).domain == -5...5)
    }

    @Test func mirroredSidesUseTheirOwnPeaksOnACommonScale() {
        let scale = chartScale(values: [[80, 5, 5], [20, 10, 10]], mode: .mirrored, ceiling: nil, minimumPeak: 1)
        #expect(scale.domain == -20...80)
    }

    @Test func scaleStaysFiniteWhenColumnSumsOverflow() {
        let huge = Double.greatestFiniteMagnitude
        let stacked = chartScale(values: [[huge, huge]], mode: .stacked, ceiling: nil, minimumPeak: 1)
        #expect(stacked.domain.upperBound.isFinite)
        let mirrored = chartScale(values: [[huge, huge, huge]], mode: .mirrored, ceiling: nil, minimumPeak: 1)
        #expect(mirrored.domain.lowerBound.isFinite && mirrored.domain.upperBound.isFinite)
    }

    @Test func mirroredFloorPreservesThePeakRatio() {
        let scale = chartScale(values: [[30, 10]], mode: .mirrored, ceiling: nil, minimumPeak: 100)
        #expect(scale.domain == -25...75)
    }

    @Test func mirroredChartWithOneQuietSideKeepsTheOtherSideVisible() {
        #expect(chartScale(values: [[0, 20]], mode: .mirrored, ceiling: nil, minimumPeak: 1).domain == -20...0)
        #expect(chartScale(values: [[20, 0]], mode: .mirrored, ceiling: nil, minimumPeak: 1).domain == 0...20)
    }

    @Test func mirroredStackScaleUsesTheLargerSideAtAnyMoment() {
        let mode = SampleChart.Mode.mirroredStacked(below: [1, 3])
        let values: [[Double]] = [[3, 20, 2, 10], [9, 1, 8, 4]]
        #expect(chartScale(values: values, mode: mode, ceiling: nil, minimumPeak: 1).domain == -30...30)
        #expect(chartScale(values: values, mode: mode, ceiling: nil, minimumPeak: 40).domain == -40...40)
        #expect(chartScale(values: values, mode: mode, ceiling: 15, minimumPeak: 40).domain == -15...15)
        let references = [ChartReference(value: -50, name: "Target")]
        #expect(chartScale(values: values, mode: mode, ceiling: nil, minimumPeak: 1, references: references).domain == -50...50)
        #expect(chartScale(values: [], mode: mode, ceiling: nil, minimumPeak: 0).domain == -1...1)
    }

    @Test func mirroredStackAxisLabelsUseMagnitudesAndPreservePlainZero() {
        for mode: SampleChart.Mode in [.mirroredStacked(below: [0]), .mirrored] {
            let chart = SampleChartData(series: [], mode: mode, ceiling: nil, minimumPeak: 1) { "\(Int($0)) units" }
            let negative = mode == .mirrored ? "-12 units" : "12 units"
            #expect([-12, -0.0, 12].map(chart.axisLabel) == [negative, "0", "12 units"])
        }
    }

    @Test func chartAlignsDatesAndBuildsExplicitStacks() throws {
        let first = Date(timeIntervalSinceReferenceDate: 10)
        let last = first.addingTimeInterval(1)
        let series = [
            ChartSeries(name: Text(verbatim: "A"), slot: 0, points: [(last, 4), (first, 3), (first, 2)]),
            ChartSeries(name: Text(verbatim: "B"), slot: 1, points: [(first, 7)])
        ]
        let data = SampleChartData(series: series, mode: .stacked, ceiling: nil, minimumPeak: 1)
        #expect(data.columns.map(\.date) == [first, last])
        #expect(data.columns.map(\.samples) == [[5, 7], [4, nil]])
        #expect(data.scale.domain == 0...12)
        let stacked = try #require(data.segments.first { $0.series == 1 }?.points.first)
        #expect(stacked.start == 5)
        #expect(stacked.end == 12)
        #expect(data.nearest(to: last.addingTimeInterval(-0.2))?.date == last)
    }

    @Test(arguments: [1.0, 86_400.0]) func chartSpacingWorksForSecondsAndDays(interval: Double) {
        let first = Date(timeIntervalSinceReferenceDate: 0)
        let last = first.addingTimeInterval(interval)
        let series = [ChartSeries(name: Text(verbatim: "A"), slot: 0, points: [(first, 10), (last, 20)])]
        let data = SampleChartData(series: series, mode: .stacked, ceiling: nil, minimumPeak: 1)
        #expect(data.domain == first...last)
        #expect(data.segments.first?.points.map(\.date) == [first, last])
    }

    @Test func chartSpanEndsAtTheNewestSample() {
        let newest = Date(timeIntervalSinceReferenceDate: 120)
        let series = [
            ChartSeries(name: Text(verbatim: "A"), slot: 0, points: [(newest, 20), (newest.addingTimeInterval(-1), 10)]),
            ChartSeries(name: Text(verbatim: "B"), slot: 1, points: [(newest.addingTimeInterval(-100), 5)])
        ]
        let data = SampleChartData(series: series, mode: .stacked, ceiling: nil, minimumPeak: 1, span: 60)
        #expect(data.domain == newest.addingTimeInterval(-60)...newest)
        #expect(data.columns.map(\.date) == [newest.addingTimeInterval(-1), newest])
        #expect(data.scale.domain == 0...20)
    }

    @Test(arguments: [0, 1]) func chartSpanWorksWithEmptyAndSingleSampleData(count: Int) {
        let series = [
            ChartSeries(name: Text(verbatim: "A"), slot: 0, points: Array([(Date(timeIntervalSinceReferenceDate: 0), 10.0)].prefix(count)))
        ]
        let data = SampleChartData(series: series, mode: .stacked, ceiling: nil, minimumPeak: 1, span: 60)
        #expect(data.domain == Date(timeIntervalSinceReferenceDate: -60)...Date(timeIntervalSinceReferenceDate: 0))
    }

    @Test(arguments: [0.0, -1, .nan, .infinity]) func invalidChartSpansKeepTheAutomaticDomain(span: TimeInterval) {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let series = [ChartSeries(name: Text(verbatim: "A"), slot: 0, points: [(date, 10)])]
        let data = SampleChartData(series: series, mode: .stacked, ceiling: nil, minimumPeak: 1, span: span)
        #expect(data.domain == date.addingTimeInterval(-0.5)...date.addingTimeInterval(0.5))
    }

    @Test func asynchronousSamplesFollowTheLayerBeneathThem() throws {
        let dates = [0, 1, 2].map { Date(timeIntervalSinceReferenceDate: Double($0)) }
        let series = [
            ChartSeries(name: "Base", slot: 0, points: Array(zip(dates, [1, 9, 3]))),
            ChartSeries(name: "Top", slot: 1, points: [(dates[0], 1), (dates[2], 3)])
        ]
        let data = SampleChartData(series: series, mode: .stacked, ceiling: nil, minimumPeak: 1)
        let layer = try #require(data.segments.last)
        #expect(layer.points.map(\.start) == [1, 9, 3])
        #expect(layer.points.map(\.end) == [2, 11, 6])
        #expect(data.scale.domain == 0...11)
        #expect(data.columns[1].samples[1] == nil)
    }

    @Test func mirroredMarksStackDownward() throws {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let series = [10.0, 4, 2].enumerated().map {
            ChartSeries(name: Text(verbatim: String($0.offset)), slot: $0.offset, points: [(date, $0.element)])
        }
        let data = SampleChartData(series: series, mode: .mirrored, ceiling: nil, minimumPeak: 1)
        let last = try #require(data.segments.last?.points.last)
        #expect(last.end == -6)
        #expect(last.start == -4)
    }

    @Test(arguments: [SampleChart.Mode.line, .step, .stacked, .mirrored])
    func explicitGapsSplitOnlyTheirOwnSeries(mode: SampleChart.Mode) {
        let times = [0, 1, 2, 3, 4, 5, 10].map { Date(timeIntervalSinceReferenceDate: Double($0)) }
        let first = ChartSeries(name: "A", slot: 0, points: [(times[6], 5), (times[2], nil), (times[3], nil), (times[0], 0), (times[4], 3), (times[1], 1)])
        let second = ChartSeries(name: Text(verbatim: "B"), slot: 0, points: [(times[1], 8), (times[5], 9)])
        let data = SampleChartData(series: [first, second], mode: mode, ceiling: nil, minimumPeak: 1)
        #expect(data.segments.map(\.series) == [0, 0, 1])
        #expect(
            data.segments.map { $0.points.map(\.date) } == [
                [times[0], times[1]], mode == .stacked || mode == .mirrored ? Array(times[4...6]) : [times[4], times[6]],
                mode == .stacked || mode == .mirrored ? Array(times[1...5]) : [times[1], times[5]]
            ])
        #expect(data.segments.map { $0.points.first?.value } == [0, 3, 8])
        #expect(data.segments.map { $0.points.last?.value } == [1, 5, 9])
    }

    @Test func implicitGapsUseTheCadenceOfEachSeries() {
        let times = [0, 1, 2, 8, 9].map { Date(timeIntervalSinceReferenceDate: Double($0)) }
        let first = ChartSeries(name: "A", slot: 0, points: times.map { ($0, 1.0) })
        let second = ChartSeries(name: "B", slot: 1, points: [(times[0], 2), (times[3], 1)])
        let data = SampleChartData(series: [first, second], mode: .line, ceiling: nil, minimumPeak: 1)
        #expect(data.segments.map { $0.points.map(\.date) } == [Array(times.prefix(3)), Array(times.suffix(2)), [times[0], times[3]]])
    }

    @Test(arguments: [SampleChart.Mode.stacked, .mirrored, .line, .step])
    func fixedDomainKeepsOnlyVisibleSamplesAndMarkers(mode: SampleChart.Mode) {
        let times = (0..<4).map { Date(timeIntervalSinceReferenceDate: Double($0)) }
        let domain = times[1]...times[2]
        let series = ChartSeries(name: "A", slot: 0, points: Array(zip(times, [98, 5, 7, 99])))
        let markers = times.map { ChartMarker(date: $0, name: "Event") }
        let data = SampleChartData(series: [series], mode: mode, ceiling: nil, minimumPeak: 1, span: 1, domain: domain, markers: markers)
        #expect(data.domain == domain)
        #expect(data.columns.map(\.date) == [times[1], times[2]])
        #expect(data.markers.map(\.date) == [times[1], times[2]])
        #expect(data.scale.domain == 0...7)
        #expect(data.showsTimeAxis)
        #expect(data.recordingStart == nil)
    }

    @Test func emptyDomainStillShowsItsAxisAndReferences() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let domain = start...start.addingTimeInterval(2 * 86_400)
        let references = [ChartReference(value: 40, name: "Goal"), ChartReference(value: .nan, name: "Invalid")]
        let data = SampleChartData(series: [], mode: .line, ceiling: 10, minimumPeak: 1, domain: domain, references: references)
        #expect(data.domain == domain)
        #expect(data.columns.isEmpty)
        #expect(data.references.map(\.value) == [40])
        #expect(data.scale.domain == 0...40)
        #expect(data.showsTimeAxis)
        #expect(!SampleChartData(series: [], mode: .stacked, ceiling: nil, minimumPeak: 1).showsTimeAxis)
    }

    @Test func recordingStartIsTheFirstActualSampleInHistory() {
        let dates = [0, 1, 2, 3].map { Date(timeIntervalSinceReferenceDate: Double($0)) }
        let series = ChartSeries(name: "Series", slot: 0, points: [(dates[1], nil), (dates[2], 1)])
        func start(_ domain: ClosedRange<Date>?) -> Date? {
            SampleChartData(series: [series], mode: .stacked, ceiling: nil, minimumPeak: 1, domain: domain).recordingStart
        }
        #expect(start(dates[0]...dates[3]) == dates[2])
        #expect(start(dates[2]...dates[3]) == nil)
        #expect(start(dates[0]...dates[1]) == nil)
        #expect(start(nil) == nil)
    }

    @Test func referencesExtendTheMirroredScaleAtEitherEnd() {
        let references = [ChartReference(value: -30, name: Text(verbatim: "Low")), ChartReference(value: 90, name: "High")]
        let scale = chartScale(values: [[80, 20]], mode: .mirrored, ceiling: nil, minimumPeak: 1, references: references)
        #expect(scale.domain == -30...90)
    }

    @Test func capacityFoldsOnlyPartsBeyondEight() throws {
        let parts = (1...11).map { CapacityPart(name: Text(verbatim: String($0)), slot: $0 - 1, value: Double($0)) }
        let segments = CapacitySegment.folded(parts, total: 0)
        #expect(segments.count == 9)
        #expect(segments.prefix(8).map(\.slot) == Array(0..<8).map(Optional.some))
        let overflow = try #require(segments.last)
        #expect(overflow.slot == nil)
        #expect(overflow.value == 30)
        #expect(segments.reduce(0) { $0 + $1.value } == 66)
        #expect(CapacitySegment.folded(Array(parts.prefix(8)), total: 0).count == 8)
    }

    @MainActor @Test func capacityDrawsOneNeutralSegmentAfterEightSlots() throws {
        let parts = (0..<10).map { CapacityPart(name: Text(verbatim: "\($0)"), slot: $0, value: 1) }
        let bar = CapacityBar(parts: parts, total: 10).frame(width: 108)
        let image = try #require(ImageRenderer(content: bar).cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        #expect(image.height == 12)
        let track = try #require(bitmap.colorAt(x: 10, y: 3))
        for index in 0..<8 {
            #expect(bitmap.colorAt(x: index * 11 + 5, y: 3) != track)
            #expect(bitmap.colorAt(x: index * 11 + 10, y: 3) == track)
        }
        let neutral = Rectangle().fill(ChartPalette.other).background(Theme.standard.palette.ink.opacity(0.045)).frame(width: 1, height: 1)
        let swatch = try #require(ImageRenderer(content: neutral).cgImage)
        let color = try #require(NSBitmapImageRep(cgImage: swatch).colorAt(x: 0, y: 0))
        #expect(bitmap.colorAt(x: 89, y: 3) == color)
        #expect(bitmap.colorAt(x: 104, y: 3) == color)
    }

    @Test func capacityIgnoresEmptyAndInvalidParts() {
        let parts = [0.0, -1, .nan, .infinity, 5].enumerated().map {
            CapacityPart(name: Text(verbatim: String($0.offset)), slot: $0.offset, value: $0.element)
        }
        #expect(CapacitySegment.folded(parts, total: 0).map(\.value) == [5])
        #expect(CapacitySegment.folded([], total: 0).isEmpty)
    }

    @Test func capacityPreservesFreeSpaceAndFitsOverCapacityValues() {
        let parts = [CapacityPart(name: "A", slot: 0, value: 30), CapacityPart(name: "B", slot: 1, value: 20)]
        #expect(CapacitySegment.folded(parts, total: 100).map(\.fraction) == [0.3, 0.2])
        #expect(CapacitySegment.folded(parts, total: 40).map(\.fraction) == [0.6, 0.4])
        #expect(CapacitySegment.folded(parts, total: 0).map(\.fraction) == [0.6, 0.4])
        #expect(CapacitySegment.folded([], total: 0).isEmpty)
    }

    @Test(arguments: zip([-2.0, 0, 0.25, 1, 4, .nan, .infinity, -.infinity], [0.0, 0, 0.25, 1, 1, 0, 1, 0]))
    func fractionsStayWithinTheTrack(value: Double, expected: Double) {
        #expect(clampedFraction(value) == expected)
    }
}
