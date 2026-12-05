import SwiftUI
import Testing

@testable import SheerUI

struct PartChartTests {
    private func parts(_ values: [Double]) -> [CapacityPart] {
        values.enumerated().map { CapacityPart(name: Text(verbatim: String($0.offset)), slot: $0.offset, value: $0.element) }
    }

    @Test func donutCapsPositiveSectorsAndKeepsZeroRowsInInputOrder() {
        let input = parts([0] + Array(repeating: 2, count: 8) + [1, 0, 3])
        let data = DonutData(parts: input, total: 40)
        #expect(data.sectors.map(\.id) == Array(1...8) + [input.count])
        #expect(data.rows.map(\.id) == Array(0...8) + [10, input.count])
        #expect(data.rows.last?.slot == nil && data.rows.last?.value == 4)
        #expect(data.rows.last?.fraction == 0.1)
        #expect(data.sectors.allSatisfy { $0.value > 0 })
        #expect(abs(data.unused - 0.5) < 1e-12)
        let zero = DonutData(parts: parts([0, 0]), total: nil)
        #expect(zero.sectors.isEmpty && zero.rows.map(\.fraction) == [0, 0])
        let empty = DonutData(parts: [], total: nil)
        #expect(empty.rows.isEmpty && empty.sectors.isEmpty)
    }

    @MainActor @Test func donutStacksBelow420AndDrawsGapsAtTheSharedBoundaries() throws {
        let chart = DonutChart(parts: parts([1, 1, 0])) { $0.formatted() }
            .theme { $0.palette.kinds = [.red, .blue] }
        func render(_ width: CGFloat) throws -> NSBitmapImageRep {
            let renderer = ImageRenderer(content: chart.frame(width: width))
            renderer.scale = 4
            return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        }
        #expect(try render(419).pixelsHigh == 4 * (220 + 8 + 3 * 24))
        let wide = try render(420)
        #expect(wide.pixelsHigh == 4 * 220)
        let gap = (400..<480).filter { wide.colorAt(x: $0, y: 80)?.alphaComponent ?? 0 < 0.1 }
        #expect((5...7).contains(gap.count))
        #expect(wide.colorAt(x: 110 * 4, y: 40 * 4)?.alphaComponent == 0)
        #expect(wide.colorAt(x: 120 * 4, y: 40 * 4)?.alphaComponent == 1)
    }

    @MainActor @Test func donutWithoutLedgerIsASquareRingThatFollowsASharedHighlight() throws {
        func render(highlighting slot: Int?) throws -> NSBitmapImageRep {
            let chart = DonutChart(parts: parts([1, 1]), format: { $0.formatted() }, ledger: false)
                .chartHighlightedSlot(.constant(slot))
                .theme { $0.palette.kinds = [.red, .blue] }
            let renderer = ImageRenderer(content: chart.frame(width: 200))
            renderer.scale = 2
            return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        }
        let plain = try render(highlighting: nil)
        #expect(plain.pixelsHigh == 2 * 200)
        let first = try #require(plain.colorAt(x: 2 * 190, y: 2 * 100))
        #expect(first.alphaComponent == 1)
        let dimmed = try #require(try render(highlighting: 1).colorAt(x: 2 * 190, y: 2 * 100))
        #expect(dimmed != first)
        #expect(try render(highlighting: 0).colorAt(x: 2 * 190, y: 2 * 100) == first)
    }

    @Test func waffleAssignsLargestRemaindersAndBreaksTiesInOrder() {
        let data = WaffleData(parts: parts([40.7, 20.2, 9.8]), total: 100)
        #expect(data.dots.count == 100)
        #expect(data.dots[0..<41].allSatisfy { $0 == 0 })
        #expect(data.dots[41..<61].allSatisfy { $0 == 1 })
        #expect(data.dots[61..<71].allSatisfy { $0 == 2 })
        #expect(data.dots[71..<100].allSatisfy { $0 == nil })
        let tied = WaffleData(parts: parts([1, 1, 1]), total: 3)
        #expect(tied.dots[33] == 0 && tied.dots[34] == 1 && tied.dots[67] == 2)
    }

