import SwiftUI

struct ChartPathSample {
    var x: CGFloat
    var start: Double
    var end: Double
    let value: Double
    let run: Int
    var dot = false
}

struct ChartSeriesPath {
    private struct Bucket: Hashable {
        let column: Int
        let run: Int
    }

    private let width: CGFloat
    private let capacity: Int
    private var sampledCurves: [Int: ChartCurve] = [:]
    private var peaks: [Bucket: Double] = [:]
    private(set) var line = Path()
    private(set) var area = Path()
    private(set) var dots = Path()

    init(samples: [ChartPathSample], width: CGFloat, filled: Bool, stepped: Bool = false, radius: CGFloat, peakIndex: Int? = nil, y: (Double) -> CGFloat) {
        self.width = width
        capacity = Int(max(0, width / 2))
        guard capacity > 0, !samples.isEmpty else { return }
        let vertices = reduced(samples, peakIndex: peakIndex)
        var first = 0
        while first < vertices.count {
            var end = first + 1
            while end < vertices.count, vertices[end].run == vertices[first].run { end += 1 }
            let run = vertices[first..<end]
            let upper = run.map { CGPoint(x: $0.x, y: y($0.end)) }
            let curve = ChartCurve(points: upper, stepped: stepped)
            if vertices.count < samples.count { sampledCurves[vertices[first].run] = curve }
            if run.count > 1 {
                var edge = Path()
                edge.move(to: upper[0])
                curve.append(to: &edge)
                line.addPath(edge)
                if filled {
                    let lower = run.reversed().map { CGPoint(x: $0.x, y: y($0.start)) }
                    edge.addLine(to: lower[0])
                    ChartCurve(points: lower, stepped: false).append(to: &edge)
                    edge.closeSubpath()
                    area.addPath(edge)
                }
            }
            for (sample, point) in zip(run, upper) where sample.dot || run.count == 1 {
                dots.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius))
            }
            first = end
        }
    }

    private func column(at x: CGFloat) -> Int {
        min(capacity - 1, max(0, Int(x / width * CGFloat(capacity))))
    }

    func peak(at x: CGFloat, run: Int) -> Double? {
        guard !peaks.isEmpty else { return nil }
        return peaks[Bucket(column: column(at: x), run: run)]
    }

    func sampledY(at x: CGFloat, run: Int) -> CGFloat? {
        sampledCurves[run]?.y(at: x)
    }

    private mutating func reduced(_ samples: [ChartPathSample], peakIndex: Int?) -> [ChartPathSample] {
        var result: [ChartPathSample] = []
        result.reserveCapacity(min(capacity, samples.count))
        var i = 0
        while i < samples.count {
            let start = i
            let column = column(at: samples[i].x)
            var best = samples[i]
            var bestCount = 0
            repeat {
                var mean = samples[i]
                var peak = mean.value
                let first = i
                i += 1
                while i < samples.count, samples[i].run == mean.run, self.column(at: samples[i].x) == column {
                    let sample = samples[i]
                    let n = Double(i - first + 1)
                    mean.x += (sample.x - mean.x) / n
                    mean.start += (sample.start - mean.start) / n
                    mean.end += (sample.end - mean.end) / n
                    mean.dot = mean.dot || sample.dot
                    peak = max(peak, sample.value)
                    i += 1
                }
                if i - first > 1 { peaks[Bucket(column: column, run: mean.run)] = peak }
                if i - first > bestCount {
                    bestCount = i - first
                    let startsRun = first == 0 || samples[first - 1].run != mean.run
                    let endsRun = i == samples.count || samples[i].run != mean.run
                    if startsRun != endsRun { mean.x = startsRun ? samples[first].x : samples[i - 1].x }
                    best = mean
                }
            } while i < samples.count && self.column(at: samples[i].x) == column
            guard let peakIndex, (start..<i).contains(peakIndex) else {
                result.append(best)
                continue
            }
            let peak = samples[peakIndex]
            if peak.x == best.x, peak.run == best.run {
                result.append(peak)
            } else {
                let increasing = samples[start].x <= samples[i - 1].x
                let peakFirst = peak.run == best.run ? (increasing ? peak.x < best.x : peak.x > best.x) : peak.run < best.run
                result.append(contentsOf: peakFirst ? [peak, best] : [best, peak])
            }
        }
        return result
    }

    func draw(in context: GraphicsContext, hue: AnyShapeStyle, opacity: Double, stroke: StrokeStyle) {
        context.fill(area, with: .style(hue.opacity(opacity)))
        context.stroke(line, with: .style(hue), style: stroke)
        context.fill(dots, with: .style(hue))
    }
}

private struct ChartCurve {
    let points: [CGPoint]
    let stepped: Bool
    let slopes: [CGFloat]

    init(points: [CGPoint], stepped: Bool) {
        self.points = points
        self.stepped = stepped
        guard !stepped, points.count > 2 else {
            slopes = []
            return
        }
        func secant(_ i: Int) -> CGFloat {
            let dx = points[i + 1].x - points[i].x
            return dx == 0 ? 0 : (points[i + 1].y - points[i].y) / dx
        }
        var slopes = Array(repeating: CGFloat.zero, count: points.count)
        for i in 1..<(points.count - 1) {
            let a = secant(i - 1)
            let b = secant(i)
            let span = points[i + 1].x - points[i - 1].x
            if a * b > 0, span != 0 {
                let weighted = (a * (points[i + 1].x - points[i].x) + b * (points[i].x - points[i - 1].x)) / span
                slopes[i] = (a > 0 ? 1 : -1) * min(2 * abs(a), 2 * abs(b), abs(weighted))
            }
        }
        let last = points.count - 1
        slopes[0] = (3 * secant(0) - slopes[1]) / 2
        slopes[last] = (3 * secant(last - 1) - slopes[last - 1]) / 2
        self.slopes = slopes
    }

    private func controls(endingAt i: Int) -> (CGPoint, CGPoint) {
        let a = points[i - 1]
        let b = points[i]
        let dx = (b.x - a.x) / 3
        return (CGPoint(x: a.x + dx, y: a.y + dx * slopes[i - 1]), CGPoint(x: b.x - dx, y: b.y - dx * slopes[i]))
    }

    func append(to path: inout Path) {
        for i in 1..<points.count {
            let point = points[i]
            if stepped { path.addLine(to: CGPoint(x: point.x, y: points[i - 1].y)) }
            if slopes.isEmpty {
                path.addLine(to: point)
            } else {
                let (first, second) = controls(endingAt: i)
                path.addCurve(to: point, control1: first, control2: second)
            }
        }
    }

    func y(at x: CGFloat) -> CGFloat {
        let last = points.count - 1
        let rising = points[0].x <= points[last].x
        var low = 0
        var high = points.count
        while low < high {
            let mid = low + (high - low) / 2
            if rising ? points[mid].x < x : points[mid].x > x { low = mid + 1 } else { high = mid }
        }
        guard low > 0 else { return points[0].y }
        guard low <= last else { return points[last].y }
        let a = points[low - 1]
        let b = points[low]
        if b.x == x { return b.y }
        if stepped { return a.y }
        let t = (x - a.x) / (b.x - a.x)
        let u = 1 - t
        guard !slopes.isEmpty else { return u * a.y + t * b.y }
        let (first, second) = controls(endingAt: low)
        return u * u * u * a.y + 3 * u * u * t * first.y + 3 * u * t * t * second.y + t * t * t * b.y
    }
}
