import SwiftUI
import Testing

@testable import SheerUI

struct HistoryTests {
    @Test func missingSamplesLeaveNoTrend() {
        #expect(normalizedTrend([]).isEmpty)
        #expect(normalizedTrend([.nan, .infinity, -.infinity]).isEmpty)
    }

    @Test(arguments: [[5.0], [-3, -3, -3]])
    func constantTrendsAreCentered(samples: [Double]) {
        #expect(normalizedTrend(samples).map(\.value) == Array(repeating: 0.5, count: samples.count))
    }

    @Test func averageGuideUsesOnlyFiniteSamplesOnTheNormalizedScale() {
        #expect(normalizedTrend([.nan]).average == nil)
        #expect(normalizedTrend([-5, -5]).average == 0.5)
        #expect(normalizedTrend([.infinity, -4, .nan, -4, -2, 0]).average == 0.375)
        let large = Double.greatestFiniteMagnitude
        #expect(normalizedTrend([-large, large, large]).average == 2.0 / 3)
    }

    @Test func normalizationPreservesSamplePositionsAndDirection() {
        let points = normalizedTrend([.infinity, 4, .nan, -8, -2, -.infinity])
        #expect(points.map(\.id) == [1, 3, 4])
        #expect(points.map(\.value) == [1, 0, 0.5])
        #expect(points.map(\.run) == [1, 3, 3])
        #expect(points.filter(\.showsDot).map(\.id) == [1, 4])
    }

    @Test func extremeFiniteSamplesPreserveTheirRange() {
        let large = Double.greatestFiniteMagnitude
        let small = Double.leastNonzeroMagnitude
        #expect(normalizedTrend([-large, 0, large]).map(\.value) == [0, 0.5, 1])
        #expect(normalizedTrend([small, 0, 2 * small]).map(\.value) == [0.5, 0, 1])
    }

    @Test func spansClipAndDrawInStartOrderIncludingOverlapsAtTheLeadingEdge() {
        let row = StateStrip.Row(
            name: "History",
            spans: [
                span(5, 30, .running), span(-2, 4, .starting), span(-10, 20, .stopped), span(5, 8, .failed)
            ])
        let visible = row.visibleSpans(in: date(0)...date(10))
        #expect(visible.map(\.interval) == [date(0)..<date(10), date(0)..<date(4), date(5)..<date(10), date(5)..<date(8)])
        #expect(visible.map(\.span) == [span(-10, 20, .stopped), span(-2, 4, .starting), span(5, 30, .running), span(5, 8, .failed)])
    }

    @Test func spansRequirePositiveDurationInsideTheDomain() {
        let row = StateStrip.Row(
            name: Text(verbatim: "History"),
            spans: [
                span(-10, 0, .stopped), span(10, 20, .running), span(4, 4, .failed), span(9, 2, .starting), span(1, 5, .running)
            ])
        #expect(row.visibleSpans(in: date(0)...date(10)).map(\.span) == [span(1, 5, .running)])
        #expect(row.visibleSpans(in: date(3)...date(3)).isEmpty)
    }

    @Test func stripTotalsCountOnlyTheVisibleStateAndEveryUnrecordedStretch() {
        let domain = date(0)...date(100)
        let row = StateStrip.Row(
            name: "History",
            spans: [
                span(40, 50, .failed), span(10, 60, .running), span(10, 20, .starting),
                span(70, 80, .running), span(110, 120, .stopped)
            ])
        let band = StateStrip.Band(row, in: domain)
        #expect(
            band.runs.map(\.interval) == [
                date(0)..<date(10), date(10)..<date(20), date(20)..<date(40), date(40)..<date(50),
                date(50)..<date(60), date(60)..<date(70), date(70)..<date(80), date(80)..<date(100)
            ])
        #expect(band.totals == [.running: 40, .starting: 10, .failed: 10, nil: 40])
        let clipped = StateStrip.Band(row, in: date(15)...date(75))
        #expect(clipped.totals == [.starting: 5, .running: 35, .failed: 10, nil: 10])
        #expect(StateStrip.Band(row, in: date(200)...date(250)).totals == [nil: 50])
        #expect(StateStrip.Band(row, in: date(10)...date(10)).totals.isEmpty)
    }

    @MainActor @Test(arguments: [false, true])
    func figureReservesTrendSpaceOnlyForFiniteSamples(interactive: Bool) throws {
        let action: (() -> Void)? = interactive ? {} : nil
        let value = Text(verbatim: "42")
        let original = Figure(label: "Value", value: value, action: action)
        let originalSize = try #require(ImageRenderer(content: original).nsImage).size
        func size(_ trend: [Double]?) throws -> CGSize {
            let figure = Figure(label: "Value", value: value, trend: trend, action: action)
            return try #require(ImageRenderer(content: figure).nsImage).size
        }
        #expect(try size(nil) == originalSize)
        #expect(try size([.nan]) == originalSize)
        #expect(try size([42]).height > originalSize.height)
        #expect(try size([1, 2, 3]) == size([42]))
    }

    private func date(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    private func span(_ start: Double, _ end: Double, _ state: StateStrip.State) -> StateStrip.Span {
        StateStrip.Span(start: date(start), end: date(end), state: state)
    }
}
