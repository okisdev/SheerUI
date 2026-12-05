import SwiftUI
import Testing

@testable import SheerUI

struct ScatterTests {
    @MainActor @Test func tenThousandPointsOnlyFormatAxisTicksDuringRendering() throws {
        let points = (0..<10_000).map { index in
            Scatter.Point(id: index, name: "Point", slot: 0, x: -Double(index + 1), y: Double(index + 1))
        }
        var formatted: [Double] = []
        let format: (Double) -> String = { value in
            formatted.append(value)
            return String(value)
        }
        let chart = Scatter(points: points, x: "X", y: "Y", xFormat: format, yFormat: format, logX: true)
        let renderer = ImageRenderer(content: chart.frame(width: 360, height: 180).environment(\.accessibilityEnabled, true))
        _ = try #require(renderer.cgImage)
        #expect(!formatted.isEmpty)
        #expect(formatted.count < 100)
        #expect(formatted.allSatisfy { $0 >= 0 })
    }

    @MainActor @Test func repeatedMarkBodiesReuseTheProjectedIndex() throws {
        let coordinates = [CGPoint(x: 10, y: 10), CGPoint(x: 20, y: 20)]
        var projections = 0
        var colors: [Int] = []
        func marks(
            _ slot: Int, width: CGFloat = 80, hidden: Set<Int> = [], centers: [CGPoint?]? = nil, direction: LayoutDirection = .leftToRight
        ) -> ScatterMarks {
            ScatterMarks(
                input: .init(
                    coordinates: centers ?? coordinates, hidden: hidden, size: CGSize(width: width, height: 40), logX: false, logY: false,
                    direction: direction),
                project: { point in
                    projections += 1
                    return point
                },
                slot: { _ in
                    colors.append(slot)
                    return slot
                }, label: { _ in Text("Point") })
        }
        let renderer = ImageRenderer(content: marks(0))
        _ = try #require(renderer.cgImage)
        #expect(projections == 2)
        for slot in 1...3 {
            renderer.content = marks(slot)
            _ = try #require(renderer.cgImage)
            #expect(colors.last == slot)
            #expect(projections == 2)
        }
        renderer.content = marks(0, width: 90)
        _ = try #require(renderer.cgImage)
        #expect(projections == 4)
        renderer.content = marks(0, width: 90, hidden: [0])
        _ = try #require(renderer.cgImage)
        #expect(projections == 5)
        renderer.content = marks(0, width: 90, hidden: [0], centers: [.zero, CGPoint(x: 30, y: 20)])
        _ = try #require(renderer.cgImage)
        #expect(projections == 6)
        renderer.content = marks(0, width: 90, hidden: [0], centers: [.zero, CGPoint(x: 30, y: 20)], direction: .rightToLeft)
        _ = try #require(renderer.cgImage)
        #expect(projections == 7)
    }

    @Test func logTicksSpanFractionalAndWholeDecades() {
        let axis = ScatterAxis(values: [0.013, 35], logarithmic: true)
        #expect(axis.domain == 0.01...100)
        #expect(axis.ticks == [0.01, 0.1, 1, 10, 100])
        #expect(ScatterAxis(values: [0.01, 1], logarithmic: true).ticks == [0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1])
        #expect(ScatterAxis(values: [1e-4, 1e4], logarithmic: true).ticks == [1e-4, 1e-2, 1, 100, 1e4])
        let wide = ScatterAxis(values: [.leastNonzeroMagnitude, .greatestFiniteMagnitude], logarithmic: true)
        #expect((2...8).contains(wide.ticks.count))
        #expect(wide.ticks.allSatisfy(wide.domain.contains))
    }

    @Test func onlyNonpositiveLogValuesUseTheFloor() {
        let axis = ScatterAxis(values: [-8, 0, 0.2, 3], logarithmic: true)
        #expect(axis.domain.lowerBound == 0.1)
        for value in [-8.0, 0] {
            #expect(axis.isFloored(value))
            #expect(axis.plotted(value) == 0.1)
        }
        #expect(!axis.isFloored(0.2))
        #expect(axis.plotted(0.2) == 0.2)
        let linear = ScatterAxis(values: [-8, 0, 3], logarithmic: false)
        #expect(linear.domain == -8...3)
        #expect(!linear.isFloored(-8))
        #expect(linear.plotted(-8) == -8)
        #expect(linear.ticks == ChartAxes.valueTicks(in: -8...3))
    }

    @Test func emptyAndConstantAxesHaveUsableDomains() {
        for values: [Double] in [[], [0, -2], [.nan, .infinity]] {
            let axis = ScatterAxis(values: values, logarithmic: true)
            #expect(axis.domain == 1...10)
            #expect(axis.ticks == [1, 2, 5, 10])
            #expect(axis.plotted(0) == 1)
        }
        #expect(ScatterAxis(values: [10], logarithmic: true).domain == 10...100)
        let linear = ScatterAxis(values: [-42], logarithmic: false)
        #expect(linear.domain.lowerBound < -42 && linear.domain.upperBound > -42)
    }

    @MainActor @Test func hoverUsesNearestCenterWithinTwelveScreenPoints() {
        let points: [CGPoint?] = [nil, CGPoint(x: 10, y: 10), CGPoint(x: 14, y: 15)]
        let index = ScatterSpatialIndex(points)
        #expect(index.nearest(to: CGPoint(x: 14, y: 11)) == 2)
        #expect(index.nearest(to: CGPoint(x: 10, y: -2)) == 1)
        #expect(index.nearest(to: CGPoint(x: 10, y: -2.1)) == nil)
        #expect(index.nearest(to: CGPoint(x: 1, y: 1)) == nil)
        #expect(ScatterSpatialIndex([]).nearest(to: .zero) == nil)
    }

    @Test func shuffledCentersAndTiesUseTheOriginalPointIndex() {
        let centers = [CGPoint(x: 100, y: 0), CGPoint(x: 12, y: 5), nil, CGPoint(x: -12, y: 5), CGPoint(x: 0, y: 30)]
        let index = ScatterSpatialIndex(centers)
        #expect(index.nearest(to: CGPoint(x: 0, y: 5)) == 3)
        #expect(index.nearest(to: CGPoint(x: 95, y: 0)) == 0)
        #expect(index.nearest(to: CGPoint(x: -25, y: 5)) == nil)
    }

    @MainActor @Test func concreteAndHeterogeneousIDsWorkWithBothAxisTitleForms() {
        let id = UUID()
        let typed = Scatter.Point(id: id, name: "Point", slot: 7, x: 0, y: 1)
        let same: UUID = typed.id
        #expect(same == id)
        _ = Scatter(points: [typed], x: "X", y: "Y", xFormat: String.init(describing:), yFormat: String.init(describing:))
        _ = Scatter(points: [], x: Text("X"), y: Text("Y"), xFormat: String.init(describing:), yFormat: String.init(describing:))
        _ = Scatter(
            points: [.init(id: 1, name: "A", slot: 2, x: 0, y: 0), .init(id: "two", name: "B", slot: 2, x: 1, y: 1)], x: "X", y: "Y",
            xFormat: String.init(describing:), yFormat: String.init(describing:))
    }
}
