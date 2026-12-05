import Foundation
import Testing

@testable import SheerUI

struct RaincloudTests {
    @Test func descriptorSamplesLargeDistributionsInInputOrder() throws {
        let samples = [Double.nan] + (0..<5000).reversed().map(Double.init) + [.infinity]
        let distribution = try #require(RaincloudDistribution(samples: samples))
        let points = distribution.descriptorPoints(from: samples)
        #expect(points.count == distribution.dots.count)
        #expect(points.first?.x == 2 && points.last?.x == 5001)
        #expect(points.map(\.x) == points.map(\.x).sorted())
        #expect(points.allSatisfy { $0.y == samples[Int($0.x) - 1] })
    }

    @Test func changingOneRowsSamplesReusesTheOtherDistribution() throws {
        let cache = RaincloudDistributions()
        var rows = [Raincloud.Row(name: "First", slot: 0, samples: [1, 3]), .init(name: "Second", slot: 1, samples: [5])]
        let before = cache.distributions(for: rows)
        rows[1].samples.append(7)
        let after = cache.distributions(for: rows)
        #expect(before[0] === after[0])
        #expect(before[1] !== after[1])
        #expect(after[1]?.p50 == 6)
        #expect(cache.distributions(for: []).isEmpty)
    }

    @Test func largeDensityUsesQuantilesAndKeepsFullSampleStatistics() throws {
        let samples = (0...9995).map(Double.init)
        let data = try #require(RaincloudDistribution(samples: samples))
        let quantiles = (0..<2000).map { Double($0) * 5 }
        let reference = try #require(RaincloudDistribution(samples: quantiles))
        #expect(data.count == samples.count && data.p50 == 4997.5 && data.maximum == 9995)
        #expect(zip(data.density, reference.density).allSatisfy { $0.x == $1.x && abs($0.y - $1.y) < 1e-16 })
    }

    @Test func percentilesInterpolateSortedFiniteSamples() throws {
        let data = try #require(RaincloudDistribution(samples: [30, .nan, -10, .infinity, 20, 0, 10]))
        #expect(data.count == 5)
        #expect(data.maximum == 30)
        #expect(data.p5 == -8)
        #expect(data.p25 == 0)
        #expect(data.p50 == 10)
        #expect(data.p75 == 20)
        #expect(abs(data.p95 - 28) < 1e-12)
        #expect(RaincloudDistribution(samples: [.nan, -.infinity]) == nil)
        let singleton = try #require(RaincloudDistribution(samples: [-1]))
        #expect(singleton.p5 == -1 && singleton.p95 == -1)
        let even = try #require(RaincloudDistribution(samples: [8, 1, 2, 4]))
        #expect(even.p50 == 3)
    }

    @Test(arguments: [[0, 1, 2, 3, 4], [-90, -84, -80, 5, 12, 23], [2], [0, 0, 0], [1, 1, 1, 1, 10]] as [[Double]])
    func sampledDensityHasUnitArea(samples: [Double]) throws {
        let data = try #require(RaincloudDistribution(samples: samples))
        #expect(data.density.count == 64)
        #expect(data.density.allSatisfy { $0.y.isFinite && $0.y >= 0 })
        let area = zip(data.density, data.density.dropFirst()).reduce(0.0) { area, pair in
            area + (pair.1.x - pair.0.x) * (pair.1.y + pair.0.y) / 2
        }
        #expect(abs(area - 1) < 1e-12)
    }

    @Test func narrowClusterRemainsTheLargestModeOnTheSampleGrid() throws {
        let samples = [0.0, 10, 10, 10, 10.0001, 10.0001, 100]
        let curve = try #require(RaincloudDistribution(samples: samples)).density
        let mode = try #require(curve.max { $0.y < $1.y })
        #expect(curve.first?.x == 0 && curve.last?.x == 100)
        #expect(abs(mode.x - 10) <= 100.0 / 63)
        #expect(mode.y > 4 * curve[0].y)
    }

    @Test func subnormalDensityPreservesTheShapeAtOrdinaryScale() throws {
        let units = [0.0, 1, 2, 2, 3, 19]
        let tiny = Double.leastNonzeroMagnitude
        let normal = try #require(RaincloudDistribution(samples: units)).density
        let subnormal = try #require(RaincloudDistribution(samples: units.map { $0 * tiny })).density
        let normalPeak = try #require(normal.map(\.y).max())
        let tinyPeak = try #require(subnormal.map(\.y).max())
        #expect(subnormal.first?.x == 0 && subnormal.last?.x == 19 * tiny)
        #expect(tinyPeak.isFinite && tinyPeak > 0)
        for (a, b) in zip(normal, subnormal) {
            #expect(abs(a.y / normalPeak - b.y / tinyPeak) < 1e-12)
        }
    }

    @Test func densityUsesGaussianKernelsWithSilvermanBandwidth() throws {
        let samples = [0.0, 1, 2, 3, 4]
        let bandwidth = 0.9 * (2 / 1.34) * pow(5, -0.2)
        func gaussianSum(_ x: Double) -> Double {
            samples.reduce(0) { $0 + exp(-pow((x - $1) / bandwidth, 2) / 2) }
        }
        let data = try #require(RaincloudDistribution(samples: samples))
        let left = data.density[8]
        let center = data.density[31]
        #expect(abs(left.y / center.y - gaussianSum(left.x) / gaussianSum(center.x)) < 1e-12)
    }

    @Test(arguments: [1, 17, 400, 401, 1_001])
    func jitterAndEvenSubsamplingAreRepeatable(count: Int) throws {
        let samples = (0..<count).map(Double.init)
        let data = try #require(RaincloudDistribution(samples: samples))
        let reordered = try #require(RaincloudDistribution(samples: samples.reversed()))
        #expect(data.dots == reordered.dots)
        #expect(data.dots.count == min(count, 400))
        #expect(data.dots.first?.x == 0)
        #expect(data.dots.last?.x == CGFloat(count - 1))
        #expect(data.dots.allSatisfy { (0..<1).contains($0.y) })
        #expect(Set(data.dots.map(\.y)).count == data.dots.count)
        let stride = Double(count - 1) / Double(max(1, data.dots.count - 1))
        for (index, dot) in data.dots.enumerated() {
            #expect(abs(dot.x - Double(index) * stride) <= 0.5)
        }
    }
}
