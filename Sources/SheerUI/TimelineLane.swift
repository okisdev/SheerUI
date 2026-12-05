import SwiftUI

public struct TimelineLane: View {
    public struct Sample {
        public var date: Date
        public var value: Double?

        public init(date: Date, value: Double?) {
            self.date = date
            self.value = value
        }
    }

    public struct Mark {
        public var date: Date
        public var tone: KeyPath<Theme.Palette, Color>
        public var label: Text

        public init(date: Date, tone: KeyPath<Theme.Palette, Color>, label: Text) {
            self.date = date
            self.tone = tone
            self.label = label
        }

        public init(date: Date, tone: KeyPath<Theme.Palette, Color>, label: LocalizedStringKey) {
            self.init(date: date, tone: tone, label: Text(label))
        }
    }

    private struct Run {
        let samples: ArraySlice<Sample>
        let end: Date
        let peak: Double

        var start: Date { samples[samples.startIndex].date }
    }

    private let samples: [Sample]
    private let runs: [Run]
    private let domain: ClosedRange<Date>
    private let scale: ClosedRange<Double>
    private let marks: [Mark]
    private let format: (Double) -> String

    @Environment(\.groupedTimelineLane) private var grouped
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone

    public init(samples: [Sample], domain: ClosedRange<Date>, scale: ClosedRange<Double>, marks: [Mark] = [], format: @escaping (Double) -> String) {
        var visible: [Sample] = []
        for sample in samples.filter({ $0.date.timeIntervalSinceReferenceDate.isFinite && $0.date <= domain.upperBound }).sorted(by: { $0.date < $1.date }) {
            let start = max(domain.lowerBound, sample.date)
            if visible.last?.date == start { visible.removeLast() }
            visible.append(Sample(date: start, value: sample.value.flatMap { $0.isFinite ? $0 : nil }))
        }
        self.samples = visible
        runs = visible.split { $0.value == nil }.map { run in
            let end = run.endIndex < visible.count ? visible[run.endIndex].date : domain.upperBound
            return Run(samples: run, end: end, peak: run.lazy.compactMap(\.value).max()!)
        }
        self.domain = domain
        self.scale = scale
        let visibleMarks = marks.lazy.filter { domain.contains($0.date) }.map { ($0.date, $0) }
        self.marks = Dictionary(visibleMarks, uniquingKeysWith: { _, last in last }).values.sorted { $0.date < $1.date }
        self.format = format
    }

    public var body: some View {
        GeometryReader { geometry in
            let time = RowTimeScale(domain: domain, width: geometry.size.width)
            let plot = Canvas { context, size in
                draw(in: context, size: size, time: time)
            }
            .layoutDirectionBehavior(.mirrors)
            if grouped {
                plot.anchorPreference(key: TimelineLaneRegions.self, value: .bounds) { bounds in
                    [TimelineLaneRegions.Lane(bounds: bounds, domain: domain) { tooltip(at: $0, time: time, timeZone: timeZone) }]
                }
            } else {
                plot.modifier(TimelineLaneInteraction(time: time) { tooltip(at: $0, time: time, timeZone: timeZone) })
            }
        }
        .frame(height: 14)
        .chartAccessibility(summary: summary) { strings in
            let labels = Dictionary(uniqueKeysWithValues: runs.map { ($0.start, reading(for: $0)) })
            let points = samples.map { sample in
                ChartAccessibilityData.Point(
                    x: sample.date.timeIntervalSinceReferenceDate, y: sample.value,
                    label: sample.value == nil ? strings.localized("Not running") : labels[sample.date])
            }
            var series = [ChartAccessibilityData.Series(continuous: runs.count == 1 && runs.first?.samples.count == samples.count, points: points)]
            if !marks.isEmpty {
                series.append(
                    .init(
                        name: strings.localized("Date"),
                        points: marks.map { .init(x: $0.date.timeIntervalSinceReferenceDate, label: strings.resolve($0.label)) }))
            }
            return ChartAccessibilityData(xAxis: .date, yFormat: format, series: series)
        }
        .transaction { $0.animation = nil }
    }

