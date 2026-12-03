import SwiftUI
import Testing

@testable import SheerUI

struct TimeRangeTests {
    private let start = Date(timeIntervalSince1970: 1_796_306_400)

    @Test func customRangeMustIncreaseAndMayEndAtNow() {
        let now = start.addingTimeInterval(7200)
        #expect(TimeRangeDraft(start: start, end: now).isValid(now: now))
        #expect(!TimeRangeDraft(start: now, end: now).isValid(now: now))
        #expect(!TimeRangeDraft(start: now, end: start).isValid(now: now))
        #expect(!TimeRangeDraft(start: start, end: now.addingTimeInterval(1)).isValid(now: now))
    }

    @Test func compactLabelSharesTheDayAndUsesTheLocalClock() throws {
        let draft = TimeRangeDraft(start: start, end: start.addingTimeInterval(7200))
        let calendar = Calendar(identifier: .gregorian)
        let label = try #require(draft.compactLabel(locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: .gmt))
        #expect(label.components(separatedBy: "3 Dec").count == 2)
        #expect(label.contains("14:00") && label.contains("16:00"))
        let paris = try #require(TimeZone(secondsFromGMT: 3600))
        let french = try #require(draft.compactLabel(locale: Locale(identifier: "fr_FR"), calendar: calendar, timeZone: paris))
        #expect(french.contains("déc.") && french.contains("15:00") && french.contains("17:00"))
        let midnight = try #require(TimeZone(secondsFromGMT: 9 * 3600))
        let overnight = try #require(draft.compactLabel(locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: midnight))
        #expect(overnight.contains("3 Dec") && overnight.contains("4 Dec"))
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func brushSortsClampsAndMeasuresHorizontalDistance(direction: LayoutDirection) {
        let end = start.addingTimeInterval(100)
        let scale = RowTimeScale(domain: start...end, width: 200)
        let low = direction == .leftToRight ? 10.0 : 65.0
        let high = direction == .leftToRight ? 35.0 : 90.0
        let expected = start.addingTimeInterval(low)...start.addingTimeInterval(high)
        #expect(scale.brushRange(from: 20, to: 70, direction: direction) == expected)
        #expect(scale.brushRange(from: 70, to: 20, direction: direction) == expected)
        #expect(scale.brushRange(from: 201, to: -10, direction: direction) == start...end)
        #expect(scale.brushRange(from: 0, to: 8, direction: direction) != nil)
        #expect(scale.brushRange(from: 20, to: 27.99, direction: direction) == nil)
        #expect(scale.brushRange(from: 20, to: 20, direction: direction) == nil)
        #expect(scale.brushRange(from: 197, to: 300, direction: direction) == nil)
        #expect(RowTimeScale(domain: start...start, width: 200).brushRange(from: 20, to: 70, direction: direction) == nil)
    }
}
