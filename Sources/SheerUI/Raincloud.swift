import SwiftUI

public struct Raincloud: View {
    public struct Row {
        public var name: Text
        public var slot: Int
        public var samples: [Double]

        public init(name: Text, slot: Int, samples: [Double]) {
            self.name = name
            self.slot = slot
            self.samples = samples
        }

        public init(name: LocalizedStringKey, slot: Int, samples: [Double]) {
            self.init(name: Text(name), slot: slot, samples: samples)
        }
    }

    @Environment(\.chartHiddenSeries) private var hidden
    @State private var cache = RaincloudDistributions()
    private let rows: [Row]
    private let format: (Double) -> String

    public init(rows: [Row], format: @escaping (Double) -> String) {
        self.rows = rows
        self.format = format
    }

    public var body: some View {
        let distributions = cache.distributions(for: rows)
        let low = distributions.compactMap { $0?.density.first?.x }.min()
        let high = distributions.compactMap { $0?.density.last?.x }.max()
        let visible = rows.indices.filter { !hidden.contains($0) }
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 0) {
            ForEach(visible, id: \.self) { index in
                let row = rows[index]
                let data = distributions[index]
                GridRow {
                    row.name.lineLimit(1).frame(maxWidth: 110, alignment: .leading).fixedSize(horizontal: true, vertical: false)
                    Canvas { context, size in
                        if let low, let high { data?.draw(in: context, width: size.width, domain: low...high, slot: row.slot) }
                    }
                    .frame(height: 44)
                    .chartRowBounds(index)
                    .accessibilityHidden(true)
                    if let data {
                        Text("p95 \(format(data.p95))", bundle: .module)
                            .monospacedDigit().gridColumnAlignment(.trailing)
                            .accessibilityHidden(true)
                    }
                }
            }
            if let low, let high {
                GridRow {
                    Color.clear.frame(width: 0, height: 0)
                    axis(low...high)
                }
            }
        }
        .chartAccessibility(summary: chartSummary(visible.map { Text("\(rows[$0].name)\n\(summary(for: distributions[$0]))", bundle: .module) })) { strings in
            ChartAccessibilityData(
                yFormat: format,
                series: visible.map { index in
                    .init(
                        name: strings.resolve(rows[index].name),
                        points: distributions[index]?.descriptorPoints(from: rows[index].samples) ?? [])
                })
        }
        .chartRowTooltips { index, _, _ in
            rows.indices.contains(index) ? summary(for: distributions[index]) : nil
        }
        .textRole(.rowMeta)
        .transaction { $0.animation = nil }
    }

    private func summary(for data: RaincloudDistribution?) -> Text {
        func reading(_ value: Double?) -> Text {
            ChartAccessibilityText.deferred { value.map(format) ?? "—" }
        }
        let median = reading(data?.p50)
        let upper = reading(data?.p95)
        let maximum = reading(data?.maximum)
        return Text("p50 \(median) · p95 \(upper)\nMaximum \(maximum) · Count \(data?.count ?? 0)", bundle: .module).monospacedDigit()
    }

    @Environment(\.theme) private var theme

    private func axis(_ domain: ClosedRange<Double>) -> some View {
        Canvas { context, size in
            var end = -CGFloat.infinity
            for tick in ChartAxes.valueTicks(in: domain) where domain.contains(tick) {
                let label = context.resolve(
                    Text(verbatim: ChartAxes.valueLabel(tick, format: format)).monospacedDigit().foregroundStyle(theme.palette.secondaryInk))
                let width = label.measure(in: size).width
                let x = min(max(0, size.width - width), max(0, RaincloudDistribution.position(tick, domain: domain, width: size.width) - width / 2))
                if x >= end {
                    context.draw(label, at: CGPoint(x: x, y: 0), anchor: .topLeading)
                    end = x + width + 3
                }
            }
        }
        .frame(height: theme.type.rowMeta.size + 5)
        .accessibilityHidden(true)
    }
}