    private func draw(in context: GraphicsContext, size: CGSize, time: RowTimeScale) {
        let palette = theme.palette
        let baseline = CGRect(x: 0, y: floor(size.height / 2 / pixel) * pixel, width: size.width, height: pixel)
        context.fill(Path(baseline), with: .color(palette.ink.opacity(0.08)))
        let ramp = palette.heatmapRamp
        for run in runs {
            let end = time.x(run.end)
            let start = min(time.x(run.start), max(0, size.width - pixel))
            let rect = CGRect(x: start, y: 0, width: max(pixel, end - start), height: size.height)
            var clipped = context
            clipped.clip(to: Path(roundedRect: rect, cornerRadius: 3))
            for index in run.samples.indices {
                let sample = run.samples[index]
                let x = index == run.samples.startIndex ? start : time.x(sample.date)
                let next = index + 1
                let right = next < run.samples.endIndex ? time.x(run.samples[next].date) : rect.maxX
                let slice = CGRect(x: x, y: 0, width: right - x, height: size.height)
                let step = rampIndex(for: sample.value!, count: ramp.count)
                clipped.fill(Path(slice), with: .color(ramp[step]), style: FillStyle(antialiased: false))
            }
        }
        for mark in marks {
            let dot = CGRect(x: time.x(mark.date) - 3, y: size.height / 2 - 3, width: 6, height: 6)
            context.fill(Path(ellipseIn: dot.insetBy(dx: -1.5, dy: -1.5)), with: .color(palette.sheet))
            context.fill(Path(ellipseIn: dot), with: .color(palette[keyPath: mark.tone]))
        }
    }

    private func rampIndex(for value: Double, count: Int) -> Int {
        let first = min(1, count - 1)
        let span = scale.upperBound - scale.lowerBound
        guard span > 0, value > scale.lowerBound else { return first }
        if value >= scale.upperBound { return count - 1 }
        let fraction = span.isFinite ? (value - scale.lowerBound) / span : (value / 2 - scale.lowerBound / 2) / (scale.upperBound / 2 - scale.lowerBound / 2)
        return first + Int((clampedFraction(fraction) * Double(count - 1 - first)).rounded())
    }

    func tooltip(at point: CGPoint, time: RowTimeScale, timeZone: TimeZone) -> Text {
        let date = time.date(at: point.x)
        let clock = Date.FormatStyle(timeZone: timeZone).hour().minute().second()
        if let mark = marks.nearest(to: date, by: \.date), hypot(time.x(mark.date) - point.x, 7 - point.y) <= 4 {
            return Text("\(mark.label)\n\(Text(mark.date, format: clock))", bundle: .module)
        }
        let next = samples.insertionIndex(for: date, by: \.date)
        let index = next < samples.count && samples[next].date == date ? next : next - 1
        let value = index >= 0 ? samples[index].value : nil
        let reading = value.map { Text(verbatim: format($0)) } ?? Text("Not running", bundle: .module)
        return Text("\(Text(date, format: clock))\n\(reading)", bundle: .module)
    }

    private var summary: Text {
        let peak = runs.map(\.peak).max().map { Text("Maximum \(format($0))", bundle: .module) } ?? Text("Not running", bundle: .module)
        return marks.isEmpty ? peak : chartSummary([peak, Text("\(marks.count) events", bundle: .module)])
    }

    private func reading(for run: Run) -> String {
        var localCalendar = calendar
        localCalendar.timeZone = timeZone
        var clock = Date.FormatStyle(locale: locale, calendar: localCalendar, timeZone: timeZone).hour().minute()
        if !localCalendar.isDate(domain.lowerBound, inSameDayAs: domain.upperBound) { clock = clock.year().month().day() }
        return String(
            localized: LocalizedStringResource(
                "Running \(clock.format(run.start)) to \(clock.format(run.end)), peak \(format(run.peak))", locale: locale, bundle: .module))
    }

}