    @Test func waffleKeepsTinyPartsVisibleAndTheLedgerProportional() {
        let data = WaffleData(parts: parts([99.8, 0.1, 0.1]), total: 100)
        #expect(data.dots.prefix(98).allSatisfy { $0 == 0 })
        #expect(data.dots.suffix(2) == [1, 2])
        #expect(data.segments[1].fraction == 0.001)
        let sparse = WaffleData(parts: parts([0.01]), total: 100)
        #expect(sparse.dots[0] == 0 && sparse.dots.dropFirst().allSatisfy { $0 == nil })
    }

    @Test func waffleFoldsOtherBeforeAllocatingDots() {
        let data = WaffleData(parts: parts([0] + Array(repeating: 2, count: 8) + [0.125, 0.125, 0.25]), total: 100)
        #expect(data.segments.map(\.slot) == [1, 2, 3, 4, 5, 6, 7, 8, nil])
        #expect(data.segments.last?.value == 0.5)
        #expect(data.dots[15..<18] == [7, 8, nil])
    }

    @Test func waffleHandlesEmptyAndOverCapacityTotals() {
        let empty = WaffleData(parts: parts([0, -1, .nan, .infinity]), total: 0)
        #expect(empty.segments.isEmpty && empty.dots == Array(repeating: nil, count: 100))
        for value in [1.0, .greatestFiniteMagnitude] {
            let data = WaffleData(parts: parts([value, value]), total: value)
            #expect(data.segments.map(\.fraction) == [0.5, 0.5])
            #expect(data.dots[49] == 0 && data.dots[50] == 1 && data.dots.last == 1)
        }
    }

    @Test(arguments: [0.0, -4, .infinity, -.infinity, .nan, .greatestFiniteMagnitude])
    func largePartsFillTheCapacityAndWaffleEvenWhenOtherOverflows(total: Double) throws {
        let large = Double.greatestFiniteMagnitude
        let input = parts(Array(repeating: large, count: 10))
        let data = WaffleData(parts: input, total: total)
        let other = try #require(data.segments.last)
        #expect(other.slot == nil && other.exceedsFiniteRange && other.value.isFinite)
        #expect(abs(other.fraction - 0.2) < 1e-15)
        #expect(data.dots.filter { $0 == 8 }.count == 20)
        #expect(data.dots.allSatisfy { $0 != nil })
        let hidden = WaffleData(parts: input, total: total, hiding: [1, 9])
        #expect(hidden.segments.map(\.id) == [0, 2, 3, 4, 5, 6, 7, 10])
        #expect(hidden.segments.last?.value == large)
        #expect(hidden.segments.last?.exceedsFiniteRange == false)
        #expect(hidden.dots.filter { $0 == nil }.count == 20)
    }

    @Test func subnormalPartsRetainTheirRelativeSizes() {
        let tiny = Double.leastNonzeroMagnitude
        let data = WaffleData(parts: parts([tiny, 3 * tiny]), total: .nan)
        #expect(data.segments.map(\.fraction) == [0.25, 0.75])
        #expect(data.dots.filter { $0 == 0 }.count == 25)
    }

    @MainActor @Test func cachedLayoutRebuildsOnlyWhenItsInputChanges() {
        let cache = ChartLayoutCache<CGFloat, Int>()
        var builds = 0
        func layout(_ width: CGFloat) -> Int {
            cache.value(for: width) {
                builds += 1
                return builds
            }
        }
        let buildsByWidth = [80, 80, 120, 120].map(layout)
        #expect(buildsByWidth == [1, 1, 2, 2])
    }

    @Test(arguments: [
        (0.0, 1.0, 0.2), (0.007, 0.01, 0.002), (0.1, 0.2, 0.05), (1.0, 2.0, 0.5),
        (2.0, 5.0, 1.0), (5.0, 10.0, 2.0), (10.0, 20.0, 5.0), (48.0, 50.0, 10.0), (201.0, 500.0, 100.0)
    ])
    func divergingScaleUsesTheNextStep(peak: Double, edge: Double, step: Double) {
        let scale = DivergingScale(peak: peak)
        #expect(scale.limit == edge)
        #expect(scale.limit / Double(scale.guideCount) == step)
    }