final class RaincloudDistributions {
    private var entries: [(samples: [Double], distribution: RaincloudDistribution?)] = []

    func distributions(for rows: [Raincloud.Row]) -> [RaincloudDistribution?] {
        entries = rows.enumerated().map { index, row in
            if entries.indices.contains(index), entries[index].samples == row.samples { return entries[index] }
            return (row.samples, RaincloudDistribution(samples: row.samples))
        }
        return entries.map(\.distribution)
    }
}

final class RaincloudDistribution: Sendable {
    let count: Int
    let maximum: Double
    let p5: Double
    let p25: Double
    let p50: Double
    let p75: Double
    let p95: Double
    let density: [CGPoint]
    let dots: [CGPoint]

    init?(samples: [Double]) {
        let sorted = samples.filter(\.isFinite).sorted()
        guard let first = sorted.first, let last = sorted.last else { return nil }
        count = sorted.count
        maximum = last

        p5 = Self.percentile(0.05, in: sorted)
        p25 = Self.percentile(0.25, in: sorted)
        p50 = Self.percentile(0.5, in: sorted)
        p75 = Self.percentile(0.75, in: sorted)
        p95 = Self.percentile(0.95, in: sorted)

        let samples =
            sorted.count <= Self.densityLimit
            ? sorted
            : (0..<Self.densityLimit).map { index in
                Self.percentile(Double(index) / Double(Self.densityLimit - 1), in: sorted)
            }
        density = Self.kernelDensity(samples: samples, low: first, high: last)

        let limit = min(400, sorted.count)
        dots = (0..<limit).map { index in
            let rank = (Double(index) * Double(sorted.count - 1) / Double(max(limit - 1, 1))).rounded()
            let jitter = (Double(index) * 0.6180339887498949 + 0.5).truncatingRemainder(dividingBy: 1)
            return CGPoint(x: sorted[Int(rank)], y: jitter)
        }
    }

    func descriptorPoints(from samples: [Double]) -> [ChartAccessibilityData.Point] {
        let limit = count > Self.densityLimit ? dots.count : count
        var points: [ChartAccessibilityData.Point] = []
        points.reserveCapacity(limit)
        var rank = 0
        var next = 0
        for (index, value) in samples.enumerated() where value.isFinite {
            if rank == next {
                points.append(.init(x: Double(index + 1), y: value))
                if points.count == limit { break }
                next = Int((Double(points.count) * Double(count - 1) / Double(limit - 1)).rounded())
            }
            rank += 1
        }
        return points
    }

    private static let densityLimit = 2000

    private static func percentile(_ fraction: Double, in sorted: [Double]) -> Double {
        let rank = Double(sorted.count - 1) * fraction
        let lower = sorted[Int(rank)]
        let upper = sorted[Int(ceil(rank))]
        let weight = rank - floor(rank)
        return lower.sign == upper.sign ? lower + (upper - lower) * weight : lower * (1 - weight) + upper * weight
    }