private extension EnvironmentValues {
    @Entry var groupedTimelineLane = false
}

private struct TimelineLaneRegions: PreferenceKey {
    struct Lane {
        let bounds: Anchor<CGRect>
        let domain: ClosedRange<Date>
        let tooltip: (CGPoint) -> Text
    }

    static var defaultValue: [Lane] { [] }

    static func reduce(value: inout [Lane], nextValue: () -> [Lane]) {
        value.append(contentsOf: nextValue())
    }
}

/// Shares one pointer and brush region across a column of aligned lanes with the same time domain.
public struct TimelineLaneGroup<Content: View>: View {
    @Environment(\.layoutDirection) private var direction
    private let spacing: CGFloat
    private let content: Content

    public init(spacing: CGFloat = 0, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: spacing) { content }
            .environment(\.groupedTimelineLane, true)
            .overlayPreferenceValue(TimelineLaneRegions.self) { lanes in
                GeometryReader { geometry in
                    if let first = lanes.first {
                        let rows = lanes.map { lane in
                            var frame = geometry[lane.bounds]
                            if direction == .rightToLeft { frame.origin.x = geometry.size.width - frame.maxX }
                            return (frame: frame, tooltip: lane.tooltip)
                        }.sorted { $0.frame.minY < $1.frame.minY }
                        let plot = rows.reduce(CGRect.null) { $0.union($1.frame) }
                        Color.clear
                            .frame(width: plot.width, height: plot.height)
                            .modifier(
                                TimelineLaneInteraction(time: RowTimeScale(domain: first.domain, width: plot.width)) { point in
                                    let location = CGPoint(x: plot.minX + point.x, y: plot.minY + point.y)
                                    let next = rows.insertionIndex(for: location.y, by: \.frame.minY)
                                    let index = next < rows.count && rows[next].frame.minY == location.y ? next : next - 1
                                    guard index >= 0, rows[index].frame.contains(location) else { return nil }
                                    let row = rows[index]
                                    return row.tooltip(CGPoint(x: location.x - row.frame.minX, y: location.y - row.frame.minY))
                                }
                            )
                            .position(x: plot.midX, y: plot.midY)
                            .accessibilityHidden(true)
                    }
                }
            }
            .transformPreference(TimelineLaneRegions.self) { $0.removeAll() }
    }
}

private struct TimelineLaneInteraction: ViewModifier {
    let time: RowTimeScale
    let tooltip: (CGPoint) -> Text?
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel

    func body(content: Content) -> some View {
        content
            .modifier(
                ChartPlotHover(moment: { time.date(at: $0.x) }) { point, date, size in
                    if let date, time.domain.contains(date) {
                        Rectangle().fill(theme.palette.secondaryInk)
                            .frame(width: pixel, height: size.height)
                            .position(x: time.x(date), y: size.height / 2)
                    }
                    if let point, let label = tooltip(point) {
                        ChartTooltip(point: point) { label }
                    }
                }
            )
            .modifier(ChartPlotBrush(scale: time))
    }
}

public struct TimeAxis: View {
    private let domain: ClosedRange<Date>

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone

    public init(domain: ClosedRange<Date>) {
        self.domain = domain
    }

    public var body: some View {
        var localCalendar = calendar
        localCalendar.timeZone = timeZone
        let ticks = ChartAxes.timeTicks(in: domain, calendar: localCalendar, locale: locale)
        return GeometryReader { geometry in
            let time = RowTimeScale(domain: domain, width: geometry.size.width)
            ChartTimeLabels(labels: ticks.map { (time.x($0.date), $0.label.replacingOccurrences(of: "\n", with: " ")) })
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}
