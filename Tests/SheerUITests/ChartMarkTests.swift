import SwiftUI
import Synchronization
import Testing

@testable import SheerUI

@MainActor
struct ChartMarkTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)
    private let end = Date(timeIntervalSinceReferenceDate: 60)
    private let format: (Double) -> String = { $0.formatted() }
    private let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    private let green = Color(.sRGB, red: 0, green: 1, blue: 0)

    @Test func rowAndPointVisibilityFollowsInputOrder() throws {
        let rain = Raincloud(rows: [.init(name: "A", slot: 1, samples: [0, 1]), .init(name: "B", slot: 0, samples: [1, 2])], format: format)
        let strip = StateStrip(
            rows: [
                .init(name: "A", spans: [.init(start: start, end: end, state: .running)]),
                .init(name: "B", spans: [.init(start: start, end: end, state: .failed)])
            ], domain: start...end)
        let scatter = Scatter(
            points: [
                .init(id: 0, name: "Invalid", slot: 0, x: .nan, y: 4), .init(id: 1, name: "A", slot: 1, x: 1, y: 1),
                .init(id: 2, name: "B", slot: 0, x: 2, y: 2)
            ], x: "X", y: "Y", xFormat: format, yFormat: format)
        let chart = SampleChart(
            series: [
                ChartSeries(name: "A", slot: 1, points: [(start, 1), (end, 5)]),
                ChartSeries(name: "B", slot: 0, points: [(start, 5), (end, 1)])
            ], format: format)
        for (view, index) in [(AnyView(rain), 0), (AnyView(strip), 0), (AnyView(scatter), 1), (AnyView(chart), 0)] {
            let all = try colors(view, hidden: [])
            let remaining = try colors(view, hidden: [index])
            #expect(all.green > 0 && all.red > 0)
            #expect(remaining.green == 0 && remaining.red > 0)
        }
    }

    @Test func singleSeriesMarksUseLegendIndexZero() throws {
        let samples: [(date: Date, value: Double?)] = [(start, 4)]
        for view in [
            AnyView(WeekHeatmap(values: samples, format: format)), AnyView(ActivityCalendar(days: samples, format: format)),
            AnyView(Figure(label: "Trend", value: Text("42"), trend: [1, 3, 2], slot: 1))
        ] {
            #expect(try colors(view, hidden: [1]).green > 0)
            #expect(try colors(view, hidden: [0]).green == 0)
        }
    }

    @Test func scatterUsesOnePhysicalPixelForThemedAxisLines() throws {
        let chart = Scatter(
            points: [.init(id: 0, name: "Point", slot: 1, x: 1, y: 10), .init(id: 1, name: "Point", slot: 1, x: 10, y: 1)],
            x: "X", y: "Y", xFormat: format, yFormat: format, logX: true, logY: true)
        for scale: CGFloat in [1, 2] {
            let renderer = ImageRenderer(content: chart.theme { $0.palette.hairline = red }.environment(\.displayScale, scale).frame(width: 240, height: 160))
            renderer.scale = scale
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            var coverage = 0.0
            for x in 0..<bitmap.pixelsWide {
                let color = try #require(bitmap.colorAt(x: x, y: bitmap.pixelsHigh / 3))
                if color.redComponent > color.greenComponent + 0.5 { coverage += color.alphaComponent }
            }
            #expect(abs(coverage - 4) < 0.2)
        }
    }

    @Test func marksApplyDataChangesWithoutInheritedAnimation() {
        let updating = AnimationProbe()
        func animates<Content: View>(@ViewBuilder plot: @escaping (Bool) -> Content) -> Bool {
            let data = MarkUpdate()
            let view = UpdatedMarks(data: data, plot: plot).frame(width: 260, height: 160)
            let host = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 260, height: 160), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            window.contentView = host
            window.orderBack(nil)
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            updating.used.withLock { $0 = false }
            withAnimation(Animation(updating)) { data.changed = true }
            host.layoutSubtreeIfNeeded()
            host._renderForTest(interval: 1.0 / 60)
            return updating.used.withLock { $0 }
        }
        #expect(animates { changed in Rectangle().opacity(changed ? 0.5 : 1) })
        #expect(!animates { changed in WeekHeatmap(values: [(start, changed ? nil : 1)], format: format) })
        #expect(!animates { changed in ActivityCalendar(days: [(start, changed ? nil : 1)], format: format) })
        #expect(
            !animates { changed in
                StateStrip(
                    rows: [.init(name: "A", spans: [.init(start: start, end: changed ? end : start.addingTimeInterval(20), state: .running)])],
                    domain: start...end)
            })
        #expect(!animates { changed in Figure(label: "Trend", value: Text("42"), trend: changed ? [0, 2, 1] : [0, 1, 2]) })
    }

    @Test func heatmapHitTestsRespectGuttersAndMissingCalendarDays() {
        func hit(_ x: CGFloat, _ y: CGFloat) -> (row: Int, column: Int)? {
            HeatmapCell.hit(at: CGPoint(x: x, y: y), cellWidth: 8, cellHeight: 14, columns: 24)
        }
        #expect(hit(237, 109)?.column == 23)
        #expect(hit(237, 109)?.row == 6)
        #expect(hit(8, 0) == nil)
        #expect(hit(0, 14) == nil)
        #expect(hit(-1, 0) == nil)
        #expect(hit(240, 2) == nil)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = 1
        let weeks = ActivityCalendar.buckets(for: [(start, 2)], calendar: calendar)
        let row = calendar.component(.weekday, from: start) - 1
        let point = CGPoint(x: 3, y: CGFloat(row * 12 + 3))
        #expect(ActivityCalendar.day(at: point, weeks: weeks, cellSize: 10)?.date == calendar.startOfDay(for: start))
        #expect(ActivityCalendar.day(at: .zero, weeks: weeks, cellSize: 10) == nil)
        #expect(ActivityCalendar.day(at: point, weeks: [], cellSize: 10) == nil)
    }

    @Test func timelineHitTestsResolveOverlappingEventsInDrawingOrder() {
        let scale = RowTimeScale(domain: start...end, width: 60)
        let items = (0..<4).map { DotTimeline<Int>.Item(date: start, hue: .slot(0), name: "Event", id: $0) }
        let marks = DotTimeline.swarm(items, on: scale)
        #expect(DotTimeline.hit(at: CGPoint(x: 1, y: 21), marks: marks)?.id == 0)
        #expect(DotTimeline.hit(at: CGPoint(x: 1, y: 7), marks: marks)?.overflow.first?.id == 3)
        #expect(DotTimeline.hit(at: CGPoint(x: 8, y: 7), marks: marks, badgeSizes: [2: CGSize(width: 18, height: 12)])?.id == 2)
        #expect(DotTimeline.hit(at: CGPoint(x: 4, y: 21), marks: marks) == nil)

        let lane = SwimlaneTimeline.Lane(
            name: "Lane", slot: 0, spans: [(start, end), (start, start.addingTimeInterval(20))],
            dots: [.init(date: start, hue: .slot(0), name: "Dot")])
        #expect(lane.hit(at: CGPoint(x: 0, y: 14), scale: scale, pixel: 1) == .dot(0))
        #expect(lane.hit(at: CGPoint(x: 12, y: 14), scale: scale, pixel: 1) == .span(1))
        #expect(lane.hit(at: CGPoint(x: 59, y: 14), scale: scale, pixel: 1) == .span(0))
        #expect(lane.hit(at: CGPoint(x: 15, y: 6), scale: scale, pixel: 1) == nil)
    }

    @Test func stateStripMarksTakePriorityWithinFourPoints() {
        let first = StateStrip.Tick(date: start.addingTimeInterval(25), name: Text(verbatim: "First"))
        let second = StateStrip.Mark(date: start.addingTimeInterval(28), label: "Second")
        var row = StateStrip.Row(name: "States", spans: [.init(start: start, end: end, state: .running)], ticks: [first])
        row.marks.append(second)
        let scale = RowTimeScale(domain: start.addingTimeInterval(10)...end, width: 100)
        let band = StateStrip.Band(row, in: scale.domain)
        func label(at x: CGFloat) -> String? {
            band.tooltip(at: x, scale: scale, timeZone: .gmt)?._resolveText(in: EnvironmentValues()).components(separatedBy: "\n").first
        }
        #expect(label(at: 25.9) == "Running")
        #expect(label(at: 26) == "First")
        #expect(label(at: 32) == "First")
        #expect(label(at: 34) == "Second")
        #expect(label(at: 40) == "Second")
        #expect(label(at: 40.1) == "Running")
        #expect(label(at: -1) == nil)
    }

    @Test func waffleHitReturnsTheVisibleSegmentAndSkipsUnallocatedCells() {
        let data = WaffleData(parts: [.init(name: "A", slot: 1, value: 10), .init(name: "B", slot: 0, value: 15)], total: 100)
        #expect(data.cell(at: CGPoint(x: 99, y: 9), pitch: 10) == 0)
        #expect(data.cell(at: CGPoint(x: 0, y: 10), pitch: 10) == 1)
        #expect(data.cell(at: CGPoint(x: 50, y: 20), pitch: 10) == nil)
        #expect(data.cell(at: CGPoint(x: 100, y: 0), pitch: 10) == nil)
    }

    @Test func raincloudHitsVisibleRowFramesAndExcludesTheAxis() {
        let frames = [2: CGRect(x: 40, y: 0, width: 110, height: 44), 5: CGRect(x: 40, y: 44, width: 110, height: 44)]
        #expect(ChartRowBounds.hit(at: CGPoint(x: 70, y: 44), frames: frames)?.index == 5)
        #expect(ChartRowBounds.hit(at: CGPoint(x: 70, y: 44), frames: frames)?.point == CGPoint(x: 30, y: 0))
        #expect(ChartRowBounds.hit(at: CGPoint(x: 70, y: 88), frames: frames) == nil)
    }
    @Test func scrollingPausesEveryPlotInTheClipUntilThePointerMoves() {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 80), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let scroll = NSScrollView(frame: window.contentLayoutRect)
        let plots = NSView(frame: CGRect(x: 0, y: 0, width: 120, height: 320))
        let first = NSView()
        let second = NSView()
        plots.addSubview(first)
        plots.addSubview(second)
        scroll.documentView = plots
        window.contentView = scroll
        let stationary = CGPoint(x: 60, y: 40)
        let input = ChartPointerInput(mouseLocation: { stationary })
        input.attach()
        defer { input.detach() }
        var clears = 0
        input.enter(first) { clears += 1 }
        NotificationCenter.default.post(name: NSScrollView.willStartLiveScrollNotification, object: scroll)
        #expect(clears == 1)
        #expect(!input.accepts(first))
        #expect(!input.accepts(second))
        let moved = CGPoint(x: stationary.x + 1, y: stationary.y)
        input.pointerMoved(to: moved)
        #expect(!input.accepts(second))
        NotificationCenter.default.post(name: NSScrollView.didEndLiveScrollNotification, object: scroll)
        input.pointerMoved(to: stationary)
        #expect(!input.accepts(second))
        input.pointerMoved(to: moved)
        #expect(input.accepts(second))
        input.enter(second) { clears += 1 }
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 40))
        #expect(!input.accepts(second))
        #expect(clears == 2)
    }

    private func colors(_ view: some View, hidden: Set<Int>) throws -> (red: Int, green: Int) {
        let marks = view.environment(\.chartHiddenSeries, hidden).theme {
            $0.palette.kinds = [red, green]
            $0.palette.sequentialBlue = [green]
            $0.palette.ok = green
            $0.palette.danger = red
        }.frame(width: 240, height: 160)
        let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: marks).cgImage))
        var redPixels = 0
        var greenPixels = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: y), color.alphaComponent > 0.1 else { continue }
                if color.redComponent > color.greenComponent + 0.5 { redPixels += 1 }
                if color.greenComponent > color.redComponent + 0.5 { greenPixels += 1 }
            }
        }
        return (redPixels, greenPixels)
    }

    @Test(arguments: [(150, 100.0, 0.0, 1.0), (500, 200.0, 0.0, 0.5), (100, 299.0, 0.0, 1.0), (100, 240.0, 2.0, 1.0)])
    func sparkbarKeepsEveryBarWide(count: Int, width: CGFloat, gap: CGFloat, pixel: CGFloat) {
        let spans = Sparkbar.barSpans(count: count, width: width, gap: gap, pixel: pixel)
        let step = (width + gap) / CGFloat(count)
        #expect(spans.count == count)
        #expect(spans.first?.lowerBound == 0)
        #expect(abs((spans.last?.upperBound ?? 0) - width) < 0.001)
        #expect(spans.allSatisfy { $0.upperBound - $0.lowerBound >= min(pixel, step - gap) - 0.001 })
        #expect(zip(spans, spans.dropFirst()).allSatisfy { $0.upperBound <= $1.lowerBound + 0.001 })
    }
}

@Observable @MainActor private final class MarkUpdate {
    var changed = false
}

private struct UpdatedMarks<Content: View>: View {
    let data: MarkUpdate
    let plot: (Bool) -> Content
    var body: some View { plot(data.changed) }
}

private final class AnimationProbe: CustomAnimation {
    let used = Mutex(false)

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        used.withLock { $0 = true }
        return value
    }

    static func == (lhs: AnimationProbe, rhs: AnimationProbe) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
