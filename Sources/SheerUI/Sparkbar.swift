import SwiftUI

public struct Sparkbar: View {
    private let buckets: [SparkbarBucket]
    private let stacked: Bool
    private let peak: Double
    private let domain: ClosedRange<Date>?
    private let height: CGFloat?
    private let onSelect: ((Int) -> Void)?
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.pixelLength) private var pixel
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.chartPlotHeight) private var plotHeight

    /// Each inner array holds one bucket's counts in palette slot order. Any unassigned count uses the neutral color.
    public init(counts: [Int], slots: [[Int]]? = nil) {
        self.init(counts: counts, slots: slots, domain: nil)
    }

    /// The domain is divided into equal time buckets. Selection reports the zero-based index in counts.
    public init(counts: [Int], slots: [[Int]]? = nil, domain: ClosedRange<Date>?, height: CGFloat? = nil, onSelect: ((Int) -> Void)? = nil) {
        buckets = counts.enumerated().map { index, count in
            SparkbarBucket(count: count, slots: slots.map { index < $0.count ? $0[index] : [] })
        }
        stacked = slots != nil
        peak = Double(max(0, counts.max() ?? 0))
        self.domain = domain
        self.height = height
        self.onSelect = onSelect
    }

    public var body: some View {
        Group {
            if let domain {
                chart(domain)
                    .frame(height: max(0, plotHeight ?? height ?? theme.density.chartHeight))
            } else {
                let count = CGFloat(buckets.count)
                let gaps = max(0, count - 1) * 2
                bars(gap: 2)
                    .frame(minWidth: gaps, idealWidth: gaps + 4 * count, maxWidth: gaps + 6 * count)
                    .frame(height: 24)
                    .overlay { tracking(gap: 2) }
            }
        }
        .chartAccessibility(summary: summary, selection: onSelect.map { ChartMarkSelection(count: buckets.count, value: details, activate: $0) }) { strings in
            accessibilityData(strings)
        }
        .transaction { $0.animation = nil }
    }

    private func accessibilityData(_ strings: ChartDescriptorStrings) -> ChartAccessibilityData {
        let scale = domain.map { RowTimeScale(domain: $0, width: CGFloat(buckets.count)) }
        let positions = buckets.indices.map { scale?.date(at: CGFloat($0)).timeIntervalSinceReferenceDate ?? Double($0 + 1) }
        func series(_ name: String, counts: [Int]) -> ChartAccessibilityData.Series {
            .init(name: name, points: zip(positions, counts).map { .init(x: $0, y: Double($1)) })
        }
        var data = [series(strings.localized("Total"), counts: buckets.map(\.count))]
        if stacked {
            let zeroes = Array(repeating: 0, count: buckets.count)
            var slots = Array(repeating: zeroes, count: buckets.map(\.slotCount).max() ?? 0)
            var other = zeroes
            for (index, bucket) in buckets.enumerated() {
                for segment in bucket.segments {
                    if let slot = segment.slot {
                        slots[slot][index] = segment.count
                    } else {
                        other[index] = segment.count
                    }
                }
            }
            data += slots.enumerated().map { series(strings.seriesName($0.offset), counts: $0.element) }
            if other.contains(where: { $0 > 0 }) { data.append(series(strings.localized("Other"), counts: other)) }
        }
        return ChartAccessibilityData(xAxis: domain == nil ? .order : .date, series: data)
    }

    private var summary: Text {
        guard let last = buckets.last else { return Text("No data", bundle: .module) }
        return Text("Latest \(Text(last.count, format: .number)), peak \(Text(peak, format: .number))", bundle: .module)
    }

    private func chart(_ domain: ClosedRange<Date>) -> some View {
        let scale = max(1, peak)
        let ticks = ChartAxes.valueTicks(in: 0...scale).filter { $0.rounded() == $0 }.suffix(2)
        return Grid(horizontalSpacing: 4, verticalSpacing: 0) {
            GridRow {
                GeometryReader { geometry in
                    let size = geometry.size
                    ZStack(alignment: .topLeading) {
                        ForEach(ticks, id: \.self) { tick in
                            Rectangle().fill(theme.palette.ink.opacity(0.12))
                                .frame(height: pixel)
                                .offset(y: max(0, min(size.height - pixel, size.height * (1 - tick / scale))))
                        }
                        bars(gap: 0)
                    }
                    .frame(width: size.width, height: size.height)
                    .overlay { tracking(gap: 0) }
                }

                ZStack {
                    ForEach(ticks, id: \.self) { tickLabel($0) }
                }
                .hidden()
                .frame(maxHeight: .infinity)
                .overlay {
                    GeometryReader { geometry in
                        let height = geometry.size.height
                        ForEach(ticks, id: \.self) { tick in
                            tickLabel(tick)
                                .fixedSize()
                                .frame(width: geometry.size.width, alignment: .trailing)
                                .visualEffect { label, proxy in
                                    let y = height * (1 - tick / scale)
                                    return label.offset(y: max(0, min(y - proxy.size.height / 2, height - proxy.size.height)))
                                }
                        }
                    }
                }
            }
            GridRow {
                RowTimeAxis(domain: domain)
                Color.clear.frame(width: 0, height: 0)
            }
        }
        .textRole(.rowMeta)
        .monospacedDigit()
        .foregroundStyle(theme.palette.secondaryInk)
    }

    private func tickLabel(_ tick: Double) -> Text {
        Text(verbatim: ChartAxes.valueLabel(tick) { $0.formatted(.number.locale(locale)) })
    }

    private func bars(gap: CGFloat) -> some View {
        Canvas { context, size in
            let spans = Self.barSpans(count: buckets.count, width: size.width, gap: gap, pixel: pixel)
            for (bucket, span) in zip(buckets, spans) {
                let leading = span.lowerBound
                let trailing = span.upperBound
                guard trailing > leading else { continue }
                let height = max(1, size.height * (Double(bucket.count) / max(1, peak)))
                let bounds = CGRect(x: leading, y: size.height - height, width: trailing - leading, height: height)
                let outline = UnevenRoundedRectangle(topLeadingRadius: 1, topTrailingRadius: 1).path(in: bounds)
                if bucket.segments.count <= 1 {
                    let color = bucket.segments.first?.slot.map(ChartPalette.color) ?? ChartPalette.other
                    context.fill(outline, with: .style(color))
                } else {
                    var clipped = context
                    clipped.clip(to: outline)
                    var bottom = size.height
                    for segment in bucket.segments {
                        let segmentHeight = height * (CGFloat(segment.count) / CGFloat(bucket.count))
                        let rect = CGRect(x: leading, y: bottom - segmentHeight, width: bounds.width, height: segmentHeight)
                        clipped.fill(Path(rect), with: .style(segment.slot.map(ChartPalette.color) ?? ChartPalette.other))
                        bottom = rect.minY
                    }
                }
            }
        }
        .layoutDirectionBehavior(.mirrors)
    }

    /// Each bucket's leading and trailing x: equal steps, `gap` apart, or without a gap inset by up to a point on inner sides while a pixel of bar remains.
    static func barSpans(count: Int, width: CGFloat, gap: CGFloat, pixel: CGFloat) -> [ClosedRange<CGFloat>] {
        guard count > 0 else { return [] }
        let step = (width + gap) / CGFloat(count)
        let inset = gap == 0 ? min(1, max(0, step - pixel) / 2) : 0
        return (0..<count).map { index in
            let leading = CGFloat(index) * step + (index == 0 ? 0 : inset)
            let trailing = CGFloat(index + 1) * step - gap - (index == count - 1 ? 0 : inset)
            return leading...max(leading, trailing)
        }
    }

    private func tracking(gap: CGFloat) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let scale = domain.map { RowTimeScale(domain: $0, width: width) }
            Color.clear
                .modifier(
                    ChartPlotHover(moment: scale.map { scale in { buckets.isEmpty ? nil : scale.date(at: $0.x) } }) { point, date, size in
                        if let scale, let date, scale.domain.contains(date) {
                            Rectangle().fill(theme.palette.secondaryInk)
                                .frame(width: pixel, height: size.height)
                                .position(x: scale.x(date), y: size.height / 2)
                        }
                        if let point, let index = SparkbarBucket.index(at: point.x, width: width, count: buckets.count, gap: gap) {
                            ChartTooltip(point: point) { details(index) }
                        }
                    }
                )
                .simultaneousGesture(
                    SpatialTapGesture().onEnded { tap in
                        let x = direction == .rightToLeft ? width - tap.location.x : tap.location.x
                        if let index = SparkbarBucket.index(at: x, width: width, count: buckets.count, gap: gap) { onSelect?(index) }
                    }, isEnabled: onSelect != nil
                )
                .modifier(ChartPlotBrush(scale: scale))
                .accessibilityHidden(true)
        }
    }

    private func details(_ index: Int) -> Text {
        let bucket = buckets[index]
        let count = buckets.count
        return ChartAccessibilityText.deferred { [domain, locale, calendar, timeZone, stacked] in
            Self.description(of: bucket, at: index, of: count, in: domain, locale: locale, calendar: calendar, timeZone: timeZone, stacked: stacked)
        }
    }

    static func description(
        of bucket: SparkbarBucket, at index: Int, of count: Int, in domain: ClosedRange<Date>?, locale: Locale, calendar: Calendar, timeZone: TimeZone,
        stacked: Bool
    ) -> String {
        func localized(_ resource: LocalizedStringResource) -> String {
            var resource = resource
            resource.locale = locale
            return String(localized: resource)
        }
        var lines: [String] = []
        if let domain {
            let scale = RowTimeScale(domain: domain, width: CGFloat(count))
            let start = scale.date(at: CGFloat(index))
            let end = scale.date(at: CGFloat(index + 1))
            if end.timeIntervalSince(start) < 1 {
                let stamp = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone).month().day().hour().minute().second().secondFraction(
                    .fractional(9))
                lines.append([start, end].formatted(.list(memberStyle: stamp, type: .and).locale(locale)))
            } else {
                lines.append(
                    (start..<end).formatted(
                        Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: timeZone).year().month().day().hour().minute().second()))
            }
        }
        lines.append(localized(LocalizedStringResource("Bucket \(index + 1): \(bucket.count)", bundle: .module)))
        guard stacked else { return lines.joined(separator: "\n") }
        var segments = bucket.segments[...]
        for slot in 0..<bucket.slotCount {
            let value = segments.first?.slot == slot ? segments.removeFirst().count : 0
            lines.append(localized(LocalizedStringResource("Slot \(slot + 1): \(value)", bundle: .module)))
        }
        if let other = segments.first {
            lines.append(localized(LocalizedStringResource("Other: \(other.count)", bundle: .module)))
        }
        return lines.joined(separator: "\n")
    }
}

struct SparkbarBucket {
    let count: Int
    let slotCount: Int
    let segments: [(slot: Int?, count: Int)]

    static func index(at x: CGFloat, width: CGFloat, count: Int, gap: CGFloat) -> Int? {
        guard count > 0, width > 0, (0...width).contains(x) else { return nil }
        return min(count - 1, Int((x + gap / 2) / (width + gap) * CGFloat(count)))
    }

    init(count: Int, slots: [Int]?) {
        slotCount = slots?.count ?? 1
        self.count = max(0, count)
        guard let slots else {
            segments = count > 0 ? [(0, count)] : []
            return
        }
        var remaining = self.count
        var stack: [(Int?, Int)] = []
        for (slot, value) in slots.enumerated() {
            if remaining == 0 { break }
            let amount = min(remaining, max(0, value))
            if amount > 0 {
                stack.append((slot, amount))
                remaining -= amount
            }
        }
        if remaining > 0 { stack.append((nil, remaining)) }
        segments = stack
    }
}
