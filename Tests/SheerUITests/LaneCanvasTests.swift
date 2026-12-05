import Accessibility
import SwiftUI
import Synchronization
import Testing

@testable import SheerUI

@MainActor
struct LaneCanvasTests {
    private func date(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    @Test func denseRowsFormatIntervalsOnlyWhenTheirDescriptorIsRead() throws {
        let count = 10_000
        let domain = date(0)...date(Double(count))
        let spans = (0..<count).map { (start: date(Double($0)), end: date(Double($0 + 1))) }
        var strip = StateStrip(
            rows: [.init(name: "States", spans: spans.map { .init(start: $0.start, end: $0.end, state: .running) })], domain: domain)
        var timeline = SwimlaneTimeline(lanes: [.init(name: "Intervals", slot: 0, spans: spans)], domain: domain)
        let calls = Mutex(0)
        strip.formatSpan = { range, _, _, _ in
            calls.withLock { $0 += 1 }
            return ("Interval \(Int(range.lowerBound.timeIntervalSinceReferenceDate))", "1s")
        }
        timeline.formatSpan = strip.formatSpan

        for chart in [AnyView(strip), AnyView(timeline)] {
            calls.withLock { $0 = 0 }
            let view = chart.frame(width: 400).environment(\.accessibilityEnabled, true)
            _ = try #require(ImageRenderer(content: view).cgImage)
            #expect(calls.withLock { $0 } == 0)

            let host = NSHostingView(rootView: view)
            host.frame.size = host.fittingSize
            host.layoutSubtreeIfNeeded()
            #expect(calls.withLock { $0 } == 0)
            let element = try #require(host.accessibilityChildren()?.first as? any AXChart)
            let points = try #require(element.accessibilityChartDescriptor?.series.first?.dataPoints)
            #expect(points.count == count)
            #expect(points.last?.label?.contains("Interval 9999") == true)
            #expect(calls.withLock { $0 } == count)
        }
    }

    @Test func swimlaneUsesThePaintedFramesAndPaddedDotTargetsForHits() {
        let scale = RowTimeScale(domain: date(0)...date(100), width: 200)
        let lane = SwimlaneTimeline.Lane(
            name: "Lane", slot: 0, spans: [(date(-2), date(60)), (date(40), date(90)), (date(99.9), date(101))],
            dots: [.init(date: date(45), hue: .slot(1), name: "First"), .init(date: date(46), hue: .slot(2), name: "Second")])
        #expect(lane.spanFrame(0, scale: scale, pixel: 1) == CGRect(x: 0, y: 9, width: 120, height: 10))
        #expect(lane.spanFrame(1, scale: scale, pixel: 1) == CGRect(x: 80, y: 9, width: 100, height: 10))
        #expect(lane.spanFrame(2, scale: scale, pixel: 1) == CGRect(x: 199, y: 9, width: 1, height: 10))
        #expect(lane.dotFrame(1, scale: scale) == CGRect(x: 89, y: 11, width: 6, height: 6))
        func hit(_ x: CGFloat, _ y: CGFloat) -> SwimlaneTimeline.Lane.Hit? {
            lane.hit(at: CGPoint(x: x, y: y), scale: scale, pixel: 1)
        }
        #expect(hit(199.25, 14) == .span(2))
        #expect(hit(80, 9) == .span(1))
        #expect(hit(79, 9) == .span(0))
        #expect(hit(84, 20) == .dot(0))
        #expect(hit(86, 20) == .dot(1))
        #expect(hit(86, 20.1) == nil)
        #expect(hit(198.9, 14) == nil)
    }

    @Test func fractionalSpanEdgesAlignIndependentlyInPoints() {
        let scale = RowTimeScale(domain: date(0)...date(100), width: 100)
        let lane = SwimlaneTimeline.Lane(name: "Lane", slot: 0, spans: [(date(10.3), date(20.7))])
        let frame = lane.spanFrame(0, scale: scale, pixel: 0.5)
        #expect(scale.drawingFrame(frame, pixel: 0.5, direction: .leftToRight) == CGRect(x: 10.5, y: 9, width: 10, height: 10))
        #expect(scale.drawingFrame(frame, pixel: 1, direction: .leftToRight) == CGRect(x: 10, y: 9, width: 11, height: 10))
        let dot = CGRect(x: 17.25, y: 11, width: 6, height: 6)
        #expect(scale.drawingFrame(dot, pixel: 0.5, direction: .rightToLeft) == CGRect(x: 77, y: 11, width: 6, height: 6))
    }

    @Test func expandedStateRunsWinHitsAcrossTheirPaintedWidth() {
        let scale = RowTimeScale(domain: date(0)...date(100), width: 100)
        let row = StateStrip.Row(
            name: "States",
            spans: [
                .init(start: date(20), end: date(20.25), state: .starting),
                .init(start: date(20.25), end: date(100), state: .running),
                .init(start: date(99.75), end: date(100), state: .failed)
            ])
        let band = StateStrip.Band(row, in: scale.domain)
        let frames = band.runs.map { $0.geometry(scale: scale, pixel: 1).frame }
        #expect(frames[1] == CGRect(x: 20, y: 5, width: 1, height: 14))
        #expect(frames[3] == CGRect(x: 99, y: 5, width: 1, height: 14))
        for (x, index) in [(19.9, 0), (20.5, 1), (21, 2), (99, 3), (100, 3)] {
            #expect(band.tooltip(at: x, scale: scale, pixel: 1, timeZone: .gmt) == band.runs[index].tooltip(timeZone: .gmt))
        }
    }
}
