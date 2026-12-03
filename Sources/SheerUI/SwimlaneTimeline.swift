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

        fileprivate func spanFrame(_ index: Int, scale: RowTimeScale, pixel: CGFloat) -> CGRect {
            let span = spans[index]
            let start = scale.x(span.start)
            let end = scale.x(span.end)
            let width = min(scale.width, max(pixel, end - start))
            let x = min(scale.width - width, max(0, (start + end - width) / 2))
            return CGRect(x: x, y: 9, width: width, height: 10)
        }

        func hit(at point: CGPoint, scale: RowTimeScale, pixel: CGFloat) -> Hit? {
            if abs(point.y - 14) <= 6, let index = dots.indices.last(where: { abs(point.x - scale.x(dots[$0].date)) <= 6 }) { return .dot(index) }
            return spans.indices.last { spanFrame($0, scale: scale, pixel: pixel).contains(point) }.map(Hit.span)
        }

        func visible(in domain: ClosedRange<Date>) -> Lane {
            var lane = self
            lane.spans = spans.filter { max($0.start, domain.lowerBound) < min($0.end, domain.upperBound) }
            lane.dots = dots.filter { domain.contains($0.date) }
            return lane
        }
    }

    private let lanes: [Lane]
    private let domain: ClosedRange<Date>
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel
    @Environment(\.chartHiddenSeries) private var hidden

    public init(lanes: [Lane], domain: ClosedRange<Date>) {
        self.lanes = lanes.map { $0.visible(in: domain) }
        self.domain = domain
    }

    public var body: some View {
        TimeChartRows(rows: lanes.visibleChartSeries(hiding: hidden), name: \.name, value: \.value, domain: domain) { lane, scale, point in
            switch lane.hit(at: point, scale: scale, pixel: pixel) {
            case .dot(let index): lane.dots[index].name
            case .span(let index): Self.spanText(lane, index: index)
            case nil: nil
            }
        } marks: { lane, scale, _ in
            ZStack {
                ForEach(lane.spans.indices, id: \.self) { index in
                    let span = lane.spans[index]
                    let frame = lane.spanFrame(index, scale: scale, pixel: pixel)
                    let (interval, _) = Self.spanDetails(span.start..<span.end)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(ChartPalette.color(lane.slot))
                        .frame(width: frame.width, height: frame.height)
                        .accessibilityElement(children: .ignore)
                        .accessibilityHint(Self.spanText(lane, index: index))
                        .accessibilityLabel(lane.name)
                        .accessibilityValue(interval)
                        .position(x: frame.midX, y: frame.midY)
                }
                ForEach(lane.dots.indices, id: \.self) { index in
                    let dot = lane.dots[index]
                    Circle().fill(dot.hue.style(in: theme.palette))
                        .frame(width: 6, height: 6)
                        .padding(3)
                        .contentShape(.rect)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(dot.name)
                        .accessibilityValue(Text(dot.date, format: .dateTime))
                        .position(x: scale.x(dot.date), y: 14)
                }
            }
            .transaction { $0.animation = nil }
        }
    }

    private static func spanText(_ lane: Lane, index: Int) -> Text {
        let span = lane.spans[index]
        let (interval, duration) = spanDetails(span.start..<span.end)
        return Text("\(lane.name)\n\(interval) (\(duration))", bundle: .module)
    }

    private static func spanDetails(_ range: Range<Date>) -> (Text, Text) {
        let seconds = range.upperBound.timeIntervalSince(range.lowerBound)
        if seconds < 1 {
            let stamp = Date.FormatStyle.dateTime.year().month().day().hour().minute().second().secondFraction(.fractional(3))
            let endpoints = Text([range.lowerBound, range.upperBound], format: .list(memberStyle: stamp, type: .and))
            let duration = Text(Duration.seconds(seconds), format: .units(allowed: [.milliseconds, .microseconds, .nanoseconds], maximumUnitCount: 1))
            return (endpoints, duration)
        }
        return (
            Text(range, format: .interval.year().month().day().hour().minute().second()),
            Text(range, format: .components(style: .abbreviated, fields: [.day, .hour, .minute, .second]))
        )
    }
}
