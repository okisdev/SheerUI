import SwiftUI
import Testing

@testable import SheerUI

struct HeatmapChartTests {
    private func calendar(_ zone: String, firstWeekday: Int) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    @MainActor @Test func cachedBucketsRefreshWhenTheLocalCalendarChanges() throws {
        let date = try Date("2025-11-03T07:30:00Z", strategy: .iso8601)
        let samples: [(date: Date, value: Double?)] = [(date, 8)]
        var preparations = 0
        let cache = HeatmapCache { calendar in
            preparations += 1
            return (WeekHeatmap.buckets(for: samples, calendar: calendar), ActivityCalendar.buckets(for: samples, calendar: calendar))
        }
        let utc = try calendar("GMT", firstWeekday: 2)
        let pacific = try calendar("America/Los_Angeles", firstWeekday: 2)
        #expect(cache.value(for: utc).0[0][7] == 8)
        #expect(cache.value(for: utc).1.first?.days[0]?.value == 8)
        #expect(preparations == 1)
        #expect(cache.value(for: pacific).0[6][23] == 8)
        #expect(cache.value(for: pacific).1.first?.days[6]?.value == 8)
        #expect(preparations == 2)
        var sunday = pacific
        sunday.firstWeekday = 1
        #expect(cache.value(for: sunday).0[0][23] == 8)
        #expect(cache.value(for: sunday).1.first?.days[0]?.value == 8)
        #expect(preparations == 3)
    }

    @Test func weekdayMeansFollowLocalTimeThroughBothClockChanges() throws {
        let pacific = try calendar("America/Los_Angeles", firstWeekday: 2)
        let utc = try calendar("GMT", firstWeekday: 1)
        let parse = Date.ISO8601FormatStyle().parse
        let samples: [(date: Date, value: Double?)] = [
            (try parse("2025-03-09T09:30:00Z"), nil), (try parse("2025-03-09T10:30:00Z"), 8),
            (try parse("2025-11-02T09:30:00Z"), 6), (try parse("2025-11-02T08:30:00Z"), 2),
            (try parse("2025-11-03T07:30:00Z"), 0)
        ]
        let rows = WeekHeatmap.buckets(for: samples, calendar: pacific)
        #expect(rows.count == 7 && rows.allSatisfy { $0.count == 24 })
        #expect(rows[6][1] == 4 && rows[6][2] == nil && rows[6][3] == 8)
        #expect(rows[6][23] == 0)
        #expect(rows.joined().compactMap { $0 }.count == 3)

        let utcRows = WeekHeatmap.buckets(for: samples, calendar: utc)
        #expect(utcRows[0][8] == 2 && utcRows[0][9] == 6 && utcRows[0][10] == 8)
        #expect(utcRows[1][7] == 0)
    }

    @Test func activityCoversMissingLocalDaysAndAveragesDuplicates() throws {
        let pacific = try calendar("America/Los_Angeles", firstWeekday: 2)
        let utc = try calendar("GMT", firstWeekday: 2)
        let parse = Date.ISO8601FormatStyle().parse
        let samples: [(date: Date, value: Double?)] = [
            (try parse("2025-03-11T08:00:00Z"), nil), (try parse("2025-03-10T06:30:00Z"), 6),
            (try parse("2025-03-08T23:00:00Z"), 0), (try parse("2025-03-09T08:00:00Z"), 2)
        ]
        let weeks = ActivityCalendar.buckets(for: samples, calendar: pacific)
        try #require(weeks.count == 2)
        #expect(weeks.allSatisfy { $0.days.count == 7 })
        #expect(weeks[0].days.prefix(5).allSatisfy { $0 == nil })
        #expect(weeks[1].days.dropFirst(2).allSatisfy { $0 == nil })
        let days = weeks.flatMap { $0.days.compactMap { $0 } }
        #expect(days.map { pacific.component(.day, from: $0.date) } == [8, 9, 10, 11])
        #expect(days.map(\.value) == [0, 4, nil, nil])
        #expect(days[2].date.timeIntervalSince(days[1].date) == 23 * 3600)

        let utcDays = ActivityCalendar.buckets(for: samples, calendar: utc).flatMap { $0.days.compactMap { $0 } }
        #expect(utcDays.map(\.value) == [0, 2, 6, nil])
        #expect(ActivityCalendar.buckets(for: [], calendar: utc).isEmpty)
    }

