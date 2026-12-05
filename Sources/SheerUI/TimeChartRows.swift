import SwiftUI

func chartDurationText(_ seconds: TimeInterval) -> Text? {
    guard seconds >= 0, seconds < Double(Int64.max) else { return nil }
    return Text(
        Duration.seconds(seconds), format: .units(allowed: [.days, .hours, .minutes, .seconds, .milliseconds], width: .abbreviated, maximumUnitCount: 2))
}

func chartSpanDetails(_ range: Range<Date>, locale: Locale, calendar: Calendar, timeZone: TimeZone) -> (interval: String, duration: String) {
    let seconds = range.upperBound.timeIntervalSince(range.lowerBound)
    if seconds < 1 {
        let stamp = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone).year().month().day().hour().minute().second().secondFraction(
            .fractional(3))
        let endpoints = [range.lowerBound, range.upperBound].formatted(.list(memberStyle: stamp, type: .and).locale(locale))
        return (
            endpoints, Duration.seconds(seconds).formatted(.units(allowed: [.milliseconds, .microseconds, .nanoseconds], maximumUnitCount: 1).locale(locale))
        )
    }
    let style = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: timeZone).year().month().day().hour().minute().second()
    var calendar = calendar
    calendar.timeZone = timeZone
    let duration = Date.ComponentsFormatStyle(style: .abbreviated, locale: locale, calendar: calendar, fields: [.day, .hour, .minute, .second])
    return (range.formatted(style), range.formatted(duration))
}

struct RowTimeScale {
    let domain: ClosedRange<Date>
    let width: CGFloat

    func drawingFrame(_ frame: CGRect, pixel: CGFloat, direction: LayoutDirection) -> CGRect {
        let x = direction == .rightToLeft ? width - frame.maxX : frame.minX
        let left = (x / pixel).rounded() * pixel
        let right = ((x + frame.width) / pixel).rounded() * pixel
        return CGRect(x: left, y: frame.minY, width: right - left, height: frame.height)
    }

    func x(_ date: Date) -> CGFloat {
        let duration = domain.upperBound.timeIntervalSince(domain.lowerBound)
        guard duration > 0 else { return width / 2 }
        return width * clampedFraction(date.timeIntervalSince(domain.lowerBound) / duration)
    }

    func date(at x: CGFloat) -> Date {
        guard width > 0 else { return domain.lowerBound }
        return domain.lowerBound.addingTimeInterval(clampedFraction(x / width) * domain.upperBound.timeIntervalSince(domain.lowerBound))
    }
}

struct TimeChartRows<Row, Marks: View>: View {
    let rows: [Row]
    let name: KeyPath<Row, Text>
    let value: KeyPath<Row, Text?>
    let domain: ClosedRange<Date>
    var height: CGFloat = 28
    var scaleCaption: Text?
    var tooltip: (Row, RowTimeScale, CGPoint) -> Text? = { _, _, _ in nil }
    @ViewBuilder let marks: (Row, RowTimeScale, Binding<ChartHover>) -> Marks

    @Environment(\.theme) private var theme
    @Environment(\.displayScale) private var displayScale
    var source = UUID()

    var body: some View {
        if !rows.isEmpty {
            TimeRowColumns {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows.indices, id: \.self) { index in
                        let title = rows[index][keyPath: name]
                        title.lineLimit(1).help(title).frame(height: height)
                    }
                }

                VStack(alignment: .leading, spacing: 0) {
                    ChartHoverBinding { hover in
                        GeometryReader { geometry in
                            let scale = RowTimeScale(domain: domain, width: geometry.size.width)
                            VStack(spacing: 0) {
                                ForEach(rows.indices, id: \.self) { index in
                                    marks(rows[index], scale, hover)
                                        .frame(width: scale.width, height: height)
                                }
                            }
                            .modifier(
                                ChartPlotHover(source: source, moment: { scale.date(at: $0.x) }) { point, date, size in
                                    if let date, domain.contains(date) {
                                        Rectangle().fill(theme.palette.secondaryInk)
                                            .frame(width: 1 / displayScale, height: size.height)
                                            .position(x: scale.x(date), y: size.height / 2)
                                    }
                                    if let point, let index = chartCell(at: point.y, length: height, count: rows.count),
                                        let text = tooltip(rows[index], scale, CGPoint(x: point.x, y: point.y - CGFloat(index) * height))
                                    {
                                        ChartTooltip(point: point) { text }
                                    }
                                }
                            )
                            .modifier(ChartPlotBrush(scale: scale))
                            .environment(\.chartHover, hover)
                        }
                    }
                    .frame(height: height * CGFloat(rows.count))

                    RowTimeAxis(domain: domain)
                    (scaleCaption ?? durationCaption)
                        .textRole(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                }

                VStack(alignment: .trailing, spacing: 0) {
                    ForEach(rows.indices, id: \.self) { index in
                        ZStack { rows[index][keyPath: value] }
                            .frame(height: height)
                    }
                }
                .lineLimit(1)
                .monospacedDigit()
                .frame(width: TimeRowColumns.valueWidth, alignment: .trailing)
            }
            .textRole(.rowMeta)
            .foregroundStyle(theme.palette.secondaryInk)
            .transaction { $0.animation = nil }
        }
    }

    private var durationCaption: Text? {
        guard let span = chartDurationText(domain.upperBound.timeIntervalSince(domain.lowerBound)) else { return nil }
        return Text("Time span: \(span)", bundle: .module)
    }
}

struct TimeRowColumns: Layout {
    static let valueWidth: CGFloat = 48
    private let spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.prefix(2).reduce(2 * spacing + Self.valueWidth) { $0 + $1.sizeThatFits(.unspecified).width }
        let widths = columnWidths(in: width, subviews: subviews)
        let height = zip(subviews, widths).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (column, width) in zip(subviews, columnWidths(in: bounds.width, subviews: subviews)) {
            column.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: nil))
            x += width + spacing
        }
    }

    private func columnWidths(in width: CGFloat, subviews: Subviews) -> [CGFloat] {
        let name = min(subviews[0].sizeThatFits(.unspecified).width, width * 0.35)
        return [name, max(0, width - name - Self.valueWidth - 2 * spacing), Self.valueWidth]
    }
}

struct RowTimeAxis: View {
    let domain: ClosedRange<Date>
    @Environment(\.theme) private var theme
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        var localCalendar = calendar
        localCalendar.timeZone = timeZone
        let ticks = ChartAxes.timeTicks(in: domain, calendar: localCalendar, locale: locale)
        let lines = ticks.contains { $0.label.contains("\n") } ? 2 : 1
        return Canvas { context, size in
            let scale = RowTimeScale(domain: domain, width: size.width)
            var availableX: CGFloat = 0
            for tick in ticks {
                let label = context.resolve(Text(verbatim: tick.label).monospacedDigit())
                let width = label.measure(in: CGSize(width: .infinity, height: size.height)).width
                let left = max(0, min(scale.x(tick.date) - width / 2, size.width - width))
                guard left >= availableX, left + width <= size.width else { continue }
                let center = left + width / 2
                context.draw(label, at: CGPoint(x: direction == .rightToLeft ? size.width - center : center, y: 0), anchor: .top)
                availableX = left + width + 4
            }
        }
        .frame(height: CGFloat(lines) * max(14, theme.type.rowMeta.size + 3))
        .padding(.top, 3)
        .accessibilityHidden(true)
    }
}
