import SwiftUI
import Testing

@testable import SheerUI

struct ChartFrameTests {
    private func date(_ seconds: Double) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }

    private func data(_ values: [[Double?]], times: [Double], mode: SampleChart.Mode = .line, markers: [ChartMarker] = []) -> SampleChartData {
        let series = values.map { samples in
            ChartSeries(name: "Series", slot: 0, points: Array(zip(times.map(date), samples)))
        }
        return SampleChartData(series: series, mode: mode, ceiling: nil, minimumPeak: 1, markers: markers)
    }

    @Test func tooltipFoldsOnlyNonzeroVisibleSeriesAfterSorting() throws {
        let values = [0, 2, 10, 2, 9, 8, 7, 6, 5, 4, 3, 1, 0].map { [Double($0)] }
        let chart = data(values, times: [0]).displaying(hidden: [4])
        let reading = try #require(SampleChartReadings(data: chart).reading(at: date(0)))
        #expect(reading.rows.map(\.id) == [2, 5, 6, 7, 8, 9, 10, 1])
        #expect(reading.more == 2)
        #expect(reading.points.count == 12)
        let short = try #require(SampleChartReadings(data: data([[0], [nil], [4]], times: [0])).reading(at: date(0)))
        #expect(short.rows.map(\.id) == [2])
        #expect(short.more == 0)
    }

    @Test func togglesPreserveOneSeriesAndRecoverFromRemovedItems() {
        var hidden: Set<Int> = []
        ChartLegend.toggle(0, count: 1, hidden: &hidden)
        #expect(hidden.isEmpty)
        for index in [1, 0, 2] { ChartLegend.toggle(index, count: 3, hidden: &hidden) }
        #expect(hidden == [0, 1])
        ChartLegend.toggle(0, count: 3, hidden: &hidden)
        ChartLegend.toggle(2, count: 3, hidden: &hidden)
        #expect(hidden == [1, 2])
        #expect(ChartLegend.validSelection([0, 1, 3], count: 2) == [1])
        #expect(ChartLegend.validSelection(hidden, count: 0).isEmpty)
    }

    @Test func markersBetweenSamplesUseTheSharedMomentAndRespectGaps() {
        let marker = ChartMarker(date: date(1), name: "Event")
        let chart = data([[2, 6, 10], [5, nil, 9]], times: [0, 2, 4], markers: [marker])
        let moment = chart.hoverDate(at: date(1.2))
        #expect(moment == marker.date)
        #expect(SampleChartReadings(data: chart).reading(at: moment)?.rows.map(\.point.value) == [4])
        let step = data([[2, 6, 10]], times: [0, 2, 4], mode: .step)
        #expect(SampleChartReadings(data: step).points(at: moment).map(\.point.value) == [2])
    }

    @Test func hidingAStackCollapsesItsSpaceAndKeepsBothDomains() throws {
        let chart = data([[2, 4], [1, 3], [3, 5]], times: [0, 2], mode: .stacked)
        let target = ChartReference(value: 8, name: "Target")
        let all = chart.displaying(hidden: [], forecasts: chart.forecasts(to: target))
        let hidden = chart.displaying(hidden: [0, 2], forecasts: chart.forecasts(to: target))
        #expect(hidden.domain == all.domain)
        #expect(hidden.scale.domain == all.scale.domain)
        #expect(hidden.segments.flatMap(\.points).map(\.end) == [1, 3])
        let projection = try #require(hidden.projection)
        #expect(projection.series == 1)
        #expect(abs(projection.crossing.timeIntervalSince(date(7))) < 1e-9)
        #expect(projection.endValue == 8)
        #expect(all.projection?.endValue == 15)
    }

    @MainActor @Test func mirroredStacksRestackVisibleLayersAndKeepTheirDomain() throws {
        let chart = data([[3, 5], [4, 1], [7, 2], [8, 3]], times: [0, 2], mode: .mirroredStacked(below: [0, 2]))
        let presentation = SampleChartPresentation(data: chart)
        let all = presentation.readings(hidden: [])
        let points = all.points(at: date(0))
        #expect(points.map(\.id) == [0, 1, 2, 3])
        #expect(points.map(\.point.start) == [0, 0, -3, 4])
        #expect(points.map(\.point.end) == [-3, 4, -10, 12])
        #expect(all.data.scale.domain == -12...12)
        let sides = try #require(all.reading(at: date(0))?.sides)
        #expect(sides.above.rows.map(\.id) == [1, 3])
        #expect(sides.below.rows.map(\.id) == [0, 2])
        #expect(sides.above.rows.map(\.point.value) == [4, 8])
        #expect(sides.below.rows.map(\.point.value) == [3, 7])
        #expect(sides.above.total == 12)
        #expect(sides.below.total == 10)

        let hidden = presentation.readings(hidden: [0, 1])
        #expect(hidden.data.domain == all.data.domain)
        #expect(hidden.data.scale.domain == all.data.scale.domain)
        let visible = hidden.points(at: date(0))
        #expect(visible.map(\.id) == [2, 3])
        #expect(visible.map(\.point.start) == [0, 0])
        #expect(visible.map(\.point.end) == [-7, 8])
        let visibleSides = try #require(hidden.reading(at: date(0))?.sides)
        #expect(visibleSides.above.rows.map(\.id) == [3])
        #expect(visibleSides.below.rows.map(\.id) == [2])
        #expect(visibleSides.above.total == 8)
        #expect(visibleSides.below.total == 7)
        #expect(presentation.readings(hidden: [0, 1, 2, 3]).reading(at: date(0))?.showsTooltip == false)
    }

    @Test func mirroredTooltipIncludesZeroLayersAndAllRows() throws {
        let chart = data((0..<10).map { [Double($0)] }, times: [0], mode: .mirroredStacked(below: []))
        let reading = try #require(SampleChartReadings(data: chart).reading(at: date(0)))
        let sides = try #require(reading.sides)
        #expect(reading.showsTooltip)
        #expect(sides.above.rows.map(\.point.value) == (0..<10).map(Double.init))
        #expect(sides.above.total == 45)
        #expect(sides.below.rows.isEmpty)
        #expect(sides.below.total == 0)
    }

    @Test func mirroredStackForecastProjectsOnItsSideAndKeepsTheScaleSymmetric() {
        let chart = data([[1, 2], [3, 4], [1, 3]], times: [0, 2], mode: .mirroredStacked(below: [0, 2]))
        let forecasts = chart.forecasts(to: ChartReference(value: 5, name: "Target"))
        let all = chart.displaying(hidden: [], forecasts: forecasts)
        #expect(all.scale.domain == -7...7)
        #expect(all.projection?.endValue == -7)
        let hidden = chart.displaying(hidden: [0], forecasts: forecasts)
        #expect(hidden.scale.domain == all.scale.domain)
        #expect(hidden.projection?.endValue == -5)
    }

    @Test func forecastFitsAllObservationsAtTheirActualTimes() throws {
        let offset = 800_000_000.0
        let samples = data([[2, 2, 6, nil]], times: [offset, offset + 1, offset + 3, offset + 4])
        let fit = try #require(samples.displaying(hidden: [], forecasts: samples.forecasts(to: ChartReference(value: 8, name: "Target"))).projection)
        #expect(abs(fit.startValue - 40.0 / 7) < 1e-10)
        #expect(abs(fit.crossing.timeIntervalSince(date(offset)) - 4.6) < 1e-6)
        let falling = data([[8, 6, 2]], times: [0, 1, 3])
        #expect(falling.displaying(hidden: [], forecasts: falling.forecasts(to: ChartReference(value: 0, name: "Target"))).crossing == date(4))
    }

    @Test func forecastRequiresAFiniteFutureCrossing() {
        func crossing(_ values: [Double?], _ target: Double) -> Date? {
            let chart = data([values], times: values.indices.map(Double.init))
            return chart.displaying(hidden: [], forecasts: chart.forecasts(to: ChartReference(value: target, name: "Target"))).projection?.crossing
        }
        #expect(crossing([], 1) == nil)
        #expect(crossing([nil, 1], 2) == nil)
        #expect(crossing([3, 3, 3], 4) == nil)
        #expect(crossing([1, 2], 0) == nil)
        #expect(crossing([1, 2], 2) == nil)
        #expect(crossing([2, 1], 3) == nil)
        #expect(crossing([1, 2], .infinity) == nil)
    }

    @Test func emptyMomentsAndHiddenRowsHaveNoTooltipWhileMarkerOnlyMomentsDo() throws {
        let marker = ChartMarker(date: date(1.5), name: "Event")
        let chart = data([[0, 4, nil], [0, nil, nil]], times: [0, 1, 2], markers: [marker])
        let readings = SampleChartReadings(data: chart)
        #expect(readings.reading(at: date(0))?.showsTooltip == false)
        #expect(readings.reading(at: date(1))?.showsTooltip == true)
        #expect(readings.reading(at: date(2))?.showsTooltip == false)
        let event = try #require(readings.reading(at: marker.date))
        #expect(event.showsTooltip && event.rows.isEmpty)
        #expect(event.markers.map(\.date) == [marker.date])
        let hidden = chart.displaying(hidden: [0])
        #expect(SampleChartReadings(data: hidden).reading(at: date(1))?.showsTooltip == false)
    }

    @MainActor @Test(arguments: [60, 160], [SampleChart.Mode.line, .mirroredStacked(below: [1])])
    func renderedTooltipStaysInsideTheWindowAtItsLowerEdge(windowHeight: Int, mode: SampleChart.Mode) throws {
        let chart = data([[2], [3], [4]], times: [0], mode: mode)
        let reading = try #require(SampleChartReadings(data: chart).reading(at: date(0)))
        let width: CGFloat = 320
        let height = CGFloat(windowHeight)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let content = Color.clear.frame(width: width, height: height)
            .overlay(alignment: .bottomTrailing) {
                ChartTooltip(point: CGPoint(x: 37, y: 18)) {
                    SampleChartTooltip(series: chart.series, date: date(0), reading: reading, format: { String(Int($0)) })
                }
                .frame(width: 40, height: 20)
                .clipped()
            }
        let host = NSHostingView(rootView: content)
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        let card = try #require(host.subviews.last { $0 is NSHostingView<AnyView> })
        let frame = host.convert(card.bounds, from: card)
        #expect(frame.height > 20)
        #expect(frame.maxX == width - 3 - Theme.standard.density.length(Metrics.space8))
        #expect(frame.maxY == height)
        #expect(host.bounds.contains(frame))

    }

    @MainActor @Test(arguments: [SampleChart.Mode.line, .mirroredStacked(below: [0])])
    func hoverMomentUpdatesTheOverlayWithoutRebuildingPaths(mode: SampleChart.Mode) throws {
        let values = [(date(0), 12.75), (date(1), 28.25)]
        var formattedMarks = 0
        let chart = SampleChart(series: [.init(name: "Sample", slot: 1, points: values)], mode: mode) { value in
            if values.contains(where: { $0.1 == value }) { formattedMarks += 1 }
            return String(value)
        }
        var binding: Binding<ChartHover>?
        let content = ChartHoverReader { hover in
            let _ = binding = hover
            chart.environment(\.chartHover, hover)
        }
        .frame(width: 300, height: 160)
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 160), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        window.ignoresMouseEvents = true
        host.layoutSubtreeIfNeeded()
        func pixels() throws -> Data {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try #require(bitmap.representation(using: .png, properties: [:]))
        }
        let idle = try pixels()
        let initial = formattedMarks
        let readings = chart.presentation.readings(hidden: [])
        let drawing = try #require(readings.drawing)
        #expect(!drawing.paths[0].line.isEmpty)
        let hover = try #require(binding)
        for moment in [date(0), date(1), nil] as [Date?] {
            hover.wrappedValue = ChartHover(date: moment)
            host.layoutSubtreeIfNeeded()
            host._renderForTest(interval: 1.0 / 60)
            #expect((try pixels() == idle) == (moment == nil))
            #expect(readings.drawing === drawing)
            #expect(formattedMarks == initial)
        }
    }

    @Test func forecastHorizonUsesTheOriginalVisibleDomain() {
        let series = ChartSeries(name: "Series", slot: 0, points: [(date(3), 3.0), (date(7), 7.0)])
        let chart = SampleChartData(series: [series], mode: .line, ceiling: nil, minimumPeak: 1, domain: date(0)...date(10))
        func drawing(_ target: Double) -> SampleChartData {
            chart.displaying(hidden: [], forecasts: chart.forecasts(to: ChartReference(value: target, name: "Target")))
        }
        #expect(drawing(40).projection?.crossing == date(40))
        let distant = drawing(40.01)
        #expect(distant.projection == nil)
        #expect(distant.crossing == nil)
        #expect(distant.domain == chart.domain)
        #expect(distant.scale.domain == chart.scale.domain)
    }

    @Test(arguments: [([0.0, 0, 10], 9.0), ([10, 10, 0], 1), ([1, 3, 3], 3), ([3], 3)] as [([Double], Double)])
    func reachedTargetReportsNowWithoutDrawingAProjection(values: [Double], target: Double) {
        let chart = data([values], times: values.indices.map(Double.init))
        let drawing = chart.displaying(hidden: [], forecasts: chart.forecasts(to: ChartReference(value: target, name: "Target"), now: date(60)))
        #expect(drawing.crossing == date(60))
        #expect(drawing.projection == nil)
        #expect(drawing.domain == chart.domain)
    }

    @MainActor @Test func pointerBucketsReuseTheVisibleStackAndForecast() {
        let chart = data([[1, 2], [3, 4]], times: [0, 2], mode: .stacked)
        let presentation = SampleChartPresentation(data: chart, target: ChartReference(value: 5, name: "Target"))
        let first = presentation.readings(hidden: [])
        let source = UUID()
        var current = ChartHover(date: chart.hoverDate(at: date(1.1)), source: source)
        var writes = 0
        let hover = Binding(
            get: { current },
            set: {
                current = $0; writes += 1
            })
        hover.updateMoment(chart.hoverDate(at: date(1.9)), from: source)
        #expect(writes == 0)
        hover.updateMoment(chart.hoverDate(at: date(0.9)), from: source)
        #expect(current.date == date(0))
        hover.updateMoment(chart.hoverDate(at: date(0.9)), from: UUID())
        #expect(writes == 2)
        #expect(first === presentation.readings(hidden: []))
        #expect(first.reading(at: date(2))?.rows.map(\.point.end) == [6, 2])
        let hidden = presentation.readings(hidden: [0])
        #expect(first !== hidden)
        #expect(hidden.reading(at: date(2))?.rows.map(\.point.end) == [4])
        #expect(hidden.data.projection?.endValue == 5)
    }

    @MainActor @Test(arguments: [120.0, 480.0]) func frameKeepsItsFootprintAcrossStates(width: CGFloat) throws {
        let series = [ChartSeries(name: "Measured", slot: 0, points: [(date(0), 4), (date(1), 8)])]
        let chart = SampleChart(series: series, height: 96, format: { $0.formatted() }).forecast(to: 12, name: "Target")
        let states: [ChartFrameState] = [.loading, .empty("Empty"), .failed("Failed"), .loaded, .switching]
        let sizes = try states.map { state in
            let frame = ChartFrame(title: "History", trailing: Text("Latest"), legend: chart.legend, state: state, height: 72) { chart }
            return try #require(ImageRenderer(content: frame.frame(width: width)).nsImage).size
        }
        #expect(sizes.allSatisfy { $0 == sizes.first })
        #expect(sizes[0].height > 72)
        #expect(sizes[0].width == width)
    }

    @MainActor @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func topValueTickLabelStaysInsideThePlot(direction: LayoutDirection) throws {
        let height: CGFloat = 160
        let chart = SampleChart(
            series: [], ceiling: 16 * 1_073_741_824, markers: [.init(date: date(0), name: "Event")], height: height, valueScale: .binary
        ) { value in
            "\(Int(value / 1_073_741_824)) GB"
        }
        func inkRows(_ view: some View) throws -> [CGFloat] {
            let renderer = ImageRenderer(content: view.environment(\.displayScale, 1))
            renderer.scale = 1
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            return (0..<bitmap.pixelsHigh).filter { y in
                (0..<bitmap.pixelsWide).contains { x in
                    (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.15
                }
            }.map { CGFloat($0) / renderer.scale }
        }
        let rows = try inkRows(chart.frame(width: 240).environment(\.layoutDirection, direction))
        let top = try #require(rows.first)
        let topLabel = rows.prefix { $0 < top + 15 }
        let reference = try inkRows(Text(verbatim: "16 GB").textRole(.rowMeta).monospacedDigit())
        let lastRow = try #require(topLabel.last)
        #expect(top >= 1 && lastRow < height)
        #expect(abs(topLabel.count - reference.count) <= 1, "Rendered rows: \(rows)")
    }

    @MainActor @Test(arguments: [CGFloat(160), 400])
    func cardAlignsItsHeaderAndInsetsThePlot(width: CGFloat) throws {
        var plot = CGRect.null
        var lines: [CGRect] = []
        let card = ChartFrame(style: .card, title: "History", value: "42", detail: "Latest", height: 32) {
            GeometryReader { geometry in
                let _ = plot = geometry.frame(in: .named("card"))
                Color.clear
            }
        }
        .frame(width: width)
        .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
            GeometryReader { geometry in
                let _ =
                    lines = layouts.compactMap { text in
                        let origin = geometry[text.origin]
                        return text.layout.first?.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y)
                    }
                Color.clear
            }
        }
        .coordinateSpace(.named("card"))
        let size = try #require(ImageRenderer(content: card).nsImage).size
        try #require(lines.count == 3)
        let (title, value, detail) = (lines[0], lines[1], lines[2])
        #expect(lines.allSatisfy { abs($0.minX - 20) <= 1 })
        #expect(abs(value.minY - title.maxY - 6) <= 1)
        #expect(abs(detail.minY - value.maxY - 4) <= 1)
        #expect(abs(plot.minY - detail.maxY - 16) <= 1)
        #expect(plot == CGRect(x: 20, y: size.height - 52, width: width - 40, height: 32))
    }

    @MainActor @Test(arguments: [Theme.GroupSurface.plain, .card])
    func structuredHeaderShowsTwoFactsOnOneLine(style: Theme.GroupSurface) throws {
        enum Field: TextAttribute { case title, value, avg, avgValue, max, maxValue, extra }
        var frames: [Field: CGRect] = [:]
        var plotTop: CGFloat = 0
        let frame = ChartFrame(
            style: style, title: Text("Memory").customAttribute(Field.title), value: Text("Legacy").customAttribute(Field.extra),
            reading: .init(value: Text("4.77 GB").customAttribute(Field.value), denominator: Text("16 GB")),
            detail: Text("Detail").customAttribute(Field.extra),
            facts: [
                .init(label: Text("avg").customAttribute(Field.avg), value: Text("1.0 GB").customAttribute(Field.avgValue)),
                .init(label: Text("max").customAttribute(Field.max), value: Text("4.3 GB").customAttribute(Field.maxValue)),
                .init(label: Text("Other").customAttribute(Field.extra), value: Text("0"))
            ], height: 32
        ) {
            GeometryReader { geometry in
                let _ = plotTop = geometry.frame(in: .named("frame")).minY
                Color.clear
            }
        }
        .frame(width: 300)
        .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
            GeometryReader { geometry in
                let _ =
                    frames = layouts.reduce(into: [:]) { found, text in
                        guard let line = text.layout.first, let field = line.first?[Field.self] else { return }
                        let origin = geometry[text.origin]
                        found[field] = line.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y)
                    }
                Color.clear
            }
        }
        .coordinateSpace(.named("frame"))
        _ = try #require(ImageRenderer(content: frame).nsImage)
        let title = try #require(frames[.title])
        let value = try #require(frames[.value])
        let avg = try #require(frames[.avg])
        let avgValue = try #require(frames[.avgValue])
        let max = try #require(frames[.max])
        let maxValue = try #require(frames[.maxValue])
        #expect(frames[.extra] == nil)
        #expect(abs(value.minY - title.maxY - 6) <= 1)
        #expect(abs(avg.minY - value.maxY - 4) <= 1)
        #expect([avgValue, max, maxValue].allSatisfy { $0.minY == avg.minY })
        #expect(abs(max.minX - avgValue.maxX - 16) <= 1)
        #expect(abs(plotTop - avg.maxY - 16) <= 1)
    }

    @MainActor @Test(arguments: [false, true])
    func readingRendersASlashAndDenominatorInSecondaryInk(hasDenominator: Bool) throws {
        let value = Text(verbatim: "4.77 GB")
        let denominator = Text(verbatim: "16 GB")
        let reading = ChartReading(value: value, denominator: hasDenominator ? denominator : nil)
        let reference = HStack(alignment: .firstTextBaseline, spacing: 4) {
            value.textRole(.figure).foregroundStyle(Color.blue)
            if hasDenominator {
                Text(verbatim: "/").textRole(.rowMeta).foregroundStyle(Color.red)
                denominator.textRole(.rowMeta).foregroundStyle(Color.red)
            }
        }
        .monospacedDigit()
        func render(_ view: some View) throws -> Data {
            let image = try #require(ImageRenderer(content: view).cgImage)
            return try #require(image.dataProvider?.data as Data?)
        }
        #expect(
            try render(
                reading.theme {
                    $0.palette.ink = .blue
                    $0.palette.secondaryInk = .red
                }) == render(reference))
    }

    @MainActor @Test func cardPreservesTheTitleAndMovesTrailingBelowWhenItCannotFit() throws {
        enum Field: TextAttribute { case title, detail, trailing }
        for width: CGFloat in [200, 480] {
            var fields: [Field: (frame: CGRect, truncated: Bool)] = [:]
            let card = ChartFrame(
                style: .card, title: Text("Weekly history").customAttribute(Field.title), value: Text("42"),
                detail: Text(verbatim: String(repeating: "Details ", count: 30)).customAttribute(Field.detail),
                trailing: Text("Updated yesterday").customAttribute(Field.trailing)
            ) { Color.clear }
            .frame(width: width)
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { geometry in
                    let _ =
                        fields = Dictionary(
                            uniqueKeysWithValues: layouts.compactMap { text in
                                guard let line = text.layout.first, let field = line.first?[Field.self] else { return nil }
                                let origin = geometry[text.origin]
                                return (field, (line.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y), text.layout.isTruncated))
                            })
                    Color.clear
                }
            }
            _ = try #require(ImageRenderer(content: card).cgImage)
            let title = try #require(fields[.title])
            let trailing = try #require(fields[.trailing])
            #expect(!title.truncated && !trailing.truncated)
            #expect(fields[.detail]?.truncated == true)
            #expect((trailing.frame.minY >= title.frame.maxY) == (width == 200))
        }
    }

    @MainActor @Test(arguments: [Theme.GroupSurface.plain, .card], [false, true])
    func plotStartsAtLeastSixteenPointsBelowTheHeader(style: Theme.GroupSurface, withLegend: Bool) throws {
        let legend = ChartLegend(items: [.init(name: "Series", slot: 0) { _ in Text("42") }])
        var headerBottom: CGFloat?
        var plotTop: CGFloat?
        let frame = ChartFrame(
            style: style, title: "History", value: withLegend ? Text("42") : nil, detail: withLegend ? Text("Latest") : nil,
            legend: withLegend ? legend : nil, height: 32
        ) {
            GeometryReader { geometry in
                let _ = plotTop = geometry.frame(in: .named("frame")).minY
                Color.red
            }
        }
        .frame(width: 240)
        .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
            GeometryReader { geometry in
                let _ =
                    headerBottom = layouts.compactMap { text in
                        text.layout.first.map { geometry[text.origin].y + $0.typographicBounds.rect.maxY }
                    }.max()
                Color.clear
            }
        }
        .coordinateSpace(.named("frame"))
        _ = try #require(ImageRenderer(content: frame).cgImage)
        let gap = try #require(plotTop) - #require(headerBottom)
        #expect(gap >= 16)
    }

    @MainActor @Test func emptySlotsKeepTheirLoadedHeightAndClipThePlot() throws {
        let legend = ChartLegend(items: [.init(name: "Series", slot: 0) { _ in Text("42") }])
        let states: [ChartFrameState] = [.loading, .empty("Empty"), .failed("Failed"), .loaded]
        func image(_ view: some View) throws -> CGImage {
            try #require(ImageRenderer(content: view.frame(width: 240)).cgImage)
        }
        for detailOnly in [false, true] {
            var heights: [Int] = []
            for state in states {
                let loaded = if case .loaded = state { true } else { false }
                let value: Text? = loaded ? Text("42") : nil
                let entries = loaded ? legend : ChartLegend(items: [])
                let frame =
                    if detailOnly {
                        ChartFrame(title: "History", detail: value, legend: entries, state: state, height: 24) { Color.red.frame(height: 400) }
                    } else {
                        ChartFrame(title: "History", value: value, legend: entries, state: state, height: 24) { Color.red.frame(height: 400) }
                    }
                let rendered = try image(frame)
                heights.append(rendered.height)
                if loaded {
                    let pixels = NSBitmapImageRep(cgImage: rendered)
                    let plotRows = (0..<rendered.height).filter { y in
                        guard let color = pixels.colorAt(x: 220, y: y) else { return false }
                        return color.redComponent > 0.9 && color.alphaComponent > 0.9
                    }
                    #expect(plotRows.count == 24)
                }
            }
            #expect(Set(heights).count == 1)
            let noValue = ChartFrame(title: "History", legend: legend, height: 24) { Color.red }
            #expect(try image(noValue).height < heights[0])
        }
    }

    @MainActor @Test func localizedFrameLabelsMatchCallerProvidedText() throws {
        let key: LocalizedStringKey = "Field"
        func pixels(_ frame: some View) throws -> Data {
            let image = try #require(ImageRenderer(content: frame.frame(width: 240)).cgImage)
            return try #require(image.dataProvider?.data as Data?)
        }
        let text = ChartFrame(title: Text(key), value: Text(key), detail: Text(key), trailing: Text(key)) { Color.clear }
        let keys = ChartFrame(title: key, value: key, detail: key, trailing: key) { Color.clear }
        let mixed = ChartFrame(title: Text(key), value: key, detail: key, trailing: key) { Color.clear }
        #expect(try pixels(keys) == pixels(text))
        #expect(try pixels(mixed) == pixels(text))
        #expect(try pixels(ChartFrame(title: key, trailing: key) { Color.clear }) == pixels(ChartFrame(title: key, trailing: Text(key)) { Color.clear }))
    }

    @Test func legendUsesOnlyCurrentItemsAndAvailableOverflowMeasurements() {
        let widths: [CGFloat] = [30, 40, 20]
        #expect(ChartLegend.visibleCount(items: widths, overflow: [19], limit: 1, available: 100, spacing: 5) == 1)
        #expect(ChartLegend.visibleCount(items: widths, overflow: [], limit: 0, available: 100, spacing: 5) == 0)
        #expect(ChartLegend.visibleCount(items: widths, overflow: [19, 18], limit: 3, available: 97, spacing: 5) == 1)
    }

    @MainActor @Test func legendFitsTheLongestPrefixAndReadsEachSeriesOncePerMoment() throws {
        let widths: [CGFloat] = [30, 40, 20]
        let overflow: [CGFloat] = [19, 18, 17]
        let limits: [CGFloat] = [10, 52, 53, 96, 97, 99, 100]
        #expect(
            limits.map { ChartLegend.visibleCount(items: widths, overflow: overflow, limit: widths.count, available: $0, spacing: 5) } == [0, 0, 1, 1, 2, 2, 3])

        var reads: [Date?: [Int]] = [:]
        let legend = ChartLegend(
            items: (0..<16).map { index in
                .init(name: Text(index, format: .number), slot: index) { moment in
                    reads[moment, default: []].append(index)
                    return Text(verbatim: "123")
                }
            })
        for (index, width) in [65, 200, 1000].enumerated() {
            let moment = date(Double(index))
            let content = legend.environment(\.chartHover, .constant(ChartHover(date: moment))).frame(width: CGFloat(width))
            _ = try #require(ImageRenderer(content: content).cgImage)
            #expect(reads[moment] == Array(0..<16))
        }
    }
}
