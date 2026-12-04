import Foundation
import Testing

@testable import SheerUI

struct ChartAxesTests {
    @Test func zeroValueTicksSkipTheCallerFormatter() {
        let ticks = ChartAxes.valueTicks(in: -9...9)
        let labels = ticks.map { ChartAxes.valueLabel($0) { "\($0) ms" } }
        #expect(labels == ["-5.0 ms", "0", "5.0 ms"])
        #expect(ChartAxes.valueLabel(-0.0) { _ in "zero" } == "0")
    }

    @Test func valueTicksCoverOrdinaryFractionalAndMirroredScales() {
        #expect(ChartAxes.valueTicks(in: 0...12) == [0, 5, 10])
        #expect(ChartAxes.valueTicks(in: -9...9) == [-5, 0, 5])
        #expect(ChartAxes.valueTicks(in: -1...0) == [-1, -0.5, 0])
        #expect(ChartAxes.valueTicks(in: 0...0.006) == [0, 0.0025, 0.005])
        let limit = Double.greatestFiniteMagnitude
        let extremes = ChartAxes.valueTicks(in: -limit...limit)
        #expect(extremes.count == 3 && extremes.allSatisfy(\.isFinite))
        #expect(ChartAxes.valueTicks(in: 0...17_179_869_184, valueScale: .decimal) == [0, 5e9, 1e10])
    }

    @Test(arguments: [
        (1_024, 1_024, [0, 256, 512, 768, 1_024]),
        (700, 1_048_576, [0, 128, 256, 384, 512, 640]),
        (768, 1_048_576, [0, 256, 512, 768]),
        (5, 1_073_741_824, [0, 1, 2, 3, 4, 5]),
        (6, 1_073_741_824, [0, 2, 4, 6]),
        (16, 1_073_741_824, [0, 4, 8, 12, 16]),
        (100, 1_073_741_824, [0, 32, 64, 96]),
        (20, 1_073_741_824, [0, 4, 8, 12, 16, 20])
    ])
    func binaryValueTicksUsePowerOfTwoSteps(span: Int, unit: Int, expected: [Int]) {
        #expect(ChartAxes.valueTicks(in: 0...Double(span * unit), valueScale: .binary) == expected.map { Double($0 * unit) })
    }

    @Test func binaryValueTicksStayWithinFractionalAndMirroredDomains() {
        #expect(ChartAxes.valueTicks(in: 0.1...3.9, valueScale: .binary) == [1, 2, 3])
        #expect(ChartAxes.valueTicks(in: 0.5...6.5, valueScale: .binary) == [1, 2, 3, 4, 5, 6])
        #expect(ChartAxes.valueTicks(in: -1.25...0.25, valueScale: .binary) == [-1, 0])
        #expect(ChartAxes.valueTicks(in: 2...2, valueScale: .binary) == [2])
        let limit = Double.greatestFiniteMagnitude
        let ticks = ChartAxes.valueTicks(in: -limit...limit, valueScale: .binary)
        #expect(ticks.count >= 3 && ticks.allSatisfy(\.isFinite))
    }

    @Test(arguments: [0.1...0.9, 0...0.5, -0.5...0.5])
    func sparseBinaryDomainsUseDecimalTicks(domain: ClosedRange<Double>) {
        let ticks = ChartAxes.valueTicks(in: domain, valueScale: .binary)
        #expect(ticks == ChartAxes.valueTicks(in: domain))
        #expect(ticks.count >= 2 && ticks.allSatisfy(domain.contains))
    }

    @Test func recordingAndReferencesShareTheSpaceAboveThePlot() {
        func inset(_ values: [Double]) -> CGFloat {
            ChartAxes.referenceHeadroom(values: values, domain: 0...10, height: 96, labelHeight: 14, header: 14)
        }
        #expect(inset([2, 3]) == 17)
        #expect(inset([10, 10]) == 44)
        #expect(inset([5, 10]) == 30)
    }

    @Test func nearbyLabelPositionsAreSeparatedInInputOrder() {
        #expect(ChartAxes.labelPositions([80, 78, 20], in: 7...93) == [80, 66, 20])
        #expect(ChartAxes.labelPositions([6, 6, 4], in: 7...93) == [21, 35, 7])
        #expect(ChartAxes.labelPositions([94, 96, 95], in: 7...93) == [65, 93, 79])
        #expect(ChartAxes.labelPositions([], in: 0...0).isEmpty)
    }

