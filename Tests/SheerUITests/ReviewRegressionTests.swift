import Accessibility
import AppKit
import SwiftUI
import Synchronization
import Testing

@testable import SheerUI

@MainActor
struct ReviewRegressionTests {
    @Test(arguments: [(0, nil, 0), (10, nil, 10), (12, nil, 10), (4, 2, 2), (2, -1, 0)] as [(Int, Int?, Int)])
    func rankedBarsRevealOnlyHiddenRows(count: Int, limit: Int?, initiallyVisible: Int) throws {
        let rows = (0..<count).map { index in
            RankedBars.Row(name: Text(verbatim: "Row [\(index)]"), value: Text(verbatim: "\(index)"), fraction: 0.5, slot: index)
        }
        let bars = limit.map { RankedBars(rows: rows, limit: $0) } ?? RankedBars(rows: rows)
        let host = NSHostingView(rootView: bars.environment(\.locale, Locale(identifier: "en_US")).environment(\.accessibilityEnabled, true))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { singleChart(in: host) != nil })
        let chart = try #require(singleChart(in: host))
        let descriptor = try #require((chart as? any AXChart)?.accessibilityChartDescriptor)
        #expect(descriptor.series.flatMap(\.dataPoints).map { $0.xValue.__category } == rows.indices.map { "Row [\($0)]" })
        let height = host.fittingSize.height
        let hidden = count - initiallyVisible
        func action(_ title: String) -> NSAccessibilityCustomAction? {
            singleChart(in: host)?.accessibilityCustomActions?()?.first { $0.name == title }
        }
        func spoken(_ count: Int) -> String {
            count == 0 ? "No data" : (0..<count).map { "Row [\($0)]: \($0)" }.joined(separator: "\n")
        }
        #expect(chart.accessibilityLabel?() == spoken(initiallyVisible))
        if hidden > 0 {
            let title = "Show \(hidden) more"
            let show = try #require(action(title))
            #expect(show.handler?() == true)
            try #require(layoutUntil(host) { action("Collapse") != nil })
            #expect(singleChart(in: host)?.accessibilityLabel?() == spoken(count))
            #expect(host.fittingSize.height - height >= CGFloat(hidden) * 28)
            #expect(action("Collapse")?.handler?() == true)
            #expect(layoutUntil(host) { host.fittingSize.height == height && action(title) != nil })
            #expect(singleChart(in: host)?.accessibilityLabel?() == spoken(initiallyVisible))
        } else {
            #expect(chart.accessibilityCustomActions?()?.isEmpty != false)
            #expect(height >= CGFloat(initiallyVisible) * 28)
        }
    }

    @Test func raincloudExposesRowSummariesAndSkipsVisualAxisLabels() throws {
        let chart = Raincloud(rows: [.init(name: "Samples", slot: 3, samples: [0, 10, 20])]) { "Reading \($0)" }
        let host = NSHostingView(rootView: chart.environment(\.accessibilityEnabled, true))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(
            layoutUntil(host) {
                accessibilityElement(in: host) {
                    $0.accessibilityLabel?()?.contains("Samples\np50 Reading 10.0") == true
                        && $0.accessibilityHelp?() == nil
                } != nil
            })
        #expect(
            accessibilityElement(in: host) {
                let value: String? = $0.accessibilityValue?()
                return $0.accessibilityLabel?()?.hasPrefix("Reading ") == true || value?.hasPrefix("Reading ") == true
            } == nil)
    }

    @Test func chartCanvasExposesSampleSummaryAndDescriptor() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let end = start.addingTimeInterval(5)
        let series = [
            ChartSeries(name: "Series A", slot: 0, points: [(start, 7), (end, 3)]),
            ChartSeries(name: "Series B", slot: 1, points: [(start, 2), (end, 9)])
        ]
        func chart(hiding hidden: Set<Int>) -> some View {
            SampleChart(series: series, references: [.init(value: 11, name: "Ceiling")]) { "Value \(Int($0))" }
                .forecast(to: 12, name: "Forecast")
                .environment(\.chartHiddenSeries, hidden)
                .environment(\.locale, Locale(identifier: "en_US"))
                .environment(\.accessibilityEnabled, true)
        }
        let host = NSHostingView(rootView: chart(hiding: []))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        func canvas() -> AnyObject? {
            singleChart(in: host)
        }
        let summaryA = "Series A\nLatest Value 3, peak Value 7"
        let summaryB = "Series B\nLatest Value 9, peak Value 9"
        try #require(layoutUntil(host) { canvas()?.accessibilityLabel?() == "\(summaryA)\n\(summaryB)" })
        let descriptor = try #require((canvas() as? any AXChart)?.accessibilityChartDescriptor)
        #expect(descriptor.series.map(\.name) == ["Series A", "Series B", "Forecast", "Ceiling"])
        #expect(descriptor.series.first { $0.name == "Forecast" }?.dataPoints.last?.yValue?.__number == 15)
        #expect(descriptor.series.last?.dataPoints.compactMap { $0.yValue?.__number } == [11, 11])

        host.rootView = chart(hiding: [0])
        try #require(layoutUntil(host) { canvas()?.accessibilityLabel?() == "\(summaryB)" })
        let updated = try #require((canvas() as? any AXChart)?.accessibilityChartDescriptor)
        #expect(updated.series.map(\.name) == ["Series B", "Forecast", "Ceiling"])
        #expect(updated.series.first { $0.name == "Forecast" }?.dataPoints.last?.yValue?.__number == 12)
    }

    @Test func chartMarkerReadsItsDateAndVisualTicksStayHidden() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let date = start.addingTimeInterval(1500)
        let locale = Locale(identifier: "en_US")
        let chart = SampleChart(series: [], mode: .line, domain: start...start.addingTimeInterval(3600), markers: [.init(date: date, name: "Event")]) {
            _ in "Axis value"
        }
        let host = NSHostingView(rootView: chart.environment(\.locale, locale).environment(\.timeZone, .gmt).environment(\.accessibilityEnabled, true))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { singleChart(in: host) != nil })
        let descriptor = try #require((singleChart(in: host) as? any AXChart)?.accessibilityChartDescriptor)
        let mark = try #require(descriptor.series.flatMap(\.dataPoints).first { $0.label == "Event" })
        #expect(mark.xValue.__number == date.timeIntervalSinceReferenceDate)
        let axis = try #require(descriptor.xAxis as? AXNumericDataAxisDescriptor)
        let expected = date.formatted(Date.FormatStyle(locale: locale, timeZone: .gmt).year().month().day().hour().minute().second())
        #expect(axis.valueDescriptionProvider(mark.xValue.__number) == expected)
        #expect(accessibilityElement(in: host) { $0.accessibilityRole?() == .staticText } == nil)
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func stateStripHoverDisplaysTheResolvedSpanGapAndMark(direction: LayoutDirection) throws {
        let start = Date(timeIntervalSinceReferenceDate: 50520)
        let middle = start.addingTimeInterval(4380)
        let end = middle.addingTimeInterval(4380)
        let mark = StateStrip.Mark(date: middle.addingTimeInterval(2190), label: Text(verbatim: "Inspection"))
        let row = StateStrip.Row(name: "", spans: [.init(start: start.addingTimeInterval(-4380), end: middle, state: .running)], marks: [mark])
        let locale = Locale(identifier: "en_GB")
        let strip = StateStrip(rows: [row], domain: start...end)
            .frame(width: 400, height: 120, alignment: .top)
        let band = StateStrip.Band(row, in: start...end)
        let scale = RowTimeScale(domain: start...end, width: 336)
        let interval = Date.IntervalFormatStyle(locale: locale, timeZone: .gmt).hour().minute()
        let duration = Duration.seconds(4380).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
        let time = mark.date.formatted(Date.FormatStyle(locale: locale, timeZone: .gmt).hour().minute().second())
        try checkTimeHover(
            strip, direction: direction, locale: locale, width: scale.width, y: 12,
            readings: [
                (scale.width * 0.25, "Running\n\((start..<middle).formatted(interval)) (\(duration))"),
                (scale.width * 0.90, "Not recorded\n\((middle..<end).formatted(interval)) (\(duration))"),
                (scale.width * 0.75, "Inspection\n\(time)")
            ]
        ) { band.tooltip(at: $0, scale: scale, timeZone: .gmt) }
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft], [false, true])
    func timelineLaneHoverPrioritizesMarksWithinFourPoints(direction: LayoutDirection, grouped: Bool) throws {
        let start = Date(timeIntervalSinceReferenceDate: 50520)
        func date(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
        let locale = Locale(identifier: "en_GB")
        let clock = Date.FormatStyle(locale: locale, timeZone: .gmt).hour().minute().second()
        let lane = TimelineLane(
            samples: [.init(date: start, value: 3), .init(date: date(200), value: nil)], domain: start...date(400), scale: 0...5,
            marks: [
                .init(date: date(100), tone: \.warning, label: "Earlier mark"),
                .init(date: date(100), tone: \.ok, label: Text(verbatim: "Inspection"))
            ]
        ) { "\($0) MB" }
        let plot = Group {
            if grouped {
                TimelineLaneGroup(spacing: 4) {
                    TimelineLane(samples: [], domain: start...date(400), scale: 0...5) { $0.formatted() }
                    lane
                }
            } else {
                lane
            }
        }
        .frame(width: 400, height: 120, alignment: .top)
        let scale = RowTimeScale(domain: start...date(400), width: 400)
        try checkTimeHover(
            plot, direction: direction, locale: locale, width: scale.width, y: grouped ? 25 : 7,
            readings: [
                (104, "Inspection\n\(clock.format(date(100)))"),
                (105, "\(clock.format(date(105)))\n3.0 MB"),
                (200, "\(clock.format(date(200)))\nNot running")
            ]
        ) { lane.tooltip(at: CGPoint(x: $0, y: 7), time: scale, timeZone: .gmt) }
    }

    @Test(arguments: [false, true])
    func hoveringThePeakDotShowsItsExactTimeAndValue(staleHover: Bool) throws {
        func date(_ seconds: Int) -> Date { Date(timeIntervalSinceReferenceDate: Double(seconds)) }
        let dates = [0, 500, 501, 502, 1000].map(date)
        let chart = SampleChart(
            series: [.init(name: "Measured", slot: 0, points: Array(zip(dates, [1.0, 9, 2, 3, 1])))],
            mode: .line, height: 120, peak: true
        ) { "\(Int($0)) GB" }
        let pointer = ChartPointerLocation()
        let hover = HoverModel()
        let moment = Binding {
            hover.moment
        } set: { value in
            if staleHover, let source = value.source {
                hover.moment = ChartHover(date: date(501), source: source)
            } else {
                hover.moment = value
            }
        }
        let content = chart.environment(\.chartHover, moment).environment(pointer)
        let host = NSHostingView(rootView: content)
        let window = try hoverWindow(hosting: host, size: CGSize(width: 300, height: 120))
        defer { window.close() }
        let drawing = try #require(chart.presentation.readings(hidden: []).drawing)
        let peak = try #require(drawing.peaks.first)
        let x = drawing.scale.x(date(501))
        pointer.point = CGPoint(x: x, y: peak.center.y)
        func tooltip(in view: NSView) -> SampleChartTooltip? {
            if let anchor = view as? ChartTooltip<SampleChartTooltip>.Anchor { return anchor.card?.view.content }
            return view.subviews.lazy.compactMap { tooltip(in: $0) }.first
        }
        try #require(layoutUntil(host) { hover.moment.date == date(staleHover ? 501 : 500) && tooltip(in: host)?.peak != nil })
        let card = try #require(tooltip(in: host))
        let row = try #require(card.peak)
        #expect(card.date == date(500) && card.format(row.point.value) == "9 GB")
        pointer.point = CGPoint(x: x, y: peak.center.y + 10)
        #expect(layoutUntil(host) { hover.moment.date == date(501) && tooltip(in: host)?.peak == nil })
    }

    @Test func groupedTimelineLanesMountOneRegionAndOnlyReadThePointedLane() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let domain = start...start.addingTimeInterval(400)
        var readings: Set<Int> = []
        var moment: Binding<ChartHover>?
        let lanes = TimelineLaneGroup(spacing: 4) {
            ForEach(0..<200, id: \.self) { index in
                TimelineLane(samples: [.init(date: start, value: Double(index))], domain: domain, scale: 0...200) { value in
                    readings.insert(index)
                    return value.formatted()
                }
            }
        }
        .frame(width: 400, height: 120, alignment: .top)
        .clipped()
        .background {
            ChartHoverReader { hover in
                let _ = moment = hover
                Color.clear
            }
        }
        .chartHoverScope()
        let pointer = ChartPointerLocation()
        let host = NSHostingView(rootView: lanes.environment(pointer))
        let window = try hoverWindow(hosting: host, size: CGSize(width: 400, height: 120))
        defer { window.close() }
        try #require(layoutUntil(host) { moment != nil })
        #expect(pointerRegionCount(in: host) == 1)
        for index in [0, 3, 1] {
            readings.removeAll()
            let x = CGFloat(25 + index)
            pointer.point = CGPoint(x: x, y: CGFloat(7 + 18 * index))
            try #require(
                layoutUntil(host) {
                    guard let date = moment?.wrappedValue.date else { return false }
                    return abs(date.timeIntervalSince(start) - x) < 1e-9 && !readings.isEmpty
                })
            #expect(readings == [index])
        }
    }

    private func hoverWindow(hosting host: NSView, size: CGSize) throws -> NSWindow {
        let window = hostingWindow()
        window.ignoresMouseEvents = true
        window.contentView = host
        window.setContentSize(size)
        try #require(layoutUntil(host) { pointerRegionCount(in: host) > 0 })
        return window
    }

    private func pointerRegionCount(in view: NSView) -> Int {
        if view is ChartPointerView { return 1 }
        return view.subviews.reduce(0) { $0 + pointerRegionCount(in: $1) }
    }

    private func checkTimeHover(
        _ plot: some View, direction: LayoutDirection, locale: Locale, width: CGFloat, y: CGFloat, readings: [(CGFloat, String)], tooltip: (CGFloat) -> Text?
    ) throws {
        let pointer = ChartPointerLocation()
        var environment = EnvironmentValues()
        environment.locale = locale
        environment.timeZone = .gmt
        let host = NSHostingView(
            rootView: plot.environment(pointer).environment(\.layoutDirection, direction).environment(\.locale, locale).environment(\.timeZone, .gmt))
        let window = try hoverWindow(hosting: host, size: CGSize(width: 400, height: 120))
        defer { window.close() }

        func anchor(in view: NSView) -> ChartTooltip<Text>.Anchor? {
            if let anchor = view as? ChartTooltip<Text>.Anchor { return anchor }
            return view.subviews.lazy.compactMap { anchor(in: $0) }.first
        }
        for (leading, expected) in readings {
            #expect(tooltip(leading)?._resolveText(in: environment) == expected)
            pointer.point = CGPoint(x: direction == .leftToRight ? leading : width - leading, y: y)
            #expect(
                layoutUntil(host) {
                    guard let card = anchor(in: host)?.card, host.subviews.contains(where: { $0 is NSHostingView<AnyView> && !$0.frame.isEmpty }) else {
                        return false
                    }
                    return card.view.content._resolveText(in: card.environment) == expected
                }, Comment(rawValue: expected))
        }
    }

    @Test func timelineLaneAnnouncesEachVisibleRunAndItsPeak() {
        func date(_ minute: Int) -> Date { Date(timeIntervalSinceReferenceDate: Double(minute * 60)) }
        let domain = date(842)...date(1050)
        let samples: [TimelineLane.Sample] = [
            .init(date: date(950), value: 738.9), .init(date: date(840), value: 10),
            .init(date: date(1010), value: nil), .init(date: date(1020), value: 17)
        ]
        let clock = Date.FormatStyle(locale: Locale(identifier: "en_US"), timeZone: .gmt).hour().minute()
        let expected =
            "Running \(clock.format(date(842))) to \(clock.format(date(1010))), peak 738.9 MB\nRunning \(clock.format(date(1020))) to \(clock.format(date(1050))), peak 17.0 MB"
        for (input, summary) in [(samples, expected), ([], "Not running")] {
            let lane = TimelineLane(samples: input, domain: domain, scale: 0...800) { "\($0) MB" }
            #expect(
                chartContains(lane.environment(\.timeZone, .gmt)) {
                    let points = ($0 as? any AXChart)?.accessibilityChartDescriptor?.series.first?.dataPoints ?? []
                    let labels = points.filter { $0.yValue != nil }.compactMap(\.label)
                    let reading = input.isEmpty ? "Not running" : "Maximum 738.9 MB"
                    return $0.accessibilityLabel?() == reading && (labels.isEmpty ? "Not running" : labels.joined(separator: "\n")) == summary
                })
        }
        let translated = TimelineLane(samples: samples, domain: domain, scale: 0...800) { "\($0) MB" }
            .environment(\.locale, Locale(identifier: "zh-Hant"))
        #expect(
            chartContains(translated) {
                ($0 as? any AXChart)?.accessibilityChartDescriptor?.series.first?.dataPoints.first?.label?.contains("峰值738.9 MB") == true
            })
    }

    @Test func stateStripLegendShowsTotalsForVisibleRowsInTheViewLocale() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let end = start.addingTimeInterval(3600)
        let row = StateStrip.Row(name: "A", spans: [.init(start: start, end: start.addingTimeInterval(1800), state: .running)])
        let stopped = StateStrip.Row(name: "B", spans: [.init(start: start, end: end, state: .stopped)])
        let locale = Locale(identifier: "zh-Hant")
        let strip = StateStrip(rows: [stopped, row, row], domain: start...end)
            .environment(\.chartHiddenSeries, [0])
            .environment(\.locale, locale)
            .environment(\.accessibilityEnabled, true)
        let host = NSHostingView(rootView: strip)
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        let hour = Duration.seconds(3600).formatted(.units(allowed: [.hours], width: .abbreviated).locale(locale))
        for title in ["執行中", "未記錄"] {
            #expect(
                layoutUntil(host) {
                    accessibilityElement(in: host) {
                        guard let label = $0.accessibilityLabel?() else { return false }
                        return label.contains(title) && label.contains(hour)
                    } != nil
                })
        }
    }

    @Test func stateStripNamesTheRowAndAnnouncesTheVisibleInterval() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let end = start.addingTimeInterval(90)
        let visible = start.addingTimeInterval(30)..<end
        let row = StateStrip.Row(
            name: "History", spans: [.init(start: start, end: end, state: .running)],
            marks: [.init(date: start.addingTimeInterval(45), label: "Inspection")])
        let strip = StateStrip(rows: [row], domain: visible.lowerBound...visible.upperBound)
        let locale = Locale(identifier: "en_US")
        let interval = visible.formatted(.interval.year().month().day().hour().minute().second().locale(locale))
        let duration = Duration.seconds(60).formatted(.units(allowed: [.days, .hours, .minutes, .seconds]).locale(locale))
        #expect(
            chartContains(strip) {
                guard let series = ($0 as? any AXChart)?.accessibilityChartDescriptor?.series.first else { return false }
                return series.name == "History" && series.dataPoints.first?.label == "Running\n\(interval) (\(duration))"
                    && series.dataPoints.first?.xValue.__number == 30 && series.dataPoints.first?.yValue?.__number == 60
            })
        #expect(chartContains(strip) { ($0 as? any AXChart)?.accessibilityChartDescriptor?.series.first?.dataPoints.last?.label == "Inspection" })
    }

    @Test func timelineLaneAnnouncesMarksAndDatesAcrossMidnight() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let end = start.addingTimeInterval(2 * 86400)
        let mark = start.addingTimeInterval(86401)
        let locale = Locale(identifier: "en_US")
        let clock = Date.FormatStyle(locale: locale, timeZone: .gmt).year().month().day().hour().minute()
        for samples: [TimelineLane.Sample] in [[], [.init(date: start, value: 1)]] {
            let lane = TimelineLane(
                samples: samples, domain: start...end, scale: 0...1, marks: [.init(date: mark, tone: \.ok, label: Text(verbatim: "Inspection"))]
            ) { _ in "1" }
            let run = samples.isEmpty ? "Not running" : "Running \(clock.format(start)) to \(clock.format(end)), peak 1"
            #expect(
                chartContains(lane.environment(\.timeZone, .gmt)) {
                    guard let descriptor = ($0 as? any AXChart)?.accessibilityChartDescriptor,
                        let event = descriptor.series.last?.dataPoints.first, let axis = descriptor.xAxis as? AXNumericDataAxisDescriptor
                    else { return false }
                    let activity = descriptor.series.first { $0.name == "Value" }?.dataPoints.first?.label ?? "Not running"
                    return activity == run && event.label == "Inspection" && event.xValue.__number == mark.timeIntervalSinceReferenceDate
                        && axis.valueDescriptionProvider(event.xValue.__number) == clock.second().format(mark)
                })
        }
    }

    @Test func brushScopeReleasesDeliveredSelections() throws {
        let range = Date(timeIntervalSinceReferenceDate: 1)...Date(timeIntervalSinceReferenceDate: 2)
        var selection: Binding<ClosedRange<Date>?>?
        var dismiss: (() -> Void)?
        var received: [ClosedRange<Date>] = []
        let view = BrushProbe { selection = $0 }.chartBrushScope { range in
            #expect(selection?.wrappedValue == range)
            received.append(range)
            if let dismiss {
                dismiss()
                #expect(selection?.wrappedValue == nil)
            }
        }
        let host = NSHostingView(rootView: AnyView(view))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { selection != nil })
        let binding = try #require(selection)
        for _ in 0..<2 {
            binding.wrappedValue = range
            #expect(binding.wrappedValue == nil)
        }
        dismiss = {
            host.rootView = AnyView(EmptyView())
            host._renderForTest(interval: 0)
        }
        binding.wrappedValue = range
        #expect(binding.wrappedValue == nil && received == [range, range, range])
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, -1, 0, .greatestFiniteMagnitude])
    func chartFormCapacityAnnouncesItsDrawnFraction(total: Double) throws {
        let parts = ["A", "B"].map { CapacityPart(name: Text(verbatim: $0), slot: 7, value: .greatestFiniteMagnitude) }
        for (hidden, percent) in [(Set<Int>(), "100%"), ([0], "50%")] {
            let bar = CapacityBar(parts: parts, total: total).environment(\.chartHiddenSeries, hidden).frame(width: 101)
            let image = try #require(ImageRenderer(content: bar).cgImage)
            let pixels = NSBitmapImageRep(cgImage: image)
            #expect(pixels.colorAt(x: 25, y: 3)?.alphaComponent ?? 0 > 0.95)
            #expect((pixels.colorAt(x: 75, y: 3)?.alphaComponent ?? 0 > 0.95) == hidden.isEmpty)
            #expect(
                chartContains(bar) {
                    return $0.accessibilityLabel?()?.components(separatedBy: "\n").first == percent
                })
        }
    }

    @Test func waffleAnnouncesOnePlotSummaryAndIncludesEachLedgerRowInItsDescriptor() throws {
        let parts = [CapacityPart(name: "First", slot: 0, value: 75), CapacityPart(name: "Second", slot: 1, value: 25)]
        let chart = Waffle(parts: parts, total: 100) { String(Int($0)) }
        let host = NSHostingView(rootView: chart.frame(width: 344).environment(\.locale, Locale(identifier: "en_US")).environment(\.accessibilityEnabled, true))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { singleChart(in: host) != nil })
        let plot = try #require(singleChart(in: host))
        let summary: String? = plot.accessibilityLabel?()
        #expect(plot.accessibilityRole?() == .image)
        #expect(summary == "First: 75\nSecond: 25")
        let children = plot.accessibilityChildren?() ?? []
        #expect(children.isEmpty)
        #expect(singleChart(in: host) != nil)
        let points = try #require((plot as? any AXChart)?.accessibilityChartDescriptor?.series.first?.dataPoints)
        #expect(points.map { $0.xValue.__category } == ["First", "Second"])
        #expect(points.compactMap { $0.yValue?.__number } == [75, 25])
    }

    @Test(arguments: [[], [0.0, 0], [.nan, -.infinity]] as [[Double]])
    func chartFormEmptyWaffleHasAnAccessibleLabel(values: [Double]) {
        let parts = values.map { CapacityPart(name: "Part", slot: 0, value: $0) }
        let waffle = Waffle(parts: parts, total: 100) { $0.formatted() }
        #expect(chartContains(waffle) { $0.accessibilityLabel?() == "No data" })
    }

    @Test func dotTimelineActivatesEveryEventAtBothOverflowAndExpandedWidths() throws {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let items = (0..<6).map {
            DotTimeline<Int>.Item(date: date.addingTimeInterval(Double($0)), hue: .tone(\.ok), name: Text(verbatim: "Item \($0)"), id: $0)
        }
        var selected: [Int] = []
        let dots = DotTimeline(lanes: [.init(name: "Lane", items: items)], domain: date...date.addingTimeInterval(100)) { selected.append($0) }
        for width in [164.0, 944.0] {
            let host = NSHostingView(rootView: dots.frame(width: width).environment(\.accessibilityEnabled, true))
            let window = hostingWindow()
            defer { window.close() }
            window.contentView = host
            window.orderBack(nil)
            try #require(layoutUntil(host) { singleChart(in: host) != nil })
            for index in items.indices {
                let chart = try #require(singleChart(in: host))
                if index > 0 { #expect(chart.accessibilityPerformIncrement?() == true) }
                try #require(layoutUntil(host) { (singleChart(in: host)?.accessibilityValue?() as String?)?.contains("Item \(index)") == true })
                #expect(singleChart(in: host)?.accessibilityPerformPress?() == true)
            }
            #expect(selected.suffix(items.count) == Array(items.indices))
        }
    }

    @Test func swimlaneDescriptorUsesTheOriginalInterval() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let end = start.addingTimeInterval(90)
        let lane = SwimlaneTimeline.Lane(name: "History", slot: 0, spans: [(start, end)])
        let swim = SwimlaneTimeline(lanes: [lane], domain: start.addingTimeInterval(40)...end)
        let locale = Locale(identifier: "en_US")
        let interval = (start..<end).formatted(.interval.year().month().day().hour().minute().second().locale(locale))
        let duration = Duration.seconds(90).formatted(.units(allowed: [.days, .hours, .minutes, .seconds]).locale(locale))
        #expect(
            chartContains(swim) {
                ($0 as? any AXChart)?.accessibilityChartDescriptor?.series.first?.dataPoints.first?.label == "History\n\(interval) (\(duration))"
            })
    }

    @Test func swimlaneDescriptorIncludesSubsecondDurations() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let end = start.addingTimeInterval(0.125)
        let span = SwimlaneTimeline.Lane(name: "Span", slot: 0, spans: [(start, end)])
        let chart = SwimlaneTimeline(lanes: [span], domain: start...start.addingTimeInterval(100))
        #expect(chartContains(chart) { ($0 as? any AXChart)?.accessibilityChartDescriptor?.series.first?.dataPoints.first?.label?.contains("125 ms") == true })
    }

    @Test(arguments: [false, true])
    func chartFormHorizonSpeaksTheLatestAndPeakWithoutDependingOnHover(hovered: Bool) {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let domain = start...start.addingTimeInterval(30)
        let values: [Double?] = [2, 8, -3, nil, 100]
        let row = HorizonRows.Row(name: "Level", slot: 4, points: values.enumerated().map { (start.addingTimeInterval(Double($0.offset * 10)), $0.element) })
        let chart = HorizonRows(rows: [row], domain: domain) { "\(Int($0)) units" }
            .environment(\.chartHover, .constant(.init(date: hovered ? start : nil)))
        #expect(
            chartContains(chart) {
                let label = $0.accessibilityLabel?()
                let points = ($0 as? any AXChart)?.accessibilityChartDescriptor?.series.first?.dataPoints
                return label?.contains("Level\nLatest -3 units, peak 8 units") == true && points?.first?.yValue?.__number == 2
            })
    }

    @Test func horizonCaptionDescribesTheVisibleScaleWithTheCallerFormatter() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let rows = [-55.6, 20].map { HorizonRows.Row(name: "Row", slot: 1, points: [(start, $0)]) }
        let chart = HorizonRows(rows: rows, domain: start...start.addingTimeInterval(60)) { "\($0) MB" }
        for (hidden, expected) in [(Set<Int>(), "Each band is 1/3 of 55.6 MB"), ([0], "Each band is 1/3 of 20.0 MB")] {
            #expect(
                chartContains(chart.environment(\.chartHiddenSeries, hidden)) {
                    let label = $0.accessibilityLabel?()
                    return label?.contains(expected) == true
                })
        }
    }

    @Test(arguments: [(676_276_906.666667, "676,000,000"), (0.00123456, "0.00123"), (0, "0")])
    func horizonCaptionRoundsTheDefaultScale(peak: Double, formatted: String) {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let row = HorizonRows.Row(name: "Row", slot: 0, points: [(start, peak)])
        let chart = HorizonRows(rows: [row], domain: start...start.addingTimeInterval(60))
        #expect(
            chartContains(chart) {
                let label = $0.accessibilityLabel?()
                return label?.contains("Each band is 1/3 of \(formatted)") == true
            })
    }

    @Test func sparkbarSelectionUsesTheAccessibleBucketWithItsTimeAndSlotCounts() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var selected: Int?
        let chart = Sparkbar(counts: [2, 7], slots: [[], [2, 0, 4]], domain: start...start.addingTimeInterval(120)) { selected = $0 }
        let host = NSHostingView(rootView: chart.frame(width: 320).environment(\.locale, Locale(identifier: "en_US")).environment(\.accessibilityEnabled, true))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        let interval = (start.addingTimeInterval(60)..<start.addingTimeInterval(120)).formatted(
            .interval.year().month().day().hour().minute().second().locale(Locale(identifier: "en_US")))
        let value = "\(interval)\nBucket 2: 7\nSlot 1: 2\nSlot 2: 0\nSlot 3: 4\nOther: 1"
        try #require(layoutUntil(host) { singleChart(in: host) != nil })
        #expect(singleChart(in: host)?.accessibilityPerformIncrement?() == true)
        try #require(layoutUntil(host) { (singleChart(in: host)?.accessibilityValue?() as String?) == value })
        #expect(singleChart(in: host)?.accessibilityLabel?() == "Latest 7, peak 7")
        #expect(selected == nil)
        #expect(singleChart(in: host)?.accessibilityPerformPress?() == true)
        #expect(selected == 1)
        #expect(singleChart(in: host)?.accessibilityPerformDecrement?() == true)
        try #require(layoutUntil(host) { (singleChart(in: host)?.accessibilityValue?() as String?)?.contains("Bucket 1: 2") == true })
        #expect(singleChart(in: host)?.accessibilityPerformPress?() == true)
        #expect(selected == 0)
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func sparkbarClicksFollowTheDirectionOfTheTimeAxis(direction: LayoutDirection) throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var selected: [Int] = []
        let chart = Sparkbar(counts: [1, 2, 3], domain: start...start.addingTimeInterval(60), height: 120) { selected.append($0) }
        let host = NSHostingView(rootView: chart.environment(\.layoutDirection, direction))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.setContentSize(NSSize(width: 330, height: 120))
        window.orderBack(nil)
        window.displayIfNeeded()
        for x in [30, 150, 290] {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(
                    NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: x, y: 80), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                window.sendEvent(event)
            }
        }
        #expect(selected == (direction == .leftToRight ? [0, 1, 2] : [2, 1, 0]))
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func timePlotsCommitTheBrushOnRelease(direction: LayoutDirection) throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let domain = start...start.addingTimeInterval(100)
        var buckets: [Int] = []
        let charts: [(String, AnyView)] = [
            ("Sparkbar", AnyView(Sparkbar(counts: [1, 2, 3], domain: domain, height: 120) { buckets.append($0) })),
            ("SampleChart", AnyView(SampleChart(series: [], mode: .line, domain: domain, height: 120) { $0.formatted() })),
            ("HorizonRows", AnyView(HorizonRows(rows: [.init(name: "A", slot: 0, points: [])], domain: domain))),
            ("SwimlaneTimeline", AnyView(SwimlaneTimeline(lanes: [.init(name: "A", slot: 0, spans: [])], domain: domain))),
            ("TimelineLane", AnyView(TimelineLane(samples: [], domain: domain, scale: 0...1) { $0.formatted() })),
            (
                "TimelineLaneGroup",
                AnyView(
                    TimelineLaneGroup {
                        ForEach(0..<3) { _ in TimelineLane(samples: [], domain: domain, scale: 0...1) { $0.formatted() } }
                    })
            ),
            ("DotTimeline", AnyView(DotTimeline<Int>(lanes: [.init(name: "A", items: [])], domain: domain) { _ in })),
            ("StateStrip", AnyView(StateStrip(rows: [.init(name: "A", spans: [])], domain: domain)))
        ]
        for (name, chart) in charts {
            var ranges: [ClosedRange<Date>] = []
            let window = hostingWindow()
            defer { window.close() }
            let host = NSHostingView(
                rootView: chart.chartBrushScope { ranges.append($0) }
                    .theme { $0.palette.ink = .black }
                    .background(.white)
                    .frame(width: 330, height: 120, alignment: .top)
                    .environment(\.layoutDirection, direction))
            window.contentView = host
            window.setContentSize(NSSize(width: 330, height: 120))
            window.orderBack(nil)
            window.displayIfNeeded()
            func event(_ type: NSEvent.EventType, x: CGFloat) throws {
                let event = try #require(
                    NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: x, y: 110), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
                window.sendEvent(event)
            }
            try event(.leftMouseDown, x: 75)
            try event(.leftMouseDragged, x: 92)
            try event(.leftMouseDragged, x: 140)
            if name == "HorizonRows" {
                let visible = layoutUntil(host) {
                    guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return false }
                    host.cacheDisplay(in: host.bounds, to: image)
                    let y = 10 * image.pixelsHigh / 120
                    let inside = image.colorAt(x: 100 * image.pixelsWide / 330, y: y)?.usingColorSpace(.deviceRGB)
                    let outside = image.colorAt(x: 150 * image.pixelsWide / 330, y: y)?.usingColorSpace(.deviceRGB)
                    return (outside?.redComponent ?? 0) - (inside?.redComponent ?? 0) > 0.04
                }
                #expect(visible)
            }
            #expect(ranges.isEmpty)
            try event(.leftMouseUp, x: 140)
            let range = try #require(ranges.first, Comment(rawValue: name))
            #expect(ranges.count == 1 && buckets.isEmpty)
            #expect((range.upperBound < start.addingTimeInterval(55)) == (direction == .leftToRight))
            if name == "Sparkbar" {
                try event(.leftMouseDown, x: 75)
                try event(.leftMouseUp, x: 75)
                #expect(buckets == [direction == .leftToRight ? 0 : 2])
                #expect(ranges.count == 1)
                buckets.removeAll()
                try event(.leftMouseDown, x: 75)
                try event(.leftMouseDragged, x: 110)
                let escape = try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
                NSApplication.shared.sendEvent(escape)
                try event(.leftMouseDragged, x: 140)
                try event(.leftMouseUp, x: 140)
                #expect(ranges.count == 1 && buckets.isEmpty)
            }
        }
    }

    @Test func customRangeCanBeCancelledAppliedAndResetToTheLastPreset() throws {
        let model = RangeModel()
        let control = TimeRangeControl(presets: [(1, "Day"), (2, "Week")], selection: Bindable(model).selection)
            .environment(\.accessibilityEnabled, true)

        let host = NSHostingView(rootView: control)
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        func press(_ label: String, in view: NSView) throws {
            try #require(layoutUntil(view) { accessibilityButton(label, in: view) != nil }, "Expected \(label)")
            #expect(accessibilityButton(label, in: view)?.accessibilityPerformPress?() == true)
        }
        func openEditor() throws -> NSWindow {
            try press("Week", in: host)
            return try #require(window.childWindows?.last { !$0.ignoresMouseEvents })
        }
        func key(_ characters: String, code: UInt16, in panel: NSWindow) throws {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: panel.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
                    keyCode: code))
            #expect(panel.performKeyEquivalent(with: event))
        }
        let cancelled = try openEditor()
        #expect(accessibilityButton("Reset", in: host) == nil)
        #expect(accessibilityButton("Day", in: host) == nil)
        try key("\u{1b}", code: 53, in: cancelled)
        #expect(model.selection == .preset(2))
        let editor = try openEditor()
        let content = try #require(editor.contentView)
        func fields(_ view: NSView) -> [NSDatePicker] {
            if let field = view as? NSDatePicker { return [field] }
            return view.subviews.flatMap { fields($0) }
        }
        let pickers = fields(content).sorted { $0.dateValue < $1.dateValue }
        #expect(pickers.count == 2)
        let earlier = try #require(pickers.first)
        let customStart = Date(timeIntervalSinceReferenceDate: 5000)
        earlier.dateValue = customStart
        earlier.sendAction(earlier.action, to: earlier.target)
        try key("\r", code: 36, in: editor)
        guard case .custom(let start, let end) = model.selection else {
            Issue.record("Expected the editor to apply a custom range")
            return
        }
        #expect(start == customStart && end <= .now)
        try press("Reset", in: host)
        #expect(model.selection == .preset(2))
        #expect(layoutUntil(host) { accessibilityButton("Week", in: host) != nil && accessibilityButton("Reset", in: host) == nil })
    }

    @Test func menuRowsReleaseArrowAndReturnKeysWhenTheEditorTakesOver() throws {
        let navigator = MenuNavigator()
        var selections = 0
        func menu(_ acceptsKeys: Bool) -> some View {
            MenuItem(Text(verbatim: "Preset")) { selections += 1 }
                .menuRowsAcceptKeys(acceptsKeys)
                .environment(\.menuNavigator, navigator)
        }
        let host = NSHostingView(rootView: menu(true))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.setContentSize(host.fittingSize)
        try #require(layoutUntil(host) { navigator.move(1) })
        try #require(navigator.highlighted != nil)

        host.rootView = menu(false)
        try #require(layoutUntil(host) { navigator.highlighted == nil })
        #expect(!navigator.move(1))
        #expect(!navigator.move(-1))
        #expect(!navigator.activate())
        #expect(selections == 0)

        host.rootView = menu(true)
        try #require(layoutUntil(host) { navigator.move(-1) })
        #expect(navigator.activate())
        #expect(selections == 1)
    }

    @Test func midnightEndLeavesTheFollowingCalendarDayUnselected() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let locale = Locale(identifier: "en_US")
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 12)))
        let yesterday = TimeRangeShortcut.yesterday.draft(now: today, calendar: calendar)
        let content = MonthCalendar(range: yesterday.start...yesterday.end) { _ in }
            .environment(\.calendar, calendar)
            .environment(\.timeZone, .gmt)
            .environment(\.locale, locale)
            .environment(\.accessibilityEnabled, true)
        let host = NSHostingView(rootView: content)
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.setContentSize(host.fittingSize)
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt).weekday(.wide).month(.wide).day()
        let previous = style.format(yesterday.start)
        let following = style.format(yesterday.end)
        try #require(layoutUntil(host) { accessibilityButton(following, in: host) != nil })
        let first = try #require(accessibilityButton(previous, in: host))
        let next = try #require(accessibilityButton(following, in: host))
        #expect(first.isAccessibilitySelected?() == true)
        #expect(next.isAccessibilitySelected?() != true)
    }

    @Test(arguments: [true, false])
    func formSheetOffersCancelOnlyWhenDismissible(_ dismissible: Bool) throws {
        var finished = 0
        let sheet = FormSheet(title: Text("Welcome"), action: Text("Done"), dismissible: dismissible, finish: { finished += 1 }) {
            Text("Body")
        }
        let host = NSHostingView(rootView: sheet.environment(\.accessibilityEnabled, true))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.setContentSize(host.fittingSize)
        let done = try #require(layoutUntil(host) { accessibilityButton("Done", in: host) != nil } ? accessibilityButton("Done", in: host) : nil)
        #expect((accessibilityButton("Cancel", in: host) != nil) == dismissible)
        #expect(done.accessibilityPerformPress?() == true)
        #expect(layoutUntil(host) { finished == 1 })
    }

    @Test func maximumDisablesLaterDaysAndTheNextMonth() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let locale = Locale(identifier: "en_US")
        func date(_ month: Int, _ day: Int, _ hour: Int = 0) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)))
        }
        var selection = try date(3, 5, 9)
        let content = MonthCalendar(selection: Binding(get: { selection }, set: { selection = $0 }), maximum: try date(3, 9, 15))
            .environment(\.calendar, calendar)
            .environment(\.timeZone, .gmt)
            .environment(\.locale, locale)
            .environment(\.accessibilityEnabled, true)
        let host = NSHostingView(rootView: content)
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.setContentSize(host.fittingSize)
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt).weekday(.wide).month(.wide).day()
        let last = style.format(try date(3, 9))
        let later = style.format(try date(3, 10))
        try #require(layoutUntil(host) { accessibilityButton(later, in: host) != nil })
        #expect(accessibilityButton(last, in: host)?.isAccessibilityEnabled?() == true)
        #expect(accessibilityButton(later, in: host)?.isAccessibilityEnabled?() == false)
        #expect(accessibilityButton("Next Month", in: host)?.isAccessibilityEnabled?() == false)
        #expect(accessibilityButton("Previous Month", in: host)?.isAccessibilityEnabled?() == true)
        let earlier = try #require(accessibilityButton(style.format(try date(3, 2)), in: host))
        #expect(earlier.accessibilityPerformPress?() == true)
        let chosen = try date(3, 2, 9)
        #expect(layoutUntil(host) { selection == chosen })
    }

    @Test func maximumAtMidnightKeepsItsDayWhenTheMonthStartsAfterMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        let zone = try #require(TimeZone(identifier: "America/Santiago"))
        calendar.timeZone = zone
        let locale = Locale(identifier: "en_US")
        func date(_ month: Int, _ day: Int, _ hour: Int = 0) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2024, month: month, day: day, hour: hour)))
        }
        func host(maximum: Date) throws -> NSHostingView<some View> {
            let content = MonthCalendar(selection: .constant(try date(9, 5, 12)), maximum: maximum)
                .environment(\.calendar, calendar)
                .environment(\.timeZone, zone)
                .environment(\.locale, locale)
                .environment(\.accessibilityEnabled, true)
            return NSHostingView(rootView: content)
        }
        let window = hostingWindow()
        defer { window.close() }
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: zone).weekday(.wide).month(.wide).day()
        let tenth = style.format(try date(9, 10))
        let inMonth = try host(maximum: try date(9, 10))
        window.contentView = inMonth
        window.setContentSize(inMonth.fittingSize)
        try #require(layoutUntil(inMonth) { accessibilityButton(tenth, in: inMonth) != nil })
        #expect(accessibilityButton(tenth, in: inMonth)?.isAccessibilityEnabled?() == true)
        let nextMonth = try host(maximum: try date(10, 1))
        window.contentView = nextMonth
        window.setContentSize(nextMonth.fittingSize)
        try #require(layoutUntil(nextMonth) { accessibilityButton("Next Month", in: nextMonth) != nil })
        #expect(accessibilityButton("Next Month", in: nextMonth)?.isAccessibilityEnabled?() == true)
    }

    @Test(arguments: [6, 20])
    func timeRangePanelOffersCalendarDaysFieldsAndPresets(presetCount: Int) throws {
        let model = RangeModel()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let locale = Locale(identifier: "en_US")
        func date(_ month: Int, _ day: Int, _ hour: Int = 0) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2020, month: month, day: day, hour: hour)))
        }
        model.selection = .custom(start: try date(10, 1, 11), end: try date(10, 2, 15))
        var dismissals = 0
        let presets = (1...presetCount).map { (id: $0, title: Text(verbatim: "\($0) h")) }
        let panel = TimeRangePanel(presets: presets, selection: Bindable(model).selection)
            .environment(\.locale, locale)
            .environment(\.calendar, calendar)
            .environment(\.timeZone, .gmt)
            .environment(\.dismissPopUp) { dismissals += 1 }
            .environment(\.accessibilityEnabled, true)
        let host = NSHostingView(rootView: panel)
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.orderBack(nil)
        func button(_ title: String) throws -> AnyObject {
            try #require(layoutUntil(host) { accessibilityButton(title, in: host) != nil }, "Expected \(title)")
            return try #require(accessibilityButton(title, in: host))
        }
        func pressDay(_ day: Date) throws {
            let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt).weekday(.wide).month(.wide).day()
            #expect(try button(style.format(day)).accessibilityPerformPress?() == true)
        }
        let presetFrame = try #require(try button("1 h").accessibilityFrame?())
        let applyFrame = try #require(try button("Apply").accessibilityFrame?())
        #expect(presetFrame.maxX < applyFrame.minX)
        if presetCount == 20 {
            func scrollView(in view: NSView) -> NSScrollView? {
                (view as? NSScrollView) ?? view.subviews.lazy.compactMap { scrollView(in: $0) }.first
            }
            let scroll = try #require(scrollView(in: host))
            let document = try #require(scroll.documentView)
            let visible = scroll.documentVisibleRect
            #expect(abs(visible.height - host.bounds.height) <= 1)
            #expect(document.bounds.height > visible.height)
            scroll.contentView.scroll(to: CGPoint(x: visible.minX, y: visible.minY + 20))
            #expect(scroll.documentVisibleRect.minY > visible.minY)
        }
        for title in ["Start", "End"] {
            let group = try #require(accessibilityElement(in: host) { $0.accessibilityLabel?() == title })
            #expect(accessibilityElement(in: group) { $0.accessibilityRole?()?.rawValue == "AXDateTimeArea" } != nil)
        }

        try pressDay(date(10, 30))
        #expect(try button("Next Month").accessibilityPerformPress?() == true)
        try pressDay(date(11, 2))
        #expect(dismissals == 0)
        #expect(try button("Apply").accessibilityPerformPress?() == true)
        #expect(try model.selection == .custom(start: date(10, 30, 11), end: date(11, 2, 15)))
        #expect(dismissals == 1)

        #expect(try button("1 h").accessibilityPerformPress?() == true)
        #expect(model.selection == .preset(1))
        #expect(try button("Yesterday").accessibilityPerformPress?() == true)
        let yesterday = TimeRangeShortcut.yesterday.draft(calendar: calendar)
        #expect(model.selection == .custom(start: yesterday.start, end: yesterday.end))
        #expect(dismissals == 3)

        let before = Date.now
        #expect(try button("Today").accessibilityPerformPress?() == true)
        guard case .custom(let start, let end) = model.selection else {
            Issue.record("Expected Today to apply a custom range")
            return
        }
        #expect((before...Date.now).contains(end))
        #expect(start == calendar.startOfDay(for: end))
        #expect(dismissals == 4)
    }

    @Test func chartFormCapacityMarksUpdateImmediatelyInsideAnAnimatedParent() throws {
        func chart(_ used: Double) -> some View {
            CapacityBar(parts: [.init(name: "Used", slot: 0, value: used)], total: 100)
                .theme { $0.palette.kinds = [.red] }
                .frame(width: 100, height: 6)
                .animation(.linear(duration: 60), value: used)
        }
        let host = NSHostingView(rootView: chart(10))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.setContentSize(NSSize(width: 100, height: 6))
        window.orderBack(nil)
        func filled() -> Bool {
            let bounds = host.bounds
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: bounds) else { return false }
            host.cacheDisplay(in: bounds, to: bitmap)
            guard let pixel = bitmap.colorAt(x: bitmap.pixelsWide * 3 / 4, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.deviceRGB) else { return false }
            return pixel.redComponent > pixel.greenComponent + 0.5
        }
        host.layoutSubtreeIfNeeded()
        #expect(!filled())
        host.rootView = chart(100)
        #expect(layoutUntil(host, condition: filled))
    }

    @Test func chartsExposeOneElementContainingAllPlottedSeries() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let end = start.addingTimeInterval(60)
        let domain = start...end
        let parts = (1...10).map { CapacityPart(name: Text(verbatim: "Part \($0)"), slot: $0, value: Double($0)) }
        let values = parts.map { Optional($0.value) }
        let format: (Double) -> String = { $0.formatted() }
        let points = [(date: start, value: Double?(2)), (date: end, value: Double?(4))]
        func check(_ chart: some View, _ expected: [[Double?]], sourceLocation: SourceLocation = #_sourceLocation) throws {
            let view = chart.frame(width: 360, height: 160)
                .environment(\.accessibilityEnabled, true)
                .environment(\.chartAccessibilityTitle, Text(verbatim: "Measured"))
            let host = NSHostingView(rootView: view)
            let window = hostingWindow()
            defer { window.close() }
            window.contentView = host
            window.orderBack(nil)
            try #require(layoutUntil(host) { singleChart(in: host) != nil }, sourceLocation: sourceLocation)
            let element = try #require(singleChart(in: host), sourceLocation: sourceLocation)
            let descriptor = try #require((element as? any AXChart)?.accessibilityChartDescriptor, sourceLocation: sourceLocation)
            #expect(
                element.accessibilityLabel?() == (descriptor.title ?? "") && !(element.accessibilityValue?() as String? ?? "").isEmpty,
                sourceLocation: sourceLocation)
            #expect(descriptor.series.map { $0.dataPoints.map { $0.yValue?.__number } } == expected, sourceLocation: sourceLocation)
        }
        try check(Waffle(parts: parts, total: 55, format: format), [values])
        try check(DonutChart(parts: parts, format: format), [values])
        try check(CapacityBar(parts: parts, total: 55), [values])
        try check(Meter(value: 0.45), [[0.45]])
        try check(ShareBar(fraction: 0.3), [[0.3]])
        try check(MenuBarLevel(caption: "Level", parts: [0.1, 0.2]), [[0.1, 0.2]])
        try check(RankedBars(rows: [.init(name: "A", value: Text("2"), fraction: 0.3, slot: 0)]), [[0.3]])
        try check(DivergingBars(rows: [.init(name: "A", left: 2, right: 4, slot: 1)], format: format), [[2], [4]])
        try check(
            Scatter(
                points: [Scatter.Point(id: 0, name: "A", slot: 1, x: 1, y: 2), .init(id: 1, name: "B", slot: 1, x: 3, y: 4)],
                x: "X", y: "Y", xFormat: format, yFormat: format), [[2, 4]])
        let samples = (0..<501).map(Double.init)
        try check(Raincloud(rows: [.init(name: "A", slot: 0, samples: samples)], format: format), [samples.map(Optional.some)])
        try check(Sparkbar(counts: [2, 4]), [[2, 4]])
        try check(Sparkbar(counts: [2, 4], slots: [[1], [1, 2]]), [[2, 4], [1, 1], [0, 2], [1, 1]])
        try check(SampleChart(series: [.init(name: "A", slot: 0, points: points)], mode: .stacked, format: format), [[2, 4]])
        try check(HorizonRows(rows: [.init(name: "A", slot: 0, points: points)], domain: domain), [[2, 4]])
        try check(TimelineLane(samples: points.map { .init(date: $0.date, value: $0.value) }, domain: domain, scale: 0...10, format: format), [[2, 4]])
        let ticks = (0..<160).map { StateStrip.Tick(date: start.addingTimeInterval(Double($0) / 4), name: "Event") }
        try check(
            StateStrip(rows: [.init(name: "History", spans: [.init(start: start, end: end, state: .running)], ticks: ticks)], domain: domain),
            [[60] + Array(repeating: nil, count: ticks.count)])
        try check(
            SwimlaneTimeline(lanes: [.init(name: "A", slot: 0, spans: [(start, end)], dots: [.init(date: end, tone: \.ok, name: "Event")])], domain: domain),
            [[60, nil]])
        try check(DotTimeline(lanes: [.init(name: "A", items: [.init(date: start, tone: \.ok, name: "Event", id: 1)])], domain: domain) { _ in }, [[nil]])
        let days = [(date: start, value: Double?(2)), (date: start.addingTimeInterval(86400), value: Double?(4))]
        try check(ActivityCalendar(days: days, format: format).environment(\.timeZone, .gmt), [[2, 4]])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = 2
        let hours = WeekHeatmap.buckets(for: days, calendar: calendar)
        try check(WeekHeatmap(values: days, format: format).environment(\.calendar, calendar).environment(\.timeZone, .gmt), hours)
        try check(StateStrip(rows: [], domain: domain), [])
        try check(HorizonRows(rows: [], domain: domain), [])
        try check(Meter(value: 1).environment(\.chartHiddenSeries, [0]), [])
    }

    @Test func chartAccessibilityUsesOnlyPublicTextAndScopedEnvironmentReads() throws {
        let source = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/SheerUI/ChartAccessibility.swift")
        let code = try String(contentsOf: source, encoding: .utf8)
        #expect(!code.contains("._resolveText("))
        #expect(!code.contains(#"@Environment(\.self)"#))
    }

    @Test func chartValuesSurviveLabelOverridesAndCombineWithMenuRows() {
        let meter = Meter(value: 0.4)
        #expect(
            chartContains(meter) {
                $0.accessibilityLabel?() == "40%" && ($0.accessibilityValue?() as String?) == nil
            })
        #expect(
            chartContains(meter.accessibilityLabel("Used")) {
                let descriptor = ($0 as? any AXChart)?.accessibilityChartDescriptor
                return $0.accessibilityLabel?() == "Used" && descriptor?.series.first?.dataPoints.first?.yValue?.__number == 0.4
            })
        let titled = meter.environment(\.chartAccessibilityTitle, Text(verbatim: "Capacity"))
        #expect(
            chartContains(titled) {
                $0.accessibilityLabel?() == "Capacity" && ($0.accessibilityValue?() as String?) == "40%"
            })
        #expect(
            chartContains(titled.accessibilityLabel("Used")) {
                $0.accessibilityLabel?() == "Used" && ($0.accessibilityValue?() as String?) == "40%"
            })
        #expect(
            chartContains(MenuBarRow("Storage", fraction: 0.4)) {
                let spoken = [$0.accessibilityLabel?(), $0.accessibilityValue?() as String?].compactMap { $0 }.joined(separator: " ")
                return spoken.contains("Storage") && spoken.contains("40%") && !spoken.contains("Chart")
            })
    }

    @Test func chartValueAndDescriptorFollowLegendChangesAfterBeingRead() throws {
        let meter = Meter(value: 0.75)
        func chart(_ hidden: Set<Int>) -> some View {
            meter.environment(\.chartHiddenSeries, hidden).environment(\.accessibilityEnabled, true)
        }
        let host = NSHostingView(rootView: chart([]))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        for hidden: Set<Int> in [[], [0], []] {
            host.rootView = chart(hidden)
            #expect(
                layoutUntil(host) {
                    guard let element = singleChart(in: host), let descriptor = (element as? any AXChart)?.accessibilityChartDescriptor else { return false }
                    return element.accessibilityLabel?() == (hidden.isEmpty ? "75%" : "No data")
                        && descriptor.series.count == (hidden.isEmpty ? 1 : 0)
                })
        }
    }

    @Test func donutAndCapacityBarSpeakPartsAndDistinguishDuplicateCategories() {
        let parts = [CapacityPart(name: "Cache", slot: 0, value: 5), CapacityPart(name: "Cache", slot: 1, value: 3)]
        let donut = DonutChart(parts: parts, total: 10, format: { "\(Int($0)) GB" })
        #expect(
            chartContains(donut) {
                let descriptor = ($0 as? any AXChart)?.accessibilityChartDescriptor
                let points = descriptor?.series.first?.dataPoints ?? []
                return $0.accessibilityLabel?() == "10 GB\nTotal\nCache: 5 GB\nCache: 3 GB\nUnused: 2 GB"
                    && points.map { $0.xValue.__category } == ["Cache", "Cache (2)", "Unused"]
                    && points.map { $0.yValue?.__number } == [5, 3, 2]
            })
        #expect(chartContains(CapacityBar(parts: parts, total: 10)) { $0.accessibilityLabel?() == "80%\nCache: 5\nCache: 3" })
    }

    @Test func scatterNamesItsSlotsAndDescribesThePlottedLogCoordinates() {
        let points = [
            Scatter.Point(id: 0, name: "Floor", slot: ChartPalette.otherSlot, x: -1, y: 0),
            Scatter.Point(id: 1, name: "Positive", slot: 0, x: 0.2, y: 0.02)
        ]
        let chart = Scatter(points: points, x: "X", y: "Y", xFormat: String.init(describing:), yFormat: String.init(describing:), logX: true, logY: true)
        #expect(
            chartContains(chart) {
                guard let descriptor = ($0 as? any AXChart)?.accessibilityChartDescriptor, let point = descriptor.series.first?.dataPoints.first else {
                    return false
                }
                return descriptor.series.map(\.name) == ["Other", "Series 1"]
                    && (descriptor.xAxis as? AXNumericDataAxisDescriptor)?.scaleType == .log10 && descriptor.yAxis?.scaleType == .log10
                    && point.xValue.__number == 0.1 && point.yValue?.__number == 0.01 && point.label?.contains("shown at axis floor") == true
            })
    }

    @Test func focusedEventFollowsItsIDAndClampsWhenRemoved() throws {
        let date = Date(timeIntervalSinceReferenceDate: 32)
        var selected: Int?
        func chart(_ ids: [Int]) -> some View {
            let items = ids.map { DotTimeline<Int>.Item(date: date.addingTimeInterval(Double($0)), tone: \.ok, name: Text(verbatim: "Item \($0)"), id: $0) }
            return DotTimeline(lanes: [.init(name: "Lane", items: items)], domain: date...date.addingTimeInterval(60)) { selected = $0 }
                .environment(\.timeZone, .gmt).environment(\.locale, Locale(identifier: "en_US")).environment(\.accessibilityEnabled, true)
        }
        let host = NSHostingView(rootView: chart([1, 2, 3]))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        func checkFocus(_ id: Int) throws {
            let stamp = date.addingTimeInterval(Double(id)).formatted(
                Date.FormatStyle(locale: Locale(identifier: "en_US"), timeZone: .gmt).year().month().day().hour().minute().second())
            try #require(layoutUntil(host) { (singleChart(in: host)?.accessibilityValue?() as String?)?.hasSuffix("Item \(id)\n\(stamp)") == true })
            let element = try #require(singleChart(in: host))
            #expect(element.accessibilityHelp?() == "Activate the focused mark.")
            #expect(element.accessibilityPerformPress?() == true)
            #expect(selected == id)
        }
        try checkFocus(1)
        host.rootView = chart([0, 1, 2, 3])
        try checkFocus(1)
        #expect(singleChart(in: host)?.accessibilityPerformIncrement?() == true)
        try checkFocus(2)
        host.rootView = chart([0])
        try checkFocus(0)
        host.rootView = chart([0, 1, 2])
        try checkFocus(0)
    }

    @Test func focusedEventKeepsItsLaneWhenItemIDsRepeat() throws {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let locale = Locale(identifier: "en_US")
        let lanes: [DotTimeline<Int>.Lane] = ["First", "Second"].map { name in
            .init(name: Text(verbatim: name), items: [.init(date: date, tone: \.ok, name: "Event", id: 7)])
        }
        var selected: [Int] = []
        let dots = DotTimeline(lanes: lanes, domain: date...date.addingTimeInterval(60)) { selected.append($0) }
        func chart(hiding hidden: Set<Int>) -> some View {
            dots.environment(\.chartHiddenSeries, hidden).environment(\.locale, locale).environment(\.timeZone, .gmt).environment(\.accessibilityEnabled, true)
        }
        let host = NSHostingView(rootView: chart(hiding: []))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        let stamp = date.formatted(Date.FormatStyle(locale: locale, timeZone: .gmt).year().month().day().hour().minute().second())
        func reads(_ lane: String) -> Bool {
            layoutUntil(host) { (singleChart(in: host)?.accessibilityValue?() as String?) == "\(lane)\nEvent\n\(stamp)" }
        }
        try #require(reads("First"))
        #expect(singleChart(in: host)?.accessibilityPerformIncrement?() == true)
        try #require(reads("Second"))
        host.rootView = chart(hiding: [0])
        try #require(reads("Second"))
        host.rootView = chart(hiding: [])
        try #require(reads("Second"))
        #expect(singleChart(in: host)?.accessibilityPerformPress?() == true)
        #expect(selected == [7])
    }

    @Test(arguments: [false, true])
    func adjustableChartKeepsItsElementAcrossEmptySelections(titled: Bool) throws {
        var selected: [Int] = []
        func chart(_ counts: [Int]) -> some View {
            Sparkbar(counts: counts, domain: nil) { selected.append($0) }
                .environment(\.chartAccessibilityTitle, titled ? Text(verbatim: "Events") : nil)
                .environment(\.locale, Locale(identifier: "en_US")).environment(\.accessibilityEnabled, true)
        }
        let host = NSHostingView(rootView: chart([4, 5]))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { singleChart(in: host) != nil })
        let element = try #require(singleChart(in: host))
        func reads(_ label: String, _ value: String?) -> Bool {
            layoutUntil(host) {
                guard let current = singleChart(in: host), current === element else { return false }
                return current.accessibilityLabel?() == label && (current.accessibilityValue?() as String?) == value
            }
        }
        try #require(reads(titled ? "Events" : "Latest 5, peak 5", titled ? "Latest 5, peak 5" : "Bucket 1: 4"))
        #expect(element.accessibilityPerformIncrement?() == true)
        try #require(reads(titled ? "Events" : "Latest 5, peak 5", "Bucket 2: 5"))
        host.rootView = chart([])
        try #require(reads(titled ? "Events" : "No data", titled ? "No data" : nil))
        #expect(element.accessibilityHelp?() == nil)
        #expect(element.accessibilityPerformIncrement?() == true)
        _ = element.accessibilityPerformPress?()
        #expect(selected.isEmpty)
        host.rootView = chart([6, 7])
        try #require(reads(titled ? "Events" : "Latest 7, peak 7", titled ? "Latest 7, peak 7" : "Bucket 1: 6"))
        #expect(element.accessibilityPerformPress?() == true)
        #expect(selected == [0])
    }

    @Test func markFocusResolvesAgainstCurrentCountAndPartialIDs() throws {
        func marks(_ count: Int, _ ids: [AnyHashable]) -> ChartMarkSelection {
            ChartMarkSelection(count: count, ids: ids, value: { Text($0, format: .number) }, activate: { _ in })
        }
        let first = ChartMarkSelection.Focus()
        let initial = marks(3, ["a", "b"])
        #expect(first.resolve(in: initial) == 0)
        let second = try #require(first.adjusted(.increment, in: initial))
        let reordered = marks(3, ["b", "a"])
        let next = try #require(second.adjusted(.increment, in: reordered))
        #expect(next.resolve(in: reordered) == 1)
        let unkeyed = try #require(next.adjusted(.increment, in: reordered))
        #expect(unkeyed.resolve(in: reordered) == 2)
        #expect(unkeyed.resolve(in: marks(1, ["c"])) == 0)
        #expect(unkeyed.resolve(in: marks(1, ["d", "c"])) == 0)
        #expect(unkeyed.adjusted(.decrement, in: marks(0, [])) == nil)
        #expect(unkeyed.resolve(in: marks(2, ["a", "d"])) == 0)
    }

    @Test func unstackedBucketsRespectTheCalendarAndTimeZoneAfterShrinking() throws {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let zone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let locale = Locale(identifier: "en_US")
        var calendar = Calendar(identifier: .buddhist)
        calendar.timeZone = zone
        var selected: Int?
        func chart(_ counts: [Int]) -> some View {
            Sparkbar(counts: counts, domain: date...date.addingTimeInterval(60)) { selected = $0 }
                .environment(\.locale, locale).environment(\.calendar, calendar).environment(\.timeZone, zone).environment(\.accessibilityEnabled, true)
        }
        let host = NSHostingView(rootView: chart([1, 2, 3]))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { singleChart(in: host) != nil })
        for index in [2, 3] {
            #expect(singleChart(in: host)?.accessibilityPerformIncrement?() == true)
            try #require(layoutUntil(host) { (singleChart(in: host)?.accessibilityValue?() as String?)?.hasSuffix("Bucket \(index): \(index)") == true })
        }
        host.rootView = chart([4])
        let interval = (date..<date.addingTimeInterval(60)).formatted(
            Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: zone).year().month().day().hour().minute().second())
        try #require(layoutUntil(host) { (singleChart(in: host)?.accessibilityValue?() as String?) == "\(interval)\nBucket 1: 4" })
        #expect(singleChart(in: host)?.accessibilityLabel?() == "Latest 4, peak 4")
        host.rootView = chart([4, 5, 6])
        try #require(layoutUntil(host) { (singleChart(in: host)?.accessibilityValue?() as String?)?.hasSuffix("Bucket 1: 4") == true })
        #expect(singleChart(in: host)?.accessibilityPerformPress?() == true)
        #expect(selected == 0)
    }

    @Test func chartHoverChangesReuseTheSummaryAndDescriptor() throws {
        var summaries = 0
        var descriptors = 0
        func summary() -> Text {
            summaries += 1
            return Text(verbatim: "Measured")
        }
        let chart = Rectangle().chartAccessibility(summary: summary()) { _ in
            descriptors += 1
            return ChartAccessibilityData(series: [.init(points: [.init(x: 1, y: 2)])])
        }
        func root(_ date: Date?) -> some View {
            chart.environment(\.chartHover, .constant(ChartHover(date: date))).environment(\.accessibilityEnabled, true)
        }
        let host = NSHostingView(rootView: root(nil))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        #expect(descriptors == 0)
        let element = try #require(singleChart(in: host))
        #expect(element.accessibilityLabel?() == "Measured")
        #expect(descriptors > 0 && summaries > 0)
        let counts = (summaries, descriptors)
        host.rootView = root(Date(timeIntervalSinceReferenceDate: 12))
        host.layoutSubtreeIfNeeded()
        let updated = try #require(singleChart(in: host))
        #expect(updated.accessibilityLabel?() == "Measured")
        #expect(summaries == counts.0)
        #expect(descriptors == counts.1)
    }

    @Test func hiddenHorizonRowsAndEmptyHeatmapsHaveNoSeries() {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let horizon = HorizonRows(rows: [.init(name: "Level", slot: 0, points: [(date, 3)])], domain: date...date.addingTimeInterval(10))
        for chart in [AnyView(horizon.environment(\.chartHiddenSeries, [0])), AnyView(WeekHeatmap(values: [], format: String.init(describing:)))] {
            #expect(
                chartContains(chart) {
                    $0.accessibilityLabel?() == "No data" && ($0 as? any AXChart)?.accessibilityChartDescriptor?.series.isEmpty == true
                })
        }
    }

    @Test func descriptorFormatsPercentagesInTheViewLocale() {
        let locale = Locale(identifier: "fr_FR")
        #expect(
            chartContains(Meter(value: 0.5).environment(\.locale, locale)) {
                ($0 as? any AXChart)?.accessibilityChartDescriptor?.yAxis?.valueDescriptionProvider(0.5) == 0.5.formatted(.percent.locale(locale))
            })
    }

    private func singleChart(in host: NSView) -> AnyObject? {
        guard let children = host.accessibilityChildren(), children.count == 1 else { return nil }
        let element = children[0] as AnyObject
        guard element.accessibilityChildren?()?.isEmpty != false, (element as? any AXChart)?.accessibilityChartDescriptor != nil else { return nil }
        return element
    }

    private func chartContains(_ chart: some View, matching matches: (AnyObject) -> Bool) -> Bool {
        let host = NSHostingView(rootView: chart.frame(width: 344).environment(\.locale, Locale(identifier: "en_US")).environment(\.accessibilityEnabled, true))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        return layoutUntil(host) { accessibilityElement(in: host, matching: matches) != nil }
    }

    @Test(arguments: ["no-store", "max-age=0"])
    func avatarsReloadWhenHTTPRequiresIt(cacheControl: String) async throws {
        let url = try #require(URL(string: "https://example.test/\(UUID())"))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AvatarResponse.self]
        let session = URLSession(configuration: configuration)
        AvatarResponse.requests.withLock { $0[url] = (cacheControl, []) }
        defer {
            session.invalidateAndCancel()
            _ = AvatarResponse.requests.withLock { $0.removeValue(forKey: url) }
        }

        let first = await AvatarPictures.image(at: url, session: session)
        let second = await AvatarPictures.image(at: url, session: session)
        #expect(first != nil && second != nil)
        #expect(AvatarResponse.requests.withLock { $0[url]?.policies } == [.useProtocolCachePolicy, .useProtocolCachePolicy])
    }

    @Test(arguments: [false, true])
    func summaryPlacesRunsWithTheirMeasurementProposal(constrained: Bool) throws {
        let run = ProposalSensitiveRun(idealWidth: constrained ? 200 : 20)
        let summary = FlowSummary {
            run { Color.red }
            Color.green.frame(width: 20, height: 10)
        }
        let renderer = ImageRenderer(content: summary.frame(width: 100))
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        let expectedHeight = constrained ? 24 : 10
        #expect(image.height == expectedHeight)
        let color = try #require(bitmap.colorAt(x: constrained ? 90 : 50, y: 5)).usingColorSpace(.deviceRGB)
        #expect(color?.alphaComponent == 0)
    }

    @Test(arguments: [false, true])
    func onlyFirstEnabledActionShowsDuplicateShortcut(firstDisabled: Bool) throws {
        let first = ActionBarButton("First", key: firstDisabled ? nil : "k") {}.disabled(firstDisabled)
        let second = ActionBarButton("Second", key: firstDisabled ? "k" : nil) {}
        let third = ActionBarButton("Third", key: "k", modifiers: .option) {}
        let expected = [try width(of: first), try width(of: second), try width(of: third)]
        var widths: [CGFloat] = [0, 0, 0]
        let host = NSHostingView(
            rootView: ActionBar {
                ActionBarButton("First", key: "k") {}.disabled(firstDisabled)
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { widths[0] = $0 }
                ActionBarButton("Second", key: "k") {}
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { widths[1] = $0 }
                third.onGeometryChange(for: CGFloat.self, of: \.size.width) { widths[2] = $0 }
            }.frame(width: 400, height: 60))
        #expect(layoutUntil(host) { widths == expected })
    }

    @Test func tagBorderFitsLargeType() throws {
        let title = Text(verbatim: "Large type")
        let defaultSize = try #require(ImageRenderer(content: Tag(title)).nsImage).size
        let tag = try #require(ImageRenderer(content: Tag(title).theme { $0.type.rowMeta.size = 40 }).nsImage).size
        let text = try #require(ImageRenderer(content: title.textRole(.rowMeta).theme { $0.type.rowMeta.size = 40 }).nsImage).size
        #expect(defaultSize.height == 22)
        #expect(tag.height > text.height)
    }

    @Test func logSourceColumnFitsProportionalFont() throws {
        var theme = Theme.standard
        theme.type.family = "Helvetica Neue"
        let source = String(repeating: "W", count: 40)
        let lines = [
            LogLine(id: 0, message: source, timestamp: "", date: .now, source: "other"),
            LogLine(id: 1, message: "message", timestamp: "", date: .now, source: source)
        ]
        let font = theme.type.fixedFont(.body, size: 12, design: .monospaced)
        let sourceImage = try #require(ImageRenderer(content: Text(verbatim: source).font(font)).nsImage)
        let minimumWidth = 2 * sourceImage.size.width + 2 * Metrics.pageInset + Metrics.space12
        var contentWidth: CGFloat = 0
        let host = NSHostingView(
            rootView: LogView(lines: lines, wrap: false, follow: .constant(false))
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentSize.width
                } action: { _, width in
                    contentWidth = width
                }
                .theme(theme)
                .frame(width: 220, height: 200))
        _ = layoutUntil(host) { contentWidth >= minimumWidth - 2 }
        #expect(contentWidth >= minimumWidth - 2)
    }

    @Test func groupedListScrollsToAnOffscreenDataRow() {
        let window = hostingWindow()
        defer { window.close() }
        let items = (0..<150).map(Item.init)
        let selection = ListSelection()
        var appeared: Set<Int> = []
        let host = NSHostingView(
            rootView: GroupedList {
                ListGroup(nil, items) { item in
                    ListRow(selected: selection.id == AnyHashable(item.id)) {
                        Text(item.id, format: .number).onAppear { appeared.insert(item.id) }
                    }
                }
            }
            .selection(Binding(get: { selection.id }, set: { selection.id = $0 }), order: items.map { AnyHashable($0.id) })
            .frame(width: 220, height: 200))
        window.contentView = host
        window.orderBack(nil)
        #expect(layoutUntil(host) { appeared.contains(0) })
        #expect(!appeared.contains(120))

        selection.id = AnyHashable(120)
        #expect(layoutUntil(host) { appeared.contains(120) })
    }

    @Test(arguments: [false, true])
    func confirmationRunsTheCancelActionAndDismisses(useEscape: Bool) throws {
        let window = hostingWindow(styleMask: [.titled, .closable])
        defer { window.close() }
        var presented = true
        var answers = 0
        let host = NSHostingView(
            rootView: Color.clear.frame(width: 400, height: 240)
                .confirmCard(isPresented: Binding(get: { presented }, set: { presented = $0 }), title: Text("Continue?")) {
                    Button("Cancel", role: .cancel) { answers += 1 }.keyboardShortcut(.cancelAction)
                    Button("Continue") { Issue.record("Activated the other answer") }
                }
                .environment(\.accessibilityEnabled, true))
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { accessibilityButton("Cancel", in: host) != nil })
        if useEscape {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                    characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
            #expect(window.performKeyEquivalent(with: event))
        } else {
            let cancel = try #require(accessibilityButton("Cancel", in: host))
            #expect(cancel.accessibilityPerformPress?() == true)
        }
        #expect(answers == 1)
        #expect(!presented)
    }

    @Test func twoRowChartsShareTheMomentUntilItsOwnerLeaves() throws {
        let first = UUID()
        let second = UUID()
        let previous = Date(timeIntervalSinceReferenceDate: 0)
        let latest = previous.addingTimeInterval(100)
        var pointers: [UUID: Binding<ChartHover>] = [:]
        func charts(_ ids: [UUID]) -> some View {
            VStack {
                ForEach(ids, id: \.self) { id in
                    TimeChartRows(
                        rows: [(name: Text("Row"), value: nil as Text?)], name: \.name, value: \.value, domain: previous...latest,
                        marks: { _, _, hover in
                            let _ = pointers[id] = hover
                            Color.clear
                        }, source: id)
                }
            }.chartHoverScope()
        }
        let window = hostingWindow()
        defer { window.close() }
        let host = NSHostingView(rootView: charts([first, second]))
        window.contentView = host
        window.ignoresMouseEvents = true
        try #require(layoutUntil(host) { pointers.count == 2 })
        let a = try #require(pointers[first])
        let b = try #require(pointers[second])
        a.updateMoment(previous, from: first)
        #expect(b.wrappedValue == ChartHover(date: previous, source: first))
        b.updateMoment(latest, from: second)
        a.updateMoment(nil, from: first)
        #expect(a.wrappedValue == ChartHover(date: latest, source: second))
        host.rootView = charts([second])
        host.layoutSubtreeIfNeeded()
        #expect(b.wrappedValue == ChartHover(date: latest, source: second))
        b.updateMoment(nil, from: second)
        #expect(a.wrappedValue == ChartHover())
        b.updateMoment(latest, from: second)
        host.rootView = charts([])
        #expect(layoutUntil(host) { b.wrappedValue == ChartHover() })
    }

    @Test(arguments: [0.0, 0.25]) func onlyTheSelectedTabPublishesPreferencesAndKeepsItsStateOnReturn(fade: Double) throws {
        let state = ConfirmationTabs()
        let crossing = Date(timeIntervalSinceReferenceDate: 123)
        var forecast: Date?
        var commands = false
        var lifetimes: [UUID] = []
        let page = TabbedPage(tabs: [(0, Text("First")), (1, Text("Second"))], selection: Bindable(state).selection) { tab in
            TabLifetimeProbe()
                .preference(key: ChartForecastCrossing.self, value: tab == 0 ? crossing : nil)
                .preference(key: PageCommandsKey.self, value: tab == 0 ? PageCommands(view: AnyView(Text("Command"))) : nil)
        }
        .overlayPreferenceValue(ChartForecastCrossing.self) { value in
            let _ = forecast = value
            Color.clear
        }
        .overlayPreferenceValue(PageCommandsKey.self) { value in
            let _ = commands = value != nil
            Color.clear
        }
        .overlayPreferenceValue(TabLifetimes.self) { value in
            let _ = lifetimes = value
            Color.clear
        }
        let host = NSHostingView(rootView: page.theme { $0.motion.fast = fade })
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { forecast == crossing && commands && lifetimes.count == 1 })
        let first = lifetimes
        state.selection = 1
        try #require(layoutUntil(host) { forecast == nil && !commands && lifetimes.count == 1 && lifetimes != first })
        let second = lifetimes
        state.selection = 0
        #expect(layoutUntil(host) { forecast == crossing && commands && lifetimes == first })
        state.selection = 1
        #expect(layoutUntil(host) { forecast == nil && !commands && lifetimes == second })
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft], [false, true])
    func donutCenterTracksTheSectorAndLedger(direction: LayoutDirection, customCenter: Bool) throws {
        let parts = [
            CapacityPart(name: "North", slot: 0, value: 4), CapacityPart(name: "South", slot: 1, value: 2),
            CapacityPart(name: "Zero", slot: 1, value: 0)
        ]
        let idle = customCenter ? "Summary, Total" : "8, Total"
        let data = DonutData(parts: parts, total: 8)
        let ring = CGRect(x: 0, y: 0, width: 220, height: 220)
        let ledger = CGRect(x: 236, y: 74, width: 244, height: 72)
        let pointer = ChartPointerLocation()
        let chart = DonutPlot(data: data, parts: parts, format: { $0.formatted() }, center: customCenter ? Text("Summary") : nil)
            .frame(width: 480, height: 220)
            .environment(pointer)
            .environment(\.locale, Locale(identifier: "en_US"))
            .environment(\.layoutDirection, direction)
            .environment(\.accessibilityEnabled, true)
        let host = NSHostingView(rootView: chart)
        let window = try hoverWindow(hosting: host, size: CGSize(width: 480, height: 220))
        defer { window.close() }
        let center = window.convertPoint(toScreen: CGPoint(x: direction == .leftToRight ? 110 : 370, y: 110))
        let readings: [(CGFloat, CGFloat, Int?, String)] = [
            (110, 110, nil, idle), (200, 110, 0, "North, 4, 50%"), (50, 185, 1, "South, 2, 25%"), (110, 200, nil, idle),
            (325, 134, 2, "Zero, 0, 0%"), (45, 45, nil, idle)
        ]
        for (leading, y, part, reading) in readings {
            #expect(data.part(at: CGPoint(x: leading, y: y), plot: ring, ledger: ledger) == part)
            pointer.point = CGPoint(x: direction == .leftToRight ? leading : 480 - leading, y: y)
            #expect(
                layoutUntil(host) {
                    accessibilityElement(in: host) { element in
                        let value: String? = element.accessibilityValue?()
                        return value == reading && element.accessibilityFrame?().contains(center) == true
                    } != nil
                }, Comment(rawValue: reading))
        }
    }

    @Test(arguments: [false, true], [SampleChart.Mode.stacked, .mirroredStacked(below: [0])])
    func standaloneLegendTogglesTheSeriesSeenByItsSibling(table: Bool, mode: SampleChart.Mode) throws {
        let selection = LegendSelection()
        var reported: Set<Int>?
        let chart = SampleChart(series: ["North", "South"].map { ChartSeries(name: Text(verbatim: $0), slot: 1, points: []) }, mode: mode) { $0.formatted() }
        let host = NSHostingView(
            rootView: VStack {
                if table {
                    chart.legendTable(columns: ["Peak", "Latest"]) { [Text($0 + 10, format: .number), Text($0 + 20, format: .number)] }
                } else {
                    chart.legend
                }
                HiddenSeriesProbe { reported = $0 }
            }.chartLegendSelection(Bindable(selection).hidden).environment(\.accessibilityEnabled, true))
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        func northButton() -> AnyObject? {
            accessibilityElement(in: host) {
                $0.accessibilityRole?() == .button && ($0.accessibilityLabel?() as String?)?.contains("North") == true
            }
        }
        try #require(layoutUntil(host) { reported == [] && northButton() != nil })
        #expect(northButton()?.accessibilityPerformPress?() == true)
        #expect(layoutUntil(host) { reported == [0] && selection.hidden == [0] })
        #expect(northButton()?.accessibilityPerformPress?() == true)
        #expect(layoutUntil(host) { reported == [] && selection.hidden.isEmpty })
    }

    @Test(arguments: [false, true])
    func tabsAndAccessoryFollowVisibleConfirmation(hosted: Bool) throws {
        let window = hostingWindow()
        defer { window.close() }
        let state = ConfirmationTabs()
        var accessoryEnabled: Bool?
        let tabs = TabbedPage(tabs: [(0, Text("First")), (1, Text("Second"))], selection: Bindable(state).selection) { tab in
            Color.clear
                .confirmCard(isPresented: tab == 0 ? Bindable(state).presented : .constant(false), title: Text("Continue?")) {
                    Button("Answer") {}
                }
                .tabAccessory("commands") { EnabledAccessory { accessoryEnabled = $0 } }
        }
        let host = NSHostingView(
            rootView: tabs.environment(\.hostsTabAccessory, hosted)
                .overlayPreferenceValue(TabAccessoryKey.self) { $0?.view }
                .environment(\.accessibilityEnabled, true)
                .frame(width: 480, height: 320))
        window.contentView = host
        window.orderBack(nil)
        func controlsEnabled(_ expected: Bool) -> Bool {
            accessoryEnabled == expected && (accessibilityButton("Second", in: host)?.isAccessibilityEnabled?() ?? false) == expected
        }
        try #require(layoutUntil(host) { controlsEnabled(true) })
        state.presented = true
        try #require(layoutUntil(host) { controlsEnabled(false) })
        state.selection = 1
        #expect(layoutUntil(host) { controlsEnabled(true) })
        state.selection = 0
        try #require(layoutUntil(host) { controlsEnabled(false) })
        let answer = try #require(accessibilityButton("Answer", in: host))
        #expect(answer.accessibilityPerformPress?() == true)
        #expect(layoutUntil(host) { controlsEnabled(true) })
    }

    @Test(arguments: ToastPlacement.allCases, [LayoutDirection.leftToRight, .rightToLeft])
    func toastPlacementInsetsTheRenderedToast(_ placement: ToastPlacement, direction: LayoutDirection) throws {
        let window = hostingWindow()
        defer { window.close() }
        window.setContentSize(CGSize(width: 400, height: 240))
        let host = NSHostingView(
            rootView: Color.clear.toastHost(placement: placement)
                .environment(\.controlActiveState, .key)
                .environment(\.layoutDirection, direction)
                .environment(\.accessibilityEnabled, true))
        window.contentView = host
        window.orderBack(nil)
        Toasts.shared.show("Saved")
        func toastFrame() -> CGRect? {
            accessibilityElement(in: host) { $0.accessibilityRole?() == .staticText }?.accessibilityFrame?()
        }
        try #require(layoutUntil(host) { toastFrame() != nil })
        let screen = try #require(toastFrame())
        let frame = host.convert(window.convertFromScreen(screen), from: nil)
        let leading = direction == .leftToRight ? frame.minX : host.bounds.width - frame.maxX
        let trailing = direction == .leftToRight ? host.bounds.width - frame.maxX : frame.minX
        switch placement {
        case .top, .topLeading, .topTrailing: #expect(frame.minY == Metrics.titlebarHeight + Metrics.space28)
        case .bottom, .bottomLeading, .bottomTrailing: #expect(host.bounds.height - frame.maxY == Metrics.space28)
        }
        switch placement {
        case .topLeading, .bottomLeading: #expect(leading == Metrics.space28)
        case .topTrailing, .bottomTrailing: #expect(trailing == Metrics.space28)
        case .top, .bottom: #expect(abs(frame.midX - host.bounds.midX) <= 0.5)
        }
    }

    @Test(arguments: Theme.Density.allCases)
    func cardFormRowKeepsItsHeightAcrossControlChanges(density: Theme.Density) throws {
        func height(_ value: some View) throws -> CGFloat {
            let form = Form {
                LabeledContent {
                    value
                } label: {
                    Text("Status")
                }
            }
            .formStyle(.cards)
            .environment(\.cardsFormEmbedded, true)
            .theme { $0.density = density }
            .frame(width: 400)
            return try #require(ImageRenderer(content: form).nsImage).size.height
        }
        let text = try height(Text("Checking"))
        #expect(try height(Button("Check") {}.buttonStyle(.capsule)) == text)
        #expect(try height(Button("Check") {}.buttonStyle(.capsule(size: Metrics.rowControl))) == text)
        #expect(try height(Color.clear.frame(height: 80)) > text)
    }

    @Test func codeFieldGrowsByLinesAndScrollsLongDocuments() throws {
        let window = hostingWindow()
        defer { window.close() }
        let host = NSHostingView(rootView: CodeField(text: .constant("")).frame(width: 240))
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        let editor = try #require(textView(in: host))
        let scroll = try #require(editor.enclosingScrollView)
        func show(_ text: String) {
            host.rootView = CodeField(text: .constant(text)).frame(width: 240)
            host.layoutSubtreeIfNeeded()
        }
        let minimum = host.fittingSize.height
        show("a\nb\nc")
        #expect(host.fittingSize.height == minimum)
        show("a\nb\nc\n")
        #expect(host.fittingSize.height > minimum)
        let wide = String(repeating: "x", count: 200)
        show(wide)
        #expect(host.fittingSize.height == minimum)
        show(Array(repeating: wide, count: 50).joined(separator: "\n"))
        #expect(host.fittingSize.height == Metrics.editorHeight)
        editor.scrollRangeToVisible(NSRange(location: editor.string.utf16.count, length: 0))
        #expect(scroll.contentView.bounds.minX > 0)
        #expect(scroll.contentView.bounds.minY > 0)
        show("")
        #expect(host.fittingSize.height == minimum)
    }

    @Test func codeFieldShowsPlaceholderOnlyWhileEmpty() throws {
        let window = hostingWindow()
        defer { window.close() }
        var value = ""
        let host = NSHostingView(rootView: CodeField(text: Binding(get: { value }, set: { value = $0 }), placeholder: "key = value").frame(width: 240))
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        let editor = try #require(textView(in: host))
        func pixels() throws -> Data? {
            let rect = NSRect(x: 0, y: 0, width: 160, height: 45)
            let image = try #require(editor.bitmapImageRepForCachingDisplay(in: rect))
            editor.cacheDisplay(in: rect, to: image)
            return image.tiffRepresentation
        }
        let empty = try pixels()
        editor.insertTab(nil)
        #expect(value == "    ")
        #expect(try pixels() != empty)
        editor.selectAll(nil)
        editor.deleteBackward(nil)
        #expect(value.isEmpty)
        #expect(try pixels() == empty)
    }

    @Test func codeFieldRendersAnInlineErrorAlongsideItsHint() throws {
        let window = hostingWindow()
        defer { window.close() }
        func field(error: String?) -> some View {
            CodeField(text: .constant("value"), hint: Text("YAML"), error: error)
                .environment(\.accessibilityEnabled, true)
                .frame(width: 240)
        }
        let host = NSHostingView(rootView: field(error: nil))
        window.contentView = host
        window.orderBack(nil)
        let normal = host.fittingSize.height
        host.rootView = field(error: "Missing key")
        func shows(_ message: String) -> Bool {
            accessibilityElement(in: host) {
                let value: String? = $0.accessibilityValue?()
                return $0.accessibilityRole?() == .staticText && value == message
            } != nil
        }
        #expect(layoutUntil(host) { shows("YAML") && shows("Missing key") })
        #expect(host.fittingSize.height > normal)
        host.rootView = field(error: nil)
        #expect(layoutUntil(host) { shows("YAML") && !shows("Missing key") })
        #expect(host.fittingSize.height == normal)
    }

    @Test func codeFieldRowValidatesAppliesRetriesAndCancels() async throws {
        let window = hostingWindow(styleMask: [.titled, .closable])
        defer { window.close() }
        var value = "initial"
        var attempts = 0
        let (completion, pending) = AsyncStream<Void>.makeStream()
        defer { pending.finish() }
        let controller = NSHostingController(
            rootView: Form {
                CodeFieldRow(
                    "Configuration", text: Binding(get: { value }, set: { value = $0 }), placeholder: "key = 1", summary: { Text(verbatim: $0) },
                    validate: { $0.isEmpty ? "Missing key" : nil },
                    apply: { _ in
                        attempts += 1
                        guard attempts == 1 else { return nil }
                        for await _ in completion { break }
                        return "Try again"
                    })
            }
            .formStyle(.cards)
            .environment(\.cardsFormEmbedded, true)
            .environment(\.accessibilityEnabled, true)
            .frame(width: 400, height: 180))
        window.contentViewController = controller
        let host = controller.view
        window.makeKeyAndOrderFront(nil)
        func open() async throws -> (NSWindow, NSView, NSTextView) {
            let edit = try #require(accessibilityButton("Edit…", in: host))
            #expect(edit.accessibilityPerformPress?() == true)
            func presentedSheet() -> NSWindow? {
                NSApp.windows.first { candidate in
                    guard candidate.isVisible, let content = candidate.contentView else { return false }
                    content.layoutSubtreeIfNeeded()
                    return textView(in: content)?.accessibilityPlaceholderValue() == "key = 1"
                }
            }
            try await waitForSheet { presentedSheet() != nil }
            let sheet = try #require(presentedSheet())
            let content = try #require(sheet.contentView)
            return (sheet, content, try #require(textView(in: content)))
        }
        host.layoutSubtreeIfNeeded()
        try await waitForSheet { accessibilityButton("Edit…", in: host) != nil }
        let (sheet, content, editor) = try await open()
        func canApply() -> Bool { accessibilityButton("Apply", in: content)?.isAccessibilityEnabled?() == true }
        func key(_ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [], to window: NSWindow) throws -> Bool {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil,
                    characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
            return window.performKeyEquivalent(with: event)
        }
        #expect(editor.string == value)
        #expect(!canApply())
        sheet.makeFirstResponder(editor)
        editor.selectAll(nil)
        editor.deleteBackward(nil)
        try await waitForSheet { editor.accessibilityHelp() == "Missing key" && !canApply() }
        editor.insertText("initial", replacementRange: editor.selectedRange())
        try await waitForSheet { editor.accessibilityHelp() == nil }
        #expect(!canApply())
        editor.insertNewline(nil)
        try await waitForSheet { canApply() }
        #expect(try key("\r", code: 36, modifiers: .command, to: sheet))
        try await waitForSheet { attempts == 1 && !canApply() && !editor.isEditable }
        #expect(accessibilityButton("Cancel", in: content)?.isAccessibilityEnabled?() == false)
        pending.yield(())
        try await waitForSheet { editor.accessibilityHelp() == "Try again" && canApply() }
        #expect(value == "initial")
        editor.insertTab(nil)
        try await waitForSheet { editor.accessibilityHelp() == nil }
        #expect(try key("\r", code: 36, modifiers: .command, to: sheet))
        try await waitForSheet { !sheet.isVisible }
        #expect(attempts == 2)
        #expect(value == "initial\n    ")
        let (reopened, _, draft) = try await open()
        #expect(draft.string == value)
        draft.selectAll(nil)
        draft.insertText("discard", replacementRange: draft.selectedRange())
        #expect(try key("\u{1b}", code: 53, to: reopened))
        try await waitForSheet { !reopened.isVisible }
        #expect(value == "initial\n    ")
        #expect(attempts == 2)
    }

    private func textView(in view: NSView) -> NSTextView? {
        if let editor = view as? NSTextView { return editor }
        return view.subviews.lazy.compactMap { textView(in: $0) }.first
    }

    private func waitForSheet(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition() && .now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition(), sourceLocation: sourceLocation)
    }

    @Test func changingPagesAndWindowTitlesKeepsWindowButtonsInPlace() throws {
        let window = hostingWindow(styleMask: [.titled, .closable, .resizable, .miniaturizable])
        defer { window.close() }
        func page(_ index: Int) -> some View {
            Group {
                switch index % 3 {
                case 0:
                    Page(title: Text("First")) { Text("First page") }
                case 1:
                    ListPage(commands: { EmptyView() }) { Text("Second page") }
                default:
                    DrillPage(title: Text("Third"), path: .constant([1]), subject: { Text(String($0)) }, root: { Text("Root") }) { _ in Text("Detail") }
                }
            }
            .id(index)
            .frame(width: 600, height: 400)
            .windowChromeBackground()
            .windowChrome()
        }
        let host = NSHostingView(rootView: page(0))
        window.contentView = host
        window.orderBack(nil)
        func offsets() -> [CGPoint] {
            [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap {
                window.standardWindowButton($0).map {
                    let frame = $0.convert($0.bounds, to: nil)
                    return CGPoint(x: frame.minX, y: window.frame.height - frame.maxY)
                }
            }
        }
        try #require(layoutUntil(host) { offsets().first?.y == (Metrics.titlebarHeight - 14) / 2 })
        let original = offsets()
        #expect(original.count == 3)
        for index in 1...3 {
            host.rootView = page(index)
            window.title = "Page \(index)"
            window.displayIfNeeded()
            #expect(offsets() == original)
        }
    }

    @Test(arguments: Theme.Density.allCases, [false, true])
    func firstSidebarRowCentersOnPageHeaderBelowTheWindowControls(density: Theme.Density, hasTitleBar: Bool) throws {
        var rowFrame: CGRect?
        var commandCenter: CGFloat?
        let sidebar = SidebarList(selection: .constant(0), order: [0]) {
            SidebarRow(title: "First", systemImage: "circle", selected: true) {}
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("window"))
                } action: {
                    rowFrame = $0
                }
        }
        .theme { $0.density = .comfortable }
        let page = Page(title: Text("Collection")) {
            Color.clear.frame(width: 12, height: 12)
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .named("window")).midY
                } action: {
                    commandCenter = $0
                }
        } content: {
            Color.clear
        }
        let host = NSHostingView(
            rootView: Group {
                if hasTitleBar {
                    SidebarWindow {
                        sidebar
                    } titleBar: {
                        Color.clear
                    } content: {
                        page
                    }
                } else {
                    SidebarWindow {
                        sidebar
                    } content: {
                        page
                    }
                }
            }
            .coordinateSpace(.named("window"))
            .theme { $0.density = density })
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { rowFrame != nil && commandCenter != nil })
        let row = try #require(rowFrame)
        let header = try #require(commandCenter)
        #expect(row.minY >= Metrics.sidebarTop - 1)
        if hasTitleBar || header - row.height / 2 >= Metrics.sidebarTop {
            #expect(abs(row.midY - header) <= 1)
        }
    }

    @Test func floatingHeadersReserveRoomForScrollingContent() throws {
        var firstRowTop: CGFloat?
        var proxy: ScrollViewProxy?
        let rows = ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    Color.red.frame(height: 160)
                        .onGeometryChange(for: CGFloat.self) {
                            $0.frame(in: .global).minY
                        } action: {
                            firstRowTop = $0
                        }
                    Color.clear.frame(height: 400).id(1)
                }
            }
            .onAppear { proxy = reader }
        }
        func check(_ page: some View) throws {
            firstRowTop = nil
            proxy = nil
            let window = hostingWindow()
            defer { window.close() }
            let host = NSHostingView(rootView: page.frame(width: 220, height: 200))
            window.contentView = host
            window.orderBack(nil)
            try #require(layoutUntil(host) { firstRowTop != nil && proxy != nil })
            #expect(firstRowTop == Metrics.pageTop + Metrics.headerHeight + Metrics.barPadding)
            proxy?.scrollTo(1, anchor: .top)
            #expect(layoutUntil(host) { (firstRowTop ?? 0) < 0 })
        }
        try check(Page(title: Text("Collection")) { rows })
        try check(ListPage(commands: { EmptyView() }) { rows })
        try check(
            DrillPage(title: Text("Collection"), path: .constant([Int]()), subject: { Text($0, format: .number) }) {
                rows
            } detail: { _ in
                Color.clear
            })
    }

    private func accessibilityButton(_ label: String, in view: AnyObject) -> AnyObject? {
        accessibilityElement(in: view) { $0.accessibilityRole?() == .button && $0.accessibilityLabel?() == label }
    }

    private func accessibilityElement(in view: AnyObject, matching matches: (AnyObject) -> Bool) -> AnyObject? {
        if matches(view) { return view }
        let children = view.accessibilityChildrenInNavigationOrder?() ?? view.accessibilityChildren?() ?? []
        for child in children {
            if let match = accessibilityElement(in: child as AnyObject, matching: matches) { return match }
        }
        return nil
    }

    private func width(of content: some View) throws -> CGFloat {
        try #require(ImageRenderer(content: content).nsImage).size.width
    }

    private func hostingWindow(styleMask: NSWindow.StyleMask = .borderless) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 220, height: 200), styleMask: styleMask, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        return window
    }

    private func layoutUntil(_ view: NSView, condition: () -> Bool) -> Bool {
        let deadline = Date.now.addingTimeInterval(1)
        repeat {
            view.layoutSubtreeIfNeeded()
            if condition() { return true }
            _ = RunLoop.current.run(mode: .default, before: deadline)
        } while Date.now < deadline
        return condition()
    }

    private struct Item: Identifiable {
        let id: Int
    }
}