    private static func kernelDensity(samples: [Double], low: Double, high: Double) -> [CGPoint] {
        let padding = low == high ? (low == 0 ? 0.03 : max(abs(low) * 0.03, low.ulp)) : 0
        let lower = max(-Double.greatestFiniteMagnitude, low - padding)
        let upper = min(Double.greatestFiniteMagnitude, high + padding)
        let span = upper - lower
        let scale = span.isFinite ? 1.0 : 0.5
        let width = upper * scale - lower * scale
        let unitSamples = samples.map { ($0 * scale - lower * scale) / width }
        let n = Double(samples.count)
        let mean = unitSamples.reduce(0, +) / n
        let variance = unitSamples.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / max(1, n - 1)
        let iqr = percentile(0.75, in: unitSamples) - percentile(0.25, in: unitSamples)
        let deviation = sqrt(variance)
        let spread = iqr > 0 ? min(deviation, iqr / 1.34) : deviation
        let intervals = 63
        let step = 1 / Double(intervals)
        let bandwidth = low == high ? 1.0 / 6 : max(step, 0.02, 0.9 * spread * pow(n, -0.2))
        let heights = (0...intervals).map { index in
            let x = Double(index) / Double(intervals)
            return unitSamples.reduce(0.0) { sum, sample in
                let z = (x - sample) / bandwidth
                return sum + exp(-0.5 * z * z)
            }
        }
        let area = zip(heights, heights.dropFirst()).reduce(0.0) { $0 + ($1.0 + $1.1) * 0.5 * step }
        let peak = heights.max()!
        let unitPeak = peak / area * scale
        // A unit-area peak can exceed Double's range. The cloud only needs relative heights in that case.
        let peakDensity = width < 1 && unitPeak > Double.greatestFiniteMagnitude * width ? 1 : unitPeak / width
        return heights.enumerated().map { index, height in
            let fraction = Double(index) / Double(intervals)
            let x = index == intervals ? upper : (lower * scale + fraction * width) / scale
            return CGPoint(x: x, y: (height / peak) * peakDensity)
        }
    }

    fileprivate static func position(_ value: Double, domain: ClosedRange<Double>, width: CGFloat) -> CGFloat {
        let low = domain.lowerBound
        let high = domain.upperBound
        let span = high - low
        guard span > 0 else { return width / 2 }
        let fraction = span.isFinite ? (value - low) / span : (value / 2 - low / 2) / (high / 2 - low / 2)
        return 1 + clampedFraction(fraction) * max(0, width - 2)
    }

    fileprivate func draw(in context: GraphicsContext, width: CGFloat, domain: ClosedRange<Double>, slot: Int) {
        func x(_ value: Double) -> CGFloat { Self.position(value, domain: domain, width: width) }
        let hue = ChartPalette.color(slot)
        let peak = density.map(\.y).max() ?? 0
        let baseline = 22.0
        if peak > 0 {
            var cloud = Path()
            cloud.move(to: CGPoint(x: x(density[0].x), y: baseline))
            for point in density {
                cloud.addLine(to: CGPoint(x: x(point.x), y: baseline - 20 * (point.y / peak)))
            }
            cloud.addLine(to: CGPoint(x: x(density[density.count - 1].x), y: baseline))
            cloud.closeSubpath()
            context.fill(cloud, with: .style(hue.opacity(0.18)))
            context.stroke(cloud, with: .style(hue), lineWidth: 1.25)
        }
        var whiskers = Path()
        whiskers.move(to: CGPoint(x: x(p5), y: 28))
        whiskers.addLine(to: CGPoint(x: x(p25), y: 28))
        whiskers.move(to: CGPoint(x: x(p75), y: 28))
        whiskers.addLine(to: CGPoint(x: x(p95), y: 28))
        for end in [p5, p95] {
            whiskers.move(to: CGPoint(x: x(end), y: 26))
            whiskers.addLine(to: CGPoint(x: x(end), y: 30))
        }
        context.stroke(whiskers, with: .style(hue), lineWidth: 1)
        let box = CGRect(x: x(p25), y: 25, width: x(p75) - x(p25), height: 6)
        context.fill(Path(roundedRect: box, cornerRadius: 2), with: .style(hue.opacity(0.35)))
        var median = Path()
        median.move(to: CGPoint(x: x(p50), y: 24))
        median.addLine(to: CGPoint(x: x(p50), y: 32))
        context.stroke(median, with: .style(hue), lineWidth: 1.25)
        var rain = Path()
        for dot in dots {
            rain.addEllipse(in: CGRect(x: x(dot.x) - 1, y: 34 + dot.y * 7, width: 2, height: 2))
        }
        context.fill(rain, with: .style(hue.opacity(0.65)))
    }
}
