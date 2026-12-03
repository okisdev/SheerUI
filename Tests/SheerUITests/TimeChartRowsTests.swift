import SwiftUI
import Testing

@testable import SheerUI

@MainActor
struct TimeChartRowsTests {
    private func date(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    @Test func durationCaptionsOmitUnrepresentableSpans() {
        for seconds in [Double.nan, .infinity, -.infinity, .greatestFiniteMagnitude, Double(Int64.max)] {
            #expect(chartDurationText(seconds) == nil)
        }
        #expect(chartDurationText(0.125) != nil)
        let run = StateStrip.Run(interval: date(0)..<date(.greatestFiniteMagnitude), state: .running)
        #expect(run.tooltip(timeZone: .gmt) == run.label)
    }

    @Test(arguments: [Double.infinity, .greatestFiniteMagnitude])
    func unrepresentableDurationsRenderInBothTimeRowForms(seconds: Double) throws {
        let domain = date(0)...date(seconds)
        let timeline = SwimlaneTimeline(lanes: [.init(name: "Lane", slot: 0, spans: [])], domain: domain)
        let strip = StateStrip(rows: [.init(name: "State", spans: [])], domain: domain)
        #expect(try bitmap(timeline.frame(width: 218)).pixelsHigh > 0)
        #expect(try bitmap(strip.frame(width: 218)).pixelsHigh > 0)
    }

    @Test func horizonRowsFoldAgainstTheSameVisiblePeak() throws {
        let domain = date(0)...date(10)
        let rows = HorizonRows(
            rows: [
                .init(name: "Low", slot: 0, points: [(date(0), 5), (date(10), 5), (date(11), 100)]),
                .init(name: "Middle", slot: 0, points: [(date(0), 15), (date(10), 15)]),
                .init(name: "Peak", slot: 0, points: [(date(0), 30), (date(10), 30)])
            ], domain: domain)
        let pixels = try bitmap(rows.frame(width: 300))
        func alpha(_ y: Int) -> CGFloat? { pixels.colorAt(x: 120, y: y)?.alphaComponent }
        for (y, expected) in [(5, 0.0), (18, 0.25), (29, 0.25), (42, 0.5), (55, 0.8), (66, 0.8)] {
            let opacity = try #require(alpha(y))
            #expect(abs(opacity - expected) < 0.015)
        }
    }

    @Test func horizonInterpolatesToTheBoundsAndLeavesMissingRunsEmpty() throws {
        let points: [HorizonSamples.Point] = [(date(4), 6), (date(6), .nan), (date(8), -4), (date(0), -2), (date(9), 0)]
        let clipped = HorizonSamples.clipped(points, to: date(1)...date(8.5))
        #expect(clipped.map(\.date) == [date(1), date(4), date(6), date(8), date(8.5)])
        #expect(clipped.map(\.value) == [0, 6, nil, -4, -2])
        #expect(HorizonSamples.value(at: date(2), in: clipped) == 2)
        #expect(HorizonSamples.value(at: date(5), in: clipped) == nil)
        #expect(HorizonSamples.value(at: date(7), in: clipped) == nil)
        #expect(HorizonSamples.value(at: date(9), in: clipped) == nil)

        let view = HorizonRows(
            rows: [.init(name: "Samples", slot: 1, points: [(date(0), 2), (date(2), 2), (date(5), nil), (date(8), -1), (date(10), -1)])],
            domain: date(0)...date(10), bands: 2)
        let pixels = try bitmap(view.frame(width: 344))
        let first = try plotX("Samples", fraction: 0.1)
        let gap = try plotX("Samples", fraction: 0.5)
        let last = try plotX("Samples", fraction: 0.9)
        #expect(pixels.colorAt(x: first, y: 12)?.alphaComponent ?? 0 > 0.75)
        #expect(pixels.colorAt(x: gap, y: 12)?.alphaComponent == 0)
        #expect(pixels.colorAt(x: last, y: 12)?.alphaComponent ?? 0 > 0.2)
    }

    @Test func swimlaneKeepsOverlappingIntervalsAndEndpointDots() {
        let lane = SwimlaneTimeline.Lane(
            name: "Lane", slot: 0,
            spans: [(-1, 3), (4, 12), (-5, 20), (9, 3), (2, 2), (10, 15), (-2, 0)].map { (date($0), date($1)) },
            dots: [-1, 0, 10, 11].map { .init(date: date($0), tone: \.ok, name: "Event") })
        let visible = lane.visible(in: date(0)...date(10))
        #expect(visible.spans.map { $0.start..<$0.end } == [date(-1)..<date(3), date(4)..<date(12), date(-5)..<date(20)])
        #expect(visible.dots.map(\.date) == [date(0), date(10)])
        #expect(lane.visible(in: date(3)...date(3)).spans.isEmpty)
    }

    @Test func swarmReusesFreeLevelsAndKeepsOverflowIdentities() {
        let scale = RowTimeScale(domain: date(0)...date(64), width: 64)
        let items = [0, 1, 2, 3, 4, 7, 8, 9, 10, 18].enumerated().map { index, second in
            DotTimeline<Int>.Item(date: date(Double(second)), tone: \.warning, name: "Event", id: index)
        }
        let marks = DotTimeline.swarm(items, on: scale)
        #expect(marks.map(\.level) == [0, 1, 2, 0, 1, 2, 0])
        #expect(marks.map(\.x) == [0, 1, 2, 7, 8, 9, 18])
        #expect(marks.map { [$0.id] + $0.overflow.map(\.id) } == [[0], [1], [2, 3, 4], [5], [6], [7, 8], [9]])
        let wide = RowTimeScale(domain: scale.domain, width: 512)
        #expect(DotTimeline.swarm(items, on: wide).allSatisfy { $0.level == 0 && $0.overflow.isEmpty })
    }

    @Test func pointerMomentUsesTheWholeDomainBetweenEvents() {
        let scale = RowTimeScale(domain: date(100)...date(200), width: 80)
        #expect(scale.date(at: -1) == date(100))
        #expect(scale.date(at: 81) == date(200))
        #expect(scale.date(at: 31) == date(138.75))
        #expect(scale.x(scale.date(at: 31)) == 31)
        let single = RowTimeScale(domain: date(100)...date(100), width: 80)
        #expect(single.date(at: 21) == date(100))
        #expect(single.x(date(100)) == 40)
    }

    @Test func allRowFormsDrawTheSharedMomentAtTheSamePixel() throws {
        let domain = date(0)...date(100)
        let horizon = HorizonRows(rows: [.init(name: "A", slot: 0, points: [])], domain: domain)
        let swim = SwimlaneTimeline(lanes: [.init(name: "A", slot: 0, spans: [], value: Text(verbatim: "12"))], domain: domain)
        let dots = DotTimeline<Int>(lanes: [.init(name: "A", items: [])], domain: domain) { _ in }
        for width: CGFloat in [224, 344] {
            let forms = [AnyView(horizon), AnyView(swim), AnyView(dots)]
            for form in forms {
                let content = form.frame(width: width).theme { $0.palette.secondaryInk = .red }
                let pixels = try bitmap(content.environment(\.chartHover, .constant(.init(date: date(75)))))
                let cursor = try plotX("A", fraction: 0.75, width: width)
                #expect(pixels.colorAt(x: cursor, y: 12)?.alphaComponent ?? 0 > 0.4)
                let clear = try bitmap(content.environment(\.chartHover, .constant(.init(date: date(101)))))
                #expect(clear.colorAt(x: cursor, y: 12)?.alphaComponent == 0)
            }
        }
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func timeMarksFollowTheLeadingEdge(direction: LayoutDirection) throws {
        let domain = date(0)...date(100)
        let rows = HorizonRows(rows: [.init(name: "H", slot: 0, points: [(date(10), 1), (date(30), 1)])], domain: domain)
        let lanes = SwimlaneTimeline(lanes: [.init(name: "S", slot: 0, spans: [(date(10), date(30))])], domain: domain)
        let dots = DotTimeline(lanes: [.init(name: "D", items: [.init(date: date(20), tone: \.live, name: "Event", id: 1)])], domain: domain) { _ in }
        for (form, name, y) in [(AnyView(rows), "H", 14), (AnyView(lanes), "S", 14), (AnyView(dots), "D", 21)] {
            let leading = try plotX(name, fraction: 0.2)
            let x = direction == .leftToRight ? leading : 343 - leading
            let pixels = try bitmap(form.frame(width: 344).environment(\.layoutDirection, direction))
            #expect(pixels.colorAt(x: x, y: y)?.alphaComponent ?? 0 > 0.75)
            #expect(pixels.colorAt(x: 343 - x, y: y)?.alphaComponent == 0)
        }
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func stateStripDrawsFourteenPointRunsHatchesAndCappedMarks(direction: LayoutDirection) throws {
        let row = StateStrip.Row(name: "A", spans: [.init(start: date(0), end: date(50), state: .running)], marks: [.init(date: date(75), label: "Event")])
        let strip = StateStrip(rows: [row], domain: date(0)...date(100))
            .theme {
                $0.palette.ok = .red
                $0.palette.ink = .black
            }
            .environment(\.layoutDirection, direction)
        for width: CGFloat in [224, 420] {
            let pixels = try bitmap(strip.frame(width: width))
            func x(_ fraction: CGFloat) throws -> Int {
                let leading = try plotX("A", fraction: fraction, width: width)
                return direction == .leftToRight ? leading : Int(width) - 1 - leading
            }
            let run = try x(0.25)
            let solid = (0..<24).filter { pixels.colorAt(x: run, y: $0)?.alphaComponent ?? 0 > 0.95 }
            #expect(solid == Array(5..<19))
            let gap = try x(0.6)
            let hatch = (gap..<gap + 8).compactMap { pixels.colorAt(x: $0, y: 12)?.alphaComponent }
            #expect(hatch.min() == 0 && hatch.max() ?? 0 > 0.04 && hatch.max() ?? 1 <= 0.085)
            let mark = try x(0.75)
            func tickWidth(at y: Int) -> Int {
                (mark - 5...mark + 5).filter { pixels.colorAt(x: $0, y: y)?.alphaComponent ?? 0 > 0.35 }.count
            }
            #expect(tickWidth(at: 4) == 6)
            #expect(tickWidth(at: 12) == 2)
        }
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func stateStripKeepsSubpixelRunsVisibleAtTheDomainEdges(direction: LayoutDirection) throws {
        let row = StateStrip.Row(
            name: "",
            spans: [
                .init(start: date(0), end: date(0.001), state: .running),
                .init(start: date(0.001), end: date(99.999), state: .stopped),
                .init(start: date(99.999), end: date(100), state: .running)
            ])
        let strip = StateStrip(rows: [row], domain: date(0)...date(100))
            .theme { $0.palette.ok = .red }
            .environment(\.layoutDirection, direction)
        let pixels = try bitmap(strip.frame(width: 344))
        for leading in [8, 287] {
            let x = direction == .leftToRight ? leading : 343 - leading
            let color = try #require(pixels.colorAt(x: x, y: 12)?.usingColorSpace(.deviceRGB))
            #expect(color.redComponent > color.greenComponent + 0.5 && color.alphaComponent > 0.95)
        }
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func groupDrawsOneSharedHairlineThroughTheLanesAndTheirSpacing(direction: LayoutDirection) throws {
        let domain = date(0)...date(100)
        let group = TimelineLaneGroup(spacing: 4) {
            ForEach(0..<2) { _ in TimelineLane(samples: [], domain: domain, scale: 0...1) { $0.formatted() } }
        }
        .frame(width: 100)
        .environment(\.chartHover, .constant(.init(date: date(25))))
        .environment(\.layoutDirection, direction)
        .theme { $0.palette.secondaryInk = .red }
        let pixels = try bitmap(group)
        let x = direction == .leftToRight ? 25 : 74
        for y in [2, 16, 29] {
            #expect((x - 1...x + 1).contains { pixels.colorAt(x: $0, y: y)?.alphaComponent ?? 0 > 0.4 })
            #expect(pixels.colorAt(x: 99 - x, y: y)?.alphaComponent == 0)
        }
    }

    @Test func timelineHuesResolveFromTheCurrentThemeAndAcceptLegacyToneEdits() throws {
        let domain = date(0)...date(10)
        var dot = SwimlaneTimeline.Dot(date: date(2), hue: .slot(5), name: "First")
        var item = DotTimeline<Int>.Item(date: date(2), hue: .slot(5), name: "First", id: 1)
        var palette = Theme.Palette()
        palette.kinds = [.green, .blue]
        palette.warning = .red
        #expect(palette[keyPath: dot.tone] == .blue)
        #expect(palette[keyPath: item.tone] == .blue)
        let slotDot = dot
        let slotItem = item
        dot.date = date(8)
        item.date = dot.date
        item.id = 2
        dot.tone = \.warning
        item.tone = \.warning
        let swim = SwimlaneTimeline(lanes: [.init(name: "Lane", slot: 0, spans: [], dots: [slotDot, dot])], domain: domain)
        let dots = DotTimeline(lanes: [.init(name: "Lane", items: [slotItem, item])], domain: domain) { _ in }
        for (form, y) in [(AnyView(swim), 14), (AnyView(dots), 21)] {
            let pixels = try bitmap(form.frame(width: 344).theme { $0.palette = palette })
            let early = try plotX("Lane", fraction: 0.2)
            let late = try plotX("Lane", fraction: 0.8)
            let first = try #require(pixels.colorAt(x: early, y: y)?.usingColorSpace(.deviceRGB))
            let second = try #require(pixels.colorAt(x: late, y: y)?.usingColorSpace(.deviceRGB))
            #expect(first.blueComponent > first.redComponent + 0.5)
            #expect(second.redComponent > second.blueComponent + 0.5)
        }
    }

    @Test func timelineLaneDrawsContinuousSlicesAndUsesTheVisibleRampEnds() throws {
        let samples: [TimelineLane.Sample] = [
            .init(date: date(-1), value: -1), .init(date: date(20), value: 1),
            .init(date: date(35), value: nil), .init(date: date(45), value: 2)
        ]
        let lane = TimelineLane(samples: samples, domain: date(0)...date(60), scale: -1...1) { $0.formatted() }
        let pixels = try bitmap(
            lane.frame(width: 120).theme {
                $0.palette.sequentialBlue = [.clear, .red, .green, .blue]
                $0.palette.ink = .black
            })
        #expect(pixels.pixelsHigh == 14)
        for (x, red) in [(20, true), (60, false), (100, false)] {
            let color = try #require(pixels.colorAt(x: x, y: 7)?.usingColorSpace(.deviceRGB))
            #expect(color.alphaComponent == 1)
            #expect(red ? color.redComponent > 0.95 : color.blueComponent > 0.95)
        }
        #expect(pixels.colorAt(x: 40, y: 0)?.alphaComponent == 1)
        #expect(pixels.colorAt(x: 69, y: 0)?.alphaComponent ?? 1 < 0.5)
        #expect(pixels.colorAt(x: 80, y: 0)?.alphaComponent == 0)
        let baseline = (0..<14).compactMap { pixels.colorAt(x: 80, y: $0)?.alphaComponent }.filter { $0 > 0 }
        #expect(baseline.count == 1 && abs(baseline[0] - 0.08) < 0.01)
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func timelineLaneMarkAndSharedMomentAlignWithTheAxisTick(direction: LayoutDirection) throws {
        let domain = date(17)...date(267)
        let tick = date(60)
        let chart = VStack(spacing: 0) {
            TimeAxis(domain: domain)
            TimelineLane(samples: [], domain: domain, scale: 0...1, marks: [.init(date: tick, tone: \.ok, label: "Event")]) { $0.formatted() }
            TimelineLane(samples: [], domain: domain, scale: 0...1) { $0.formatted() }
                .environment(\.chartHover, .constant(ChartHover(date: tick)))
        }
        .environment(\.locale, Locale(identifier: "en_GB"))
        .environment(\.timeZone, .gmt)
        .environment(\.layoutDirection, direction)
        .theme { $0.palette.ok = .red }
        for width in [400, 600] {
            let pixels = try bitmap(chart.frame(width: CGFloat(width)))
            #expect(pixels.pixelsHigh == 48)
            let leading = Int(Double(width) * 43 / 250)
            let x = direction == .leftToRight ? leading : width - 1 - leading
            func labelInk(near center: Int) -> Bool {
                (center - 4...center + 4).contains { x in
                    (0..<20).contains { y in (pixels.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 }
                }
            }
            #expect(labelInk(near: x))
            #expect(!labelInk(near: width - 1 - x))
            let dot = try #require(pixels.colorAt(x: x, y: 27)?.usingColorSpace(.deviceRGB))
            #expect(dot.redComponent > 0.95 && dot.alphaComponent == 1)
            #expect((x - 1...x + 1).contains { (pixels.colorAt(x: $0, y: 37)?.alphaComponent ?? 0) > 0.2 })
        }
    }

    @Test func hidingALaneUsesItsInputIndexAcrossAllTimeForms() throws {
        let domain = date(0)...date(100)
        let rows = HorizonRows(
            rows: [0, 50].map { start in
                .init(name: "Row", slot: 9, points: [(date(Double(start)), 1), (date(Double(start + 20)), 1)])
            }, domain: domain)
        let lanes = SwimlaneTimeline(
            lanes: [0, 50].map { start in
                .init(name: "Lane", slot: 9, spans: [(date(Double(start)), date(Double(start + 20)))])
            }, domain: domain)
        let dots = DotTimeline(
            lanes: [0, 50].map { start in
                .init(name: "Lane", items: [.init(date: date(Double(start + 10)), hue: .slot(9), name: "Item", id: start)])
            }, domain: domain
        ) { _ in }
        for (form, name, y) in [(AnyView(rows), "Row", 12), (AnyView(lanes), "Lane", 14), (AnyView(dots), "Lane", 21)] {
            let early = try plotX(name, fraction: 0.1)
            let late = try plotX(name, fraction: 0.6)
            let pixels = try bitmap(form.frame(width: 344).environment(\.chartHiddenSeries, [0]))
            #expect(pixels.colorAt(x: early, y: y)?.alphaComponent == 0)
            #expect(pixels.colorAt(x: late, y: y)?.alphaComponent ?? 0 > 0.75)
        }
    }

    @Test func subpixelSwimlaneSpansRemainVisibleAtBothDomainEdges() throws {
        let lane = SwimlaneTimeline.Lane(name: "Lane", slot: 0, spans: [(date(-1), date(0.001)), (date(99.999), date(101))])
        let pixels = try bitmap(SwimlaneTimeline(lanes: [lane], domain: date(0)...date(100)).frame(width: 344))
        for x in [try plotX("Lane", fraction: 0), try plotX("Lane", fraction: 1) - 1] {
            #expect(pixels.colorAt(x: x, y: 14)?.alphaComponent ?? 0 > 0.75)
        }
    }

    @Test(arguments: ["A", "A reasonably long name", String(repeating: "W", count: 80)])
    func plotStartsAfterTheLongestNameUpToThirtyFivePercent(name: String) throws {
        let domain = date(0)...date(100)
        let lanes = ["", name].map { SwimlaneTimeline.Lane(name: Text(verbatim: $0), slot: 0, spans: [(domain.lowerBound, domain.upperBound)]) }
        let timeline = SwimlaneTimeline(lanes: lanes, domain: domain).theme { $0.palette.kinds = [.red] }
        for width: CGFloat in [200, 420] {
            let pixels = try bitmap(timeline.frame(width: width))
            for y in [14, 42] {
                let first = try #require(
                    (0..<pixels.pixelsWide).first { x in
                        guard let color = pixels.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { return false }
                        return color.redComponent > color.greenComponent + 0.5 && color.alphaComponent > 0.9
                    })
                #expect(abs(first - (try plotX(name, fraction: 0, width: width))) <= 1)
            }
        }
    }

    private func plotX(_ name: String, fraction: CGFloat, width: CGFloat = 344) throws -> Int {
        let label = Text(verbatim: name).textRole(.rowMeta)
        let measured = try #require(ImageRenderer(content: label).nsImage).size.width
        let start = min(measured, width * 0.35) + 8
        return Int(start + fraction * (width - start - 56))
    }

    private func bitmap(_ content: some View) throws -> NSBitmapImageRep {
        NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: content.environment(\.displayScale, 1)).cgImage))
    }
}
