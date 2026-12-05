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
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(buckets.indices, id: \.self) { index in
                        bar(index, height: 24)
                            .frame(minWidth: 0, idealWidth: 4, maxWidth: 6)
                    }
                }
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
                    let width = size.width / CGFloat(max(1, buckets.count))
                    let inset = min(1, max(0, width - pixel) / 2)
                    ZStack(alignment: .topLeading) {
                        ForEach(ticks, id: \.self) { tick in
                            Rectangle().fill(theme.palette.ink.opacity(0.12))
                                .frame(height: pixel)
                                .offset(y: max(0, min(size.height - pixel, size.height * (1 - tick / scale))))
                        }
                        HStack(spacing: 0) {
                            ForEach(buckets.indices, id: \.self) { index in
                                bar(index, height: size.height)
                                    .padding(.leading, index == 0 ? 0 : inset)
                                    .padding(.trailing, index == buckets.count - 1 ? 0 : inset)
                                    .frame(width: width)
                            }
                        }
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

    private func bar(_ index: Int, height: CGFloat) -> some View {
        let bucket = buckets[index]
        let barHeight = max(1, height * (Double(bucket.count) / max(1, peak)))
        return VStack(spacing: 0) {
            if bucket.count == 0 {
                Rectangle().fill(ChartPalette.other).frame(height: 1)
            } else {
                ForEach(bucket.segments.reversed(), id: \.slot) { segment in
                    Rectangle()
                        .fill(segment.slot.map(ChartPalette.color) ?? ChartPalette.other)
                        .frame(height: barHeight * (CGFloat(segment.count) / CGFloat(bucket.count)))
                }
            }
        }
        .clipShape(.rect(topLeadingRadius: 1, topTrailingRadius: 1))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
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
        Text(
            verbatim: Self.description(
                of: buckets[index], at: index, of: buckets.count, in: domain, locale: locale, calendar: calendar, timeZone: timeZone, stacked: stacked))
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