@Observable private final class LegendSelection { var hidden: Set<Int> = [] }

@Observable private final class HoverModel { var moment = ChartHover() }

private struct HiddenSeriesProbe: View {
    @Environment(\.chartHiddenSeries) var hidden
    let report: (Set<Int>) -> Void

    var body: some View {
        Color.clear.onChange(of: hidden, initial: true) { _, value in report(value) }
    }
}

private struct TabLifetimes: PreferenceKey {
    static var defaultValue: [UUID] { [] }
    static func reduce(value: inout [UUID], nextValue: () -> [UUID]) { value += nextValue() }
}

private struct TabLifetimeProbe: View {
    @State private var lifetime = UUID()

    var body: some View { Color.clear.preference(key: TabLifetimes.self, value: [lifetime]) }
}

private struct EnabledAccessory: View {
    @Environment(\.isEnabled) var enabled
    let changed: (Bool) -> Void

    var body: some View {
        Button("Accessory") {}
            .onChange(of: enabled, initial: true) { _, value in changed(value) }
    }
}

@Observable private final class ConfirmationTabs {
    var selection = 0
    var presented = false
}

@Observable private final class ListSelection {
    var id: AnyHashable?
}

private struct ProposalSensitiveRun: Layout {
    let idealWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width == nil ? idealWidth : proposal.width == 100 ? 80 : 100, height: 10)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

private final class AvatarResponse: URLProtocol, @unchecked Sendable {
    static let requests = Mutex<[URL: (cacheControl: String, policies: [URLRequest.CachePolicy])]>([:])

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "example.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
            let cacheControl = Self.requests.withLock({ requests in
                requests[url]?.policies.append(request.cachePolicy)
                return requests[url]?.cacheControl
            }),
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Cache-Control": cacheControl]),
            let data = Data(base64Encoded: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7")
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: cacheControl == "no-store" ? .notAllowed : .allowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Observable private final class RangeModel { var selection = TimeRangeSelection<Int>.preset(2) }

private struct BrushProbe: View {
    @Environment(\.chartBrush) private var brush
    let report: (Binding<ClosedRange<Date>?>?) -> Void

    var body: some View { Color.clear.onAppear { report(brush) } }
}