    @Test(arguments: [0.0002, 0.1, 1, 67, 630, 1_501, 3_600, 21_601, 86_400, 172_800, 604_800, 2_592_000, 31_536_000])
    func timeTicksFitTheWindowAndHaveDistinctLabels(duration: Double) {
        let start = Date(timeIntervalSinceReferenceDate: 1_321.625)
        let domain = start...start.addingTimeInterval(duration)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let ticks = ChartAxes.timeTicks(in: domain, calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect((4...6).contains(ticks.count))
        #expect(ticks.map(\.date) == ticks.map(\.date).sorted())
        #expect(ticks.allSatisfy { domain.contains($0.date) })
        #expect(Set(ticks.map(\.label)).count == ticks.count)
        if duration >= 240 && duration <= 2_592_000 {
            let minutes: Set<Double> = [1, 2, 5, 10, 15, 30, 60, 120, 180, 360, 720, 1_440, 2_880, 10_080]
            #expect(zip(ticks, ticks.dropFirst()).allSatisfy { minutes.contains($1.date.timeIntervalSince($0.date) / 60) })
        }
    }

    private static let windows = [600, 3600] + [1, 7, 24, 30, 127, 365, 730, 1825].map { $0 * 86400 }

    @Test(arguments: Self.windows)
    func timeTicksSpanTheDomainAndUseCalendarUnits(seconds: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let locale = Locale(identifier: "en_US")
        let start = Date(timeIntervalSinceReferenceDate: 1321.625)
        let duration = Double(seconds)
        let end = start.addingTimeInterval(duration)
        let ticks = ChartAxes.timeTicks(in: start...end, calendar: calendar, locale: locale)
        #expect((4...6).contains(ticks.count))
        let first = try #require(ticks.first)
        let last = try #require(ticks.last)
        #expect(first.date.timeIntervalSince(start) <= duration / 4)
        #expect(end.timeIntervalSince(last.date) <= duration / 4)
        if seconds >= 127 * 86400 {
            let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt)
            let years = seconds > 730 * 86400
            let format = years ? style.year() : style.month(.abbreviated).year()
            #expect(ticks.allSatisfy { $0.label == format.format($0.date) && calendar.component(.day, from: $0.date) == 1 })
            let months = ticks.map { calendar.component(.month, from: $0.date) }
            let stride = seconds <= 127 * 86400 ? 1 : seconds <= 365 * 86400 ? 3 : years ? 12 : 6
            #expect(zip(months, months.dropFirst()).allSatisfy { ($1 - $0 + 12) % 12 == stride % 12 })
        }
    }

    @Test(arguments: [("America/Los_Angeles", 3, 9), ("America/Los_Angeles", 11, 2), ("Australia/Lord_Howe", 4, 6), ("Australia/Lord_Howe", 10, 5)])
    func daylightSavingTicksStayOnLocalSixHourBoundaries(zone: String, month: Int, day: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let start = try #require(calendar.date(from: DateComponents(year: 2025, month: month, day: day)))
        let end = try #require(calendar.date(byAdding: .day, value: 1, to: start))
        let ticks = ChartAxes.timeTicks(in: start...end, calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(ticks.map { calendar.component(.hour, from: $0.date) } == [0, 6, 12, 18, 0])
        #expect(ticks.allSatisfy { calendar.component(.minute, from: $0.date) == 0 })
    }

    @Test(arguments: [24.0, 100, 160, 440])
    func measuredTimeLabelsKeepBothEndsAndLeaveSpaceBetweenNeighbours(width: CGFloat) throws {
        let labels = (0...5).map { (x: width * CGFloat($0) / 5, width: CGFloat($0 == 2 ? 72 : 36)) }
        let ranges = ChartAxes.timeLabelRanges(labels, width: width)
        let visible = ranges.compactMap { $0 }
        #expect(ranges[0] != nil && ranges[5] != nil)
        #expect(visible.allSatisfy { $0.lowerBound >= 0 && $0.upperBound <= width })
        #expect(zip(visible, visible.dropFirst()).allSatisfy { $0.upperBound + 4 <= $1.lowerBound })
        #expect(width == 440 ? visible.count == 6 : visible.count < 6)
    }

    @Test func tooltipFitsBetweenTheWindowEdgesEvenWhenThePlotIsShorter() {
        #expect(ChartAxes.tooltipTop(at: 50, height: 40, in: -100...200) == 50)
        #expect(ChartAxes.tooltipTop(at: 90, height: 140, in: -100...100) == -40)
        #expect(ChartAxes.tooltipTop(at: -100, height: 80, in: -40...100) == -40)
        #expect(ChartAxes.tooltipTop(at: 90, height: 300, in: -40...100) == -40)
    }

    @Test func repeatedLocalHourHasDistinctLabels() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let start = try #require(calendar.date(from: DateComponents(year: 2025, month: 11, day: 2)))
        let ticks = ChartAxes.timeTicks(in: start...start.addingTimeInterval(4 * 3_600), calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(ticks.count == 5)
        #expect(ticks.filter { calendar.component(.hour, from: $0.date) == 1 }.count == 2)
        #expect(Set(ticks.map(\.label)).count == ticks.count)
    }
}
