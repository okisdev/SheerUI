import SwiftUI

public enum ChartHue {
    case slot(Int)
    case tone(KeyPath<Theme.Palette, Color>)

    var tone: KeyPath<Theme.Palette, Color> {
        switch self {
        case .slot(let slot): \Theme.Palette.[slot]
        case .tone(let tone): tone
        }
    }

    func style(in palette: Theme.Palette) -> AnyShapeStyle {
        switch self {
        case .slot(let slot): ChartPalette.color(slot)
        case .tone(let tone): AnyShapeStyle(palette[keyPath: tone])
        }
    }
}

extension Theme.Palette {
    fileprivate subscript(slot: Int) -> Color { kind(slot) }
}

public struct SwimlaneTimeline: View {
    public struct Dot {
        public var date: Date
        public var hue: ChartHue
        public var tone: KeyPath<Theme.Palette, Color> {
            get { hue.tone }
            set { hue = .tone(newValue) }
        }
        public var name: Text

        public init(date: Date, hue: ChartHue, name: Text) {
            self.date = date
            self.hue = hue
            self.name = name
        }

        public init(date: Date, hue: ChartHue, name: LocalizedStringKey) {
            self.init(date: date, hue: hue, name: Text(name))
        }

        public init(date: Date, tone: KeyPath<Theme.Palette, Color>, name: Text) {
            self.init(date: date, hue: .tone(tone), name: name)
        }

        public init(date: Date, tone: KeyPath<Theme.Palette, Color>, name: LocalizedStringKey) {
            self.init(date: date, tone: tone, name: Text(name))
        }
    }

    public struct Lane {
        public var name: Text
        public var slot: Int
        public var spans: [(start: Date, end: Date)]
        public var dots: [Dot]
        public var value: Text?

        public init(name: Text, slot: Int, spans: [(start: Date, end: Date)], dots: [Dot] = [], value: Text? = nil) {
            self.name = name
            self.slot = slot
            self.spans = spans
            self.dots = dots
            self.value = value
        }

        public init(name: LocalizedStringKey, slot: Int, spans: [(start: Date, end: Date)], dots: [Dot] = [], value: Text? = nil) {
            self.init(name: Text(name), slot: slot, spans: spans, dots: dots, value: value)
        }

        enum Hit: Equatable {
            case dot(Int), span(Int)
        }

        func spanFrame(_ index: Int, scale: RowTimeScale, pixel: CGFloat) -> CGRect {
            let span = spans[index]
            let start = scale.x(span.start)
            let end = scale.x(span.end)
            let width = min(scale.width, max(pixel, end - start))
            let x = min(scale.width - width, max(0, (start + end - width) / 2))
            return CGRect(x: x, y: 9, width: width, height: 10)
        }

        func dotFrame(_ index: Int, scale: RowTimeScale) -> CGRect {
            CGRect(x: scale.x(dots[index].date) - 3, y: 11, width: 6, height: 6)
        }

        func hit(at point: CGPoint, scale: RowTimeScale, pixel: CGFloat) -> Hit? {
            if let index = dots.indices.last(where: {
                let target = dotFrame($0, scale: scale).insetBy(dx: -3, dy: -3)
                return (target.minY...target.maxY).contains(point.y) && (target.minX...target.maxX).contains(point.x)
            }) {
                return .dot(index)
            }
            return spans.indices.last { spanFrame($0, scale: scale, pixel: pixel).contains(point) }.map(Hit.span)
        }

        func visible(in domain: ClosedRange<Date>) -> Lane {
            var lane = self
            lane.spans = spans.filter { max($0.start, domain.lowerBound) < min($0.end, domain.upperBound) }
            lane.dots = dots.filter { domain.contains($0.date) }
            return lane
        }
    }

    var formatSpan = chartSpanDetails
    private let lanes: [Lane]
    private let domain: ClosedRange<Date>
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel
    @Environment(\.chartHiddenSeries) private var hidden

    public init(lanes: [Lane], domain: ClosedRange<Date>) {
        self.lanes = lanes.map { $0.visible(in: domain) }
        self.domain = domain
    }

    public var body: some View {
        let visible = lanes.visibleChartSeries(hiding: hidden)
        TimeChartRows(rows: visible, name: \.name, value: \.value, domain: domain) { lane, scale, point in
            switch lane.hit(at: point, scale: scale, pixel: pixel) {
            case .dot(let index): lane.dots[index].name
            case .span(let index): spanText(lane, index: index)
            case nil: nil
            }
        } marks: { lane, scale, _ in
            Canvas { context, _ in
                var context = context
                context.translateBy(x: 3, y: 0)
                let direction = context.environment.layoutDirection
                let fill = GraphicsContext.Shading.style(ChartPalette.color(lane.slot))
                for index in lane.spans.indices {
                    let frame = lane.spanFrame(index, scale: scale, pixel: pixel)
                    let bounds = scale.drawingFrame(frame, pixel: pixel, direction: direction)
                    context.fill(Path(roundedRect: bounds, cornerRadius: 3), with: fill)
                }
                for index in lane.dots.indices {
                    let frame = lane.dotFrame(index, scale: scale)
                    let bounds = scale.drawingFrame(frame, pixel: pixel, direction: direction)
                    context.fill(Path(ellipseIn: bounds), with: .style(lane.dots[index].hue.style(in: theme.palette)))
                }
            }
            .padding(.horizontal, -3)
            .transaction { $0.animation = nil }
        }
        .chartAccessibility(
            summary: chartSummary(
                visible.map { lane in
                    let seconds = lane.spans.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
                    let reading = lane.value ?? chartDurationText(seconds) ?? Text("No data", bundle: .module)
                    return Text("\(lane.name): \(reading)", bundle: .module)
                })
        ) { strings in
            ChartAccessibilityData(
                xAxis: .date, yFormat: strings.duration,
                series: visible.map { lane in
                    let name = strings.resolve(lane.name)
                    let spans = lane.spans.map { span in
                        let details = formatSpan(span.start..<span.end, strings.environment.locale, strings.environment.calendar, strings.environment.timeZone)
                        return ChartAccessibilityData.Point(
                            x: span.start.timeIntervalSinceReferenceDate, y: span.end.timeIntervalSince(span.start),
                            label: strings.localized("\(name)\n\(details.interval) (\(details.duration))"))
                    }
                    let dots = lane.dots.map { ChartAccessibilityData.Point(x: $0.date.timeIntervalSinceReferenceDate, label: strings.resolve($0.name)) }
                    return .init(name: name, points: (spans + dots).sorted { $0.x < $1.x })
                })
        }
    }

    private func spanText(_ lane: Lane, index: Int) -> Text {
        let span = lane.spans[index]
        let details = formatSpan(span.start..<span.end, locale, calendar, timeZone)
        return Text("\(lane.name)\n\(details.interval) (\(details.duration))", bundle: .module)
    }
}