    @Test func sparkbarMapsBothEdgesAndGuttersToTheirTimeBuckets() {
        let locations: [CGFloat] = [-1, 0, 19.9, 20, 39.9, 40, 60, 61]
        #expect(locations.map { SparkbarBucket.index(at: $0, width: 60, count: 3, gap: 0) } == [nil, 0, 0, 1, 1, 2, 2, nil])
        #expect(SparkbarBucket.index(at: 7, width: 22, count: 3, gap: 2) == 1)
        #expect(SparkbarBucket.index(at: 0, width: 0, count: 3, gap: 0) == nil)
        #expect(SparkbarBucket.index(at: 1, width: 20, count: 0, gap: 0) == nil)
    }

    @MainActor @Test func fullSparkbarSpreadsBucketsBetweenTheAxisAndTrailingLabels() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let chart = Sparkbar(counts: [2, 2, 2], domain: start...start.addingTimeInterval(60), height: 100)
            .theme { $0.palette.kinds = [.red] }
        let image = try #require(ImageRenderer(content: chart.frame(width: 320)).cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        let red = (0..<image.width).filter { x in
            guard let color = bitmap.colorAt(x: x, y: 30)?.usingColorSpace(.deviceRGB) else { return false }
            return color.redComponent > color.greenComponent + 0.5 && color.alphaComponent > 0.9
        }
        #expect(image.height == 100)
        #expect(red.first == 0 && red.count > 290 && red.count < 315)
        let gaps = zip(red, red.dropFirst()).map { $1 - $0 - 1 }.filter { $0 > 0 }
        #expect(gaps == [2, 2])
        #expect((0..<image.width).contains { bitmap.colorAt(x: $0, y: 92)?.alphaComponent ?? 0 > 0 })
    }

    @MainActor @Test(arguments: ["Low", String(repeating: "Long name ", count: 8)], [LayoutDirection.leftToRight, .rightToLeft])
    func rankingBarsShareANameColumnAndScaleToTheLargestRow(name: String, direction: LayoutDirection) throws {
        let rows = [
            RankedBars.Row(name: Text(verbatim: name), value: Text("30"), fraction: 0.3, slot: 0),
            RankedBars.Row(name: "A", value: Text("60"), fraction: 0.6, slot: 0)
        ]
        let width = 320
        let view = RankedBars(rows: rows).frame(width: CGFloat(width))
            .theme { $0.palette.kinds = [.red] }
            .environment(\.layoutDirection, direction)
        let pixels = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: view).cgImage))
        func bar(at y: Int) -> [Int] {
            (0..<width).filter { leading in
                let x = direction == .leftToRight ? leading : width - 1 - leading
                guard let color = pixels.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { return false }
                return color.redComponent > color.greenComponent + 0.5 && color.alphaComponent > 0.5
            }
        }
        #expect(pixels.pixelsHigh == 28 + 4 + 28)
        let first = bar(at: 14)
        let second = bar(at: 46)
        let nameWidth = try #require(ImageRenderer(content: Text(verbatim: name).textRole(.rowMeta).fixedSize()).nsImage).size.width
        let leading = try #require(first.first)
        #expect(abs(CGFloat(leading) - min(nameWidth, CGFloat(width) * 0.4) - Metrics.space8) <= 1)
        #expect(first.first == second.first)
        #expect(abs(2 * first.count - second.count) <= 2)
        #expect(second.count > width / 3)
    }

    @MainActor @Test(arguments: ["Item", String(repeating: "Long name ", count: 8)])
    func twoRankingColumnsFitWideHostsAndCollapseInNarrowHosts(name: String) throws {
        let rows = (0..<5).map { RankedBars.Row(name: Text(verbatim: name), value: Text($0, format: .number), fraction: 0.5, slot: $0) }
        func height(_ width: CGFloat, columns: Int) throws -> Int {
            try #require(ImageRenderer(content: RankedBars(rows: rows, columns: columns).frame(width: width)).cgImage).height
        }
        #expect(try height(240, columns: 2) == height(240, columns: 1))
        #expect(try height(600, columns: 2) < height(600, columns: 1))
    }

    @Test func sparkbarStacksInSlotOrderWithoutChangingTheBucketCount() {
        let stack = SparkbarBucket(count: 7, slots: [2, 0, 4, -1])
        #expect(stack.segments.map(\.slot) == [0, 2, nil])
        #expect(stack.segments.map(\.count) == [2, 4, 1])
        let capped = SparkbarBucket(count: 4, slots: [1, .max, 1])
        #expect(capped.segments.map(\.slot) == [0, 1])
        #expect(capped.segments.map(\.count) == [1, 3])
        #expect(SparkbarBucket(count: 4, slots: nil).segments.map(\.slot) == [0])
        #expect(SparkbarBucket(count: 4, slots: []).segments.map(\.slot) == [nil])
        #expect(SparkbarBucket(count: -1, slots: [.max]).segments.isEmpty)
    }

    @MainActor @Test func waffleRendersFilledAndEmptyDotsAtTheSamePitch() throws {
        let view = Waffle(parts: parts([1]), total: 100) { $0.formatted() }
            .frame(width: 200)
            .theme { $0.palette.ink = .black }
        let image = try #require(ImageRenderer(content: view).cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        #expect(image.height > 200)
        for row in 0..<10 {
            for column in 0..<10 {
                let color = try #require(bitmap.colorAt(x: 10 + column * 20, y: 10 + row * 20))
                let alpha = row == 0 && column == 0 ? 1.0 : 0.06
                #expect(abs(color.alphaComponent - alpha) < 0.01)
            }
        }
    }

    @MainActor @Test func waffleStacksBelow480AndCentersTheLedgerBesideTheDotsAtWiderWidths() throws {
        func render(width: CGFloat, height: CGFloat? = nil) throws -> NSBitmapImageRep {
            let view = Waffle(parts: parts([1]), total: 2) { $0.formatted() }
                .frame(width: width, height: height)
                .theme { $0.palette.kinds = [.red] }
            let renderer = ImageRenderer(content: view.environment(\.displayScale, 1).environment(\.colorScheme, .light))
            renderer.scale = 1
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            try #require(bitmap.pixelsWide == Int(width))
            return bitmap
        }
        #expect(try render(width: 479).pixelsHigh == 220 + 8 + 24)
        let threshold = try render(width: 480)
        #expect(threshold.pixelsHigh == 220)
        #expect((220..<268).allSatisfy { threshold.colorAt(x: $0, y: 110)?.alphaComponent ?? 0 < 0.1 })
        #expect(threshold.colorAt(x: 271, y: 110)?.alphaComponent == 1)
        let wide = try render(width: 1240)
        #expect(wide.pixelsHigh == 220)
        #expect(wide.colorAt(x: 11, y: 11)?.alphaComponent == 1)
        #expect(wide.colorAt(x: 553, y: 110)?.alphaComponent == 1)
        #expect(wide.colorAt(x: 553, y: 11)?.alphaComponent == 0)
        #expect((220..<550).allSatisfy { wide.colorAt(x: $0, y: 110)?.alphaComponent ?? 0 < 0.1 })
        #expect((910..<1240).allSatisfy { wide.colorAt(x: $0, y: 110)?.alphaComponent == 0 })
        let short = try render(width: 480, height: 100)
        #expect(short.colorAt(x: 5, y: 5)?.alphaComponent == 1)
        #expect(short.colorAt(x: 105, y: 5)?.alphaComponent == 0)
    }

    @MainActor @Test(arguments: [CGFloat(80), 320])
    func stackedWaffleKeepsAllTenColumnsAboveATallLedger(width: CGFloat) throws {
        let side = min(width, 120)
        let waffle = Waffle(parts: parts(Array(repeating: 1, count: 8)), total: 8) { $0.formatted() }
        let renderer = ImageRenderer(content: waffle)
        renderer.proposedSize = ProposedViewSize(width: width, height: 160)
        #expect(try #require(renderer.cgImage).height == Int(side) + 8 + 8 * 24 + 7 * 8)
        let chart = waffle.frame(width: width, height: 160).clipped()
        let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: chart).cgImage))
        let pitch = side / 10
        for column in 0..<10 {
            let x = Int((CGFloat(column) + 0.5) * pitch)
            #expect(bitmap.colorAt(x: x, y: Int(pitch / 2))?.alphaComponent ?? 0 > 0.95)
            #expect(bitmap.colorAt(x: x, y: Int(side - pitch / 2))?.alphaComponent ?? 0 > 0.95)
        }
        let empty = Waffle(parts: [], total: 1) { $0.formatted() }.frame(width: width)
        #expect(try #require(ImageRenderer(content: empty).cgImage).height == Int(min(width, 220)))
    }

    @MainActor @Test func capacityLegendWrapsIntoAtMostFourColumns() throws {
        let input = parts(Array(repeating: 1, count: 8))
        func height(_ width: CGFloat, parts: [CapacityPart]) throws -> Int {
            let view = CapacityLegend(parts: parts) { $0.formatted() }.frame(width: width)
            return try #require(ImageRenderer(content: view).cgImage).height
        }
        let row = try height(240, parts: Array(input.prefix(1)))
        #expect(row == 24)
        for (width, rows) in [(240.0, 8), (535, 8), (536, 4), (812, 3), (1240, 2), (1600, 2)] {
            #expect(try height(width, parts: input) == rows * row + (rows - 1) * 8)
        }
    }

    @MainActor @Test func capacityLegendFillsTheFirstRowBeforeStartingTheSecond() throws {
        let input = parts([1, 1, 1, 1, 1])
        let view = CapacityLegend(parts: input) { $0.formatted() }
            .frame(width: 1240)
            .theme { $0.palette.kinds = [.red, .blue, .blue, .blue, .blue] }
        let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: view).cgImage))
        let first = try #require(bitmap.colorAt(x: 3, y: 12)?.usingColorSpace(.deviceRGB))
        let second = try #require(bitmap.colorAt(x: 279, y: 12)?.usingColorSpace(.deviceRGB))
        let fifth = try #require(bitmap.colorAt(x: 3, y: 44)?.usingColorSpace(.deviceRGB))
        #expect(first.redComponent > first.blueComponent)
        #expect(second.blueComponent > second.redComponent)
        #expect(fifth.blueComponent > fifth.redComponent)
    }

    @MainActor @Test(arguments: [CGFloat(120), 218])
    func aLongCapacityLegendEntryFitsANarrowHost(width: CGFloat) throws {
        let part = CapacityPart(name: Text(verbatim: String(repeating: "Long name ", count: 20)), slot: 0, value: 1)
        var textBounds: [CGRect] = []
        var truncation: [Bool] = []
        let view = CapacityLegend(parts: [part]) { _ in "1 MB" }
            .frame(width: width)
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { geometry in
                    let _ = truncation = layouts.map { $0.layout.isTruncated }
                    let _ =
                        textBounds = layouts.compactMap { text in
                            let origin = geometry[text.origin]
                            return text.layout.first?.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y)
                        }
                    Color.clear
                }
            }
        let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: view.padding(.trailing, 140)).cgImage))
        #expect(
            (Int(width)..<bitmap.pixelsWide).allSatisfy { x in
                (0..<bitmap.pixelsHigh).allSatisfy { y in bitmap.colorAt(x: x, y: y)?.alphaComponent == 0 }
            })
        #expect(truncation == [true, false])
        #expect(textBounds.count == 2)
        #expect(textBounds.allSatisfy { $0.minX >= 0 && $0.maxX <= width })
    }

    @MainActor @Test func meterAndShareBarUseTheAccentUnlessAWarningOrSlotIsRequested() throws {
        func fill(_ view: some View) throws -> NSColor {
            let bar = view.frame(width: 90).theme {
                $0.palette.accent = .red
                $0.palette.warning = Color(red: 0, green: 1, blue: 0)
                $0.palette.kinds = [.blue]
            }
            let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: bar).cgImage))
            return try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.deviceRGB))
        }
        #expect(try fill(Meter(value: 1)).redComponent > 0.9)
        #expect(try fill(ShareBar(fraction: 1)).redComponent > 0.9)
        #expect(try fill(Meter(value: 1, warning: true)).greenComponent > 0.9)
        #expect(try fill(ShareBar(fraction: 1, slot: 0)).blueComponent > 0.9)
    }

    @MainActor @Test func hidingASeriesUpdatesTheMeterMarksAndLedgersTogether() throws {
        let parts = [CapacityPart(name: "First", slot: 5, value: 20), CapacityPart(name: "Second", slot: 5, value: 30)]
        let rows = parts.map { RankedBars.Row(name: $0.name, value: Text($0.value, format: .number), fraction: $0.value / 100, slot: $0.slot) }
        func pixels(_ view: some View) throws -> Data {
            let image = try #require(ImageRenderer(content: view.frame(width: 220)).cgImage)
            return try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        }
        let forms = [
            (AnyView(Meter(value: 0.5)), AnyView(Meter(value: 0))),
            (AnyView(ShareBar(fraction: 0.5, slot: 5)), AnyView(ShareBar(fraction: 0, slot: 5))),
            (AnyView(RankedBars(rows: rows, limit: 1)), AnyView(RankedBars(rows: Array(rows.dropFirst()), limit: 1))),
            (AnyView(CapacityBar(parts: parts, total: 100)), AnyView(CapacityBar(parts: Array(parts.dropFirst()), total: 100))),
            (AnyView(CapacityLegend(parts: parts) { $0.formatted() }), AnyView(CapacityLegend(parts: Array(parts.dropFirst())) { $0.formatted() })),
            (AnyView(Waffle(parts: parts, total: 100) { $0.formatted() }), AnyView(Waffle(parts: Array(parts.dropFirst()), total: 100) { $0.formatted() }))
        ]
        for (form, reference) in forms {
            let filtered = try pixels(form.environment(\.chartHiddenSeries, [0]))
            #expect(try filtered == pixels(reference))
            #expect(try filtered != pixels(form))
        }
    }

    @MainActor @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func divergingBarsMeetAtOneAxisAcrossDifferentLabelWidths(direction: LayoutDirection) throws {
        let rows = [
            DivergingBars.Row(name: "A longer name", left: 2, right: 0, slot: 0),
            DivergingBars.Row(name: Text(verbatim: "B"), left: 0, right: 4, slot: 0)
        ]
        let view = DivergingBars(rows: rows) { $0.formatted() }
            .frame(width: 300)
            .theme { $0.palette.kinds = [.red] }
            .environment(\.layoutDirection, direction)
        let image = try #require(ImageRenderer(content: view).cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        #expect(image.height == 56)
        func barColumns(y: Int) -> [Int] {
            (0..<image.width).filter { x in
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { return false }
                return color.alphaComponent > 0.9 && color.redComponent > color.greenComponent + 0.4
            }
        }
        let left = barColumns(y: 14)
        let right = barColumns(y: 42)
        let lastLeft = try #require(left.last)
        let firstRight = try #require(right.first)
        #expect((1...3).contains(firstRight - lastLeft))
        #expect(abs(2 * left.count - right.count) <= 3)
    }

    @MainActor @Test func sparkbarRendersSparseBucketsOnOneBaseline() throws {
        let view = Sparkbar(counts: [0, 2, 4], slots: [[], [1, 1], [0, 4]]).frame(width: 22)
        let image = try #require(ImageRenderer(content: view).cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        #expect(image.height == 24)
        for (x, height) in [(3, 1), (6, 0), (7, 0), (11, 12), (19, 24)] {
            let filled = (0..<24).filter { (bitmap.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0 }
            #expect(filled == Array((24 - height)..<24))
        }
        #expect(bitmap.colorAt(x: 11, y: 15) == bitmap.colorAt(x: 19, y: 15))
        #expect(bitmap.colorAt(x: 11, y: 15) != bitmap.colorAt(x: 11, y: 22))
    }
}