    @Test func monthLabelsUseTheFirstVisibleColumnEvenWhenMonthsShareAWeek() throws {
        let first = try Date("2025-05-31T12:00:00Z", strategy: .iso8601)
        let last = try Date("2025-07-03T12:00:00Z", strategy: .iso8601)
        for firstWeekday in [1, 2] {
            let calendar = try calendar("GMT", firstWeekday: firstWeekday)
            let weeks = ActivityCalendar.buckets(for: [(last, nil), (first, nil)], calendar: calendar)
            let labels = weeks.enumerated().flatMap { column, week in
                week.monthLabels.map { (column: column, date: $0) }
            }
            #expect(labels.map(\.column) == (firstWeekday == 1 ? [0, 1, 5] : [0, 0, 5]))
            #expect(labels.map { calendar.component(.month, from: $0.date) } == [5, 6, 7])
            #expect(labels.map { calendar.component(.day, from: $0.date) } == [31, 1, 1])
        }
    }

    @Test func strayDatesCannotStretchTheCalendar() throws {
        let calendar = try calendar("GMT", firstWeekday: 1)
        let last = try Date("2026-03-04T12:00:00Z", strategy: .iso8601)
        let samples: [(date: Date, value: Double?)] = [
            (Date(timeIntervalSince1970: 0), 9), (Date(timeIntervalSinceReferenceDate: .nan), 7), (Date(timeIntervalSinceReferenceDate: .infinity), 7),
            (last, 1)
        ]
        let weeks = ActivityCalendar.buckets(for: samples, calendar: calendar)
        #expect(weeks.count == ActivityCalendar.maximumWeeks)
        let values = weeks.flatMap { $0.days.compactMap { $0?.value } }
        #expect(values == [1])
        #expect(weeks.last?.days.compactMap { $0 }.last.map { calendar.isDate($0.date, inSameDayAs: last) } == true)
    }

    @Test func weekCapKeepsTheFirstDayWhenTheLastWeekStartsAfterMidnight() throws {
        let calendar = try calendar("America/Havana", firstWeekday: 1)
        let first = try Date("2015-03-15T17:00:00Z", strategy: .iso8601)
        let last = try Date("2025-03-09T16:00:00Z", strategy: .iso8601)
        let weeks = ActivityCalendar.buckets(for: [(first, 42), (last, 1)], calendar: calendar)
        #expect(weeks.count == ActivityCalendar.maximumWeeks)
        #expect(weeks.flatMap { $0.days.compactMap { $0?.value } } == [42, 1])
    }

    @Test func quantilesUseBucketRanksAndKeepTiesTogether() {
        let steps = HeatmapScale(values: [4000, 0, nil, -2, 4, 20, 60, -3]).steps
        #expect([-3, -2, 0, 4, 20, 60, 4000].map { steps[Double($0)] } == Array(0..<7))
        #expect(HeatmapScale(values: [nil, 1, 1, 1, 4, 9, 9, 9]).steps == [1: 1, 4: 3, 9: 5])
        #expect(HeatmapScale(values: [0]).steps == [0: 3])
        #expect(HeatmapScale(values: [4, 4, nil]).steps == [4: 3])
        #expect(HeatmapScale(values: [nil]).steps.isEmpty)
    }

    @Test func finiteSamplesKeepAFiniteMeanAtDoubleLimits() throws {
        let utc = try calendar("GMT", firstWeekday: 2)
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let values = [Double.greatestFiniteMagnitude, .infinity, .nan, .greatestFiniteMagnitude, .greatestFiniteMagnitude]
        let rows = WeekHeatmap.buckets(for: values.map { (date, $0) }, calendar: utc)
        #expect(rows[0][0] == Double.greatestFiniteMagnitude)
    }

    @MainActor @Test func heightIsStableWithOrWithoutValuesAtNarrowAndWideWidths() throws {
        let first = Date(timeIntervalSinceReferenceDate: 0)
        let last = first.addingTimeInterval(90 * 86400)
        func height(_ view: some View, _ width: CGFloat) throws -> Int {
            try #require(ImageRenderer(content: view.frame(width: width)).cgImage).height
        }
        for width: CGFloat in [100, 180, 600] {
            let week = try height(WeekHeatmap(values: [(first, 1)]) { $0.formatted() }, width)
            #expect(try height(WeekHeatmap(values: []) { $0.formatted() }, width) == week)
            let activity = try height(ActivityCalendar(days: [(first, 1), (last, 2)]) { $0.formatted() }, width)
            #expect(try height(ActivityCalendar(days: [(first, nil), (last, nil)]) { $0.formatted() }, width) == activity)
            #expect(try height(ActivityCalendar(days: []) { $0.formatted() }, width) == activity)
        }
    }
}
