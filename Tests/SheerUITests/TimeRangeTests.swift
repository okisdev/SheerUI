import SwiftUI
import Testing

@testable import SheerUI

struct TimeRangeTests {
    private let start = Date(timeIntervalSince1970: 1_796_306_400)

    @MainActor @Test(arguments: Theme.Density.allCases)
    func sixPresetsOccupyOneHeaderCapsule(density: Theme.Density) {
        let presets = [1, 6, 12, 24, 48, 72].map { (id: $0, title: Text(verbatim: "\($0) h")) }
        let control = TimeRangeControl(presets: presets, selection: .constant(.preset(6)))
        let capsule = MenuCapsule(Text(verbatim: "6 h"), height: Metrics.control) { EmptyView() }
        func size(_ view: some View) -> CGSize {
            NSHostingView(rootView: view.theme { $0.density = density }.environment(\.onFloatingBar, true)).fittingSize
        }
        #expect(size(control) == size(capsule))
        #expect(size(control).height == density.dimension(Metrics.control))
    }

    @MainActor @Test(arguments: Theme.Density.allCases)
    func timeRangeEditorDeterminesPanelHeight(density: Theme.Density) {
        func height(presetCount: Int) -> CGFloat {
            let presets = (0..<presetCount).map { (id: $0, title: Text(verbatim: "\($0) h")) }
            let panel = TimeRangePanel(presets: presets, selection: .constant(.preset(0)))
            return NSHostingView(rootView: panel.theme { $0.density = density }).fittingSize.height
        }
        let editorHeight = height(presetCount: 0)
        #expect(editorHeight > 0)
        #expect(height(presetCount: 40) == editorHeight)
    }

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
        let label = try #require(
            draft.compactLabel(locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: .gmt, now: start.addingTimeInterval(86400)))
        #expect(label.components(separatedBy: "3 Dec").count == 2)
        #expect(label.contains("14:00") && label.contains("16:00"))
        let paris = try #require(TimeZone(secondsFromGMT: 3600))
        let french = try #require(
            draft.compactLabel(locale: Locale(identifier: "fr_FR"), calendar: calendar, timeZone: paris, now: start.addingTimeInterval(86400)))
        #expect(french.contains("déc.") && french.contains("15:00") && french.contains("17:00"))
        let midnight = try #require(TimeZone(secondsFromGMT: 9 * 3600))
        let overnight = try #require(draft.compactLabel(locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: midnight, now: start))
        #expect(overnight.contains("3 Dec") && overnight.contains("4 Dec"))
    }

    @Test func todayLabelUsesOnlyTheLocalClock() throws {
        let draft = TimeRangeDraft(start: start, end: start.addingTimeInterval(7200))
        let label = try #require(draft.compactLabel(locale: Locale(identifier: "en_GB"), calendar: .current, timeZone: .gmt, now: draft.end))
        #expect(label.contains("14:00") && label.contains("16:00"))
        #expect(!label.contains("Dec"))
    }

    @Test(arguments: [(3, 8, 23), (11, 1, 25)])
    func calendarShortcutsUseLocalMidnights(month: Int, day: Int, hours: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        func date(_ offset: Int, hour: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day + offset, hour: hour)))
        }
        let midnight = try date(0, hour: 0)
        let noon = try date(0, hour: 12)
        let today = TimeRangeShortcut.today.draft(now: noon, calendar: calendar)
        #expect(today.start == midnight && today.end == noon)
        #expect(today.end.timeIntervalSince(today.start) == Double(hours - 12) * 3600)

        let yesterday = TimeRangeShortcut.yesterday.draft(now: try date(1, hour: 12), calendar: calendar)
        #expect(yesterday.start == midnight)
        #expect(try yesterday.end == date(1, hour: 0))
        #expect(yesterday.end.timeIntervalSince(yesterday.start) == Double(hours) * 3600)
    }

    @Test(arguments: [false, true])
    func twoDayClicksKeepBothTimesAndStartTheNextSelection(backwards: Bool) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        func date(_ month: Int, _ day: Int, _ hour: Int = 0) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)))
        }
        var draft = TimeRangeDraft(start: start, end: start.addingTimeInterval(7200))
        let first = try date(10, 31)
        let last = try date(11, 2)
        draft.chooseDay(backwards ? last : first, calendar: calendar)
        #expect(draft.choosingEnd)
        #expect(calendar.isDate(draft.start, inSameDayAs: draft.end))
        draft.chooseDay(backwards ? first : last, calendar: calendar)
        #expect(!draft.choosingEnd)
        #expect(try draft.start == date(10, 31, 14))
        #expect(try draft.end == date(11, 2, 16))
    }

    @Test(arguments: [(3, 8, 23), (11, 1, 25)])
    func choosingTheSameDayTwiceSelectsTheWholeLocalDay(month: Int, day: Int, hours: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let midnight = try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
        let nextMidnight = try #require(calendar.date(byAdding: .day, value: 1, to: midnight))
        let noon = try #require(calendar.date(bySettingHour: 12, minute: 0, second: 0, of: midnight))
        for now in [noon, nextMidnight] {
            var draft = TimeRangeDraft(start: start, end: start)
            draft.chooseDay(midnight, calendar: calendar, now: now)
            draft.chooseDay(midnight, calendar: calendar, now: now)
            #expect(!draft.choosingEnd && draft.isValid(now: now))
            #expect(draft.start == midnight)
            #expect(draft.end == now)
            if now == nextMidnight { #expect(draft.end.timeIntervalSince(draft.start) == Double(hours) * 3600) }
        }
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
