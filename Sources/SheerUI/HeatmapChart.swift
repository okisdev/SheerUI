import SwiftUI

public struct WeekHeatmap: View {
    @Environment(\.heatmapCalendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hidden
    private let cache: HeatmapCache<(rows: [[Double?]], scale: HeatmapScale)>
    private let format: (Double) -> String

    public init(values: [(date: Date, value: Double?)], format: @escaping (Double) -> String) {
        cache = HeatmapCache { calendar in
            let rows = Self.buckets(for: values, calendar: calendar)
            return (rows, HeatmapScale(values: rows.flatMap { $0 }))
        }
        self.format = format
    }

    /// Seven rows beginning with the calendar's first weekday, each containing the means for local hours 0 through 23.
    public nonisolated static func buckets(for values: [(date: Date, value: Double?)], calendar: Calendar) -> [[Double?]] {
        let groups = Dictionary(grouping: values) { sample in
            let row = weekdayRow(sample.date, in: calendar)
            return row * 24 + calendar.component(.hour, from: sample.date)
        }
        return (0..<7).map { row in
            (0..<24).map { groups[row * 24 + $0].flatMap(heatmapMean) }
        }
    }

    public var body: some View {
        let (rows, scale) = cache.value(for: calendar)
        let weekdays = calendar.shortStandaloneWeekdaySymbols
        let fullWeekdays = calendar.standaloneWeekdaySymbols
        let clock = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt).hour().minute()
        let times = (0...24).map { clock.format(Date(timeIntervalSinceReferenceDate: Double($0) * 3600)) }
        func reading(_ row: Int, _ hour: Int) -> HeatmapReading {
            let weekday = (calendar.firstWeekday - 1 + row) % 7
            let value = rows[row][hour]
            return HeatmapReading(
                label: { "\(fullWeekdays[weekday])  \(times[hour]) – \(times[hour + 1])" }, value: value, locale: locale, format: format)
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .bottom, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(0..<7) { row in
                        Text(verbatim: weekdays[(calendar.firstWeekday - 1 + row) % 7])
                            .fixedSize()
                            .frame(height: 14)
                    }
                }
                VStack(spacing: 2) {
                    HStack(spacing: 2) {
                        ForEach(0..<4) { tick in
                            Text(verbatim: times[tick * 6])
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    VStack(spacing: 2) {
                        ForEach(0..<7) { row in
                            HStack(spacing: 2) {
                                if !hidden.contains(0) {
                                    ForEach(0..<24) { hour in
                                        HeatmapCell(color: ChartPalette.heatmap(rows[row][hour], scale: scale, in: theme.palette))
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 14)
                        }
                    }
                    .chartTooltip { point, size in
                        guard !hidden.contains(0), let hit = HeatmapCell.hit(at: point, cellWidth: (size.width - 46) / 24, cellHeight: 14, columns: 24) else {
                            return nil
                        }
                        return reading(hit.row, hit.column).summary
                    }
                }
            }
            .textRole(.caption)
            .foregroundStyle(theme.palette.secondaryInk)
            HeatmapStatus(empty: scale.steps.isEmpty && !hidden.contains(0))
        }
        .chartAccessibility(summary: scale.summary(hidden: hidden.contains(0), format: format)) { _ in
            ChartAccessibilityData(
                xAxis: .categories(Array(times.dropLast())), yFormat: format,
                series: hidden.contains(0) || scale.steps.isEmpty
                    ? []
                    : rows.enumerated().map { row, hours in
                        .init(
                            name: fullWeekdays[(calendar.firstWeekday - 1 + row) % 7],
                            points: hours.enumerated().map { .init(x: Double($0.offset), y: $0.element) })
                    })
        }
        .transaction { $0.animation = nil }
    }
}

public struct ActivityCalendar: View {
    public struct Week: Sendable {
        public let start: Date
        /// Seven places beginning with the first weekday. A missing place lies outside the input span or has no local date.
        public fileprivate(set) var days: [(date: Date, value: Double?)?]
        /// The first visible date of each month that begins in this column.
        public fileprivate(set) var monthLabels: [Date]
    }

    /// The most week columns the calendar draws, about ten years, so one stray early date cannot stretch it across decades.
    nonisolated static let maximumWeeks = 522

    @Environment(\.heatmapCalendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hidden
    private let cache: HeatmapCache<(weeks: [Week], scale: HeatmapScale, labelColumns: [Int])>
    private let format: (Double) -> String

    public init(days: [(date: Date, value: Double?)], format: @escaping (Double) -> String) {
        cache = HeatmapCache { calendar in
            let weeks = Self.buckets(for: days, calendar: calendar)
            let scale = HeatmapScale(values: weeks.flatMap { $0.days.map { $0?.value } })
            return (weeks, scale, weeks.indices.filter { !weeks[$0].monthLabels.isEmpty })
        }
        self.format = format
    }

    /// Week columns spanning the first through last local day, at most `maximumWeeks` ending with the last, averaging finite observations on the same day. Dates that are not finite are dropped.
    public nonisolated static func buckets(for days: [(date: Date, value: Double?)], calendar: Calendar) -> [Week] {
        let finite = days.filter { $0.date.timeIntervalSinceReferenceDate.isFinite }
        let groups = Dictionary(grouping: finite) { calendar.startOfDay(for: $0.date) }
        guard var date = groups.keys.min(), let last = groups.keys.max() else { return [] }
        if let lastWeek = calendar.dateInterval(of: .weekOfYear, for: last)?.start,
            let shifted = calendar.date(byAdding: .weekOfYear, value: 1 - maximumWeeks, to: lastWeek)
        {
            let earliest = calendar.startOfDay(for: shifted)
            if earliest > date { date = earliest }
        }
        var weeks: [Week] = []
        var monthEnd = date
        while date <= last {
            guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { break }
            if weeks.last?.start != week.start {
                weeks.append(Week(start: week.start, days: Array(repeating: nil, count: 7), monthLabels: []))
            }
            let column = weeks.count - 1
            weeks[column].days[weekdayRow(date, in: calendar)] = (date, groups[date].flatMap(heatmapMean))
            if date >= monthEnd {
                weeks[column].monthLabels.append(date)
                guard let month = calendar.dateInterval(of: .month, for: date) else { break }
                monthEnd = month.end
            }
            guard let next = calendar.dateInterval(of: .day, for: date)?.end, next > date else { break }
            date = next
        }
        return weeks
    }

    public var body: some View {
        let (weeks, scale, labelColumns) = cache.value(for: calendar)
        let headerHeight = max(14, theme.type.caption.size + 4)
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geometry in
                let count = CGFloat(max(1, weeks.count))
                let size = min(14, max(8, (geometry.size.width + 2) / count - 2))
                let gridWidth = (size + 2) * count - 2
                let width = max(geometry.size.width, gridWidth)
                let grid = VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 0) {
                        ForEach(labelColumns.indices, id: \.self) { index in
                            let column = labelColumns[index]
                            let x = CGFloat(column) * (size + 2)
                            let end = index + 1 < labelColumns.count ? CGFloat(labelColumns[index + 1]) * (size + 2) : width
                            monthLabel(weeks[column].monthLabels)
                                .frame(width: end - x, alignment: .leading)
                        }
                    }
                    .frame(height: headerHeight)
                    if !hidden.contains(0) { columns(weeks, size: size, scale: scale) }
                }
                if count * 10 - 2 > geometry.size.width {
                    ScrollView(.horizontal) { grid }
                } else {
                    grid
                }
            }
            .frame(height: headerHeight + 2 + 7 * 14 + 6 * 2)
            HeatmapStatus(empty: scale.steps.isEmpty && !hidden.contains(0))
        }
        .chartAccessibility(summary: scale.summary(hidden: hidden.contains(0), format: format)) { _ in
            let days = weeks.flatMap { $0.days.compactMap { $0 } }
            return ChartAccessibilityData(
                xAxis: .date, yFormat: format,
                series: hidden.contains(0) || scale.steps.isEmpty
                    ? []
                    : [
                        .init(points: days.map { .init(x: $0.date.timeIntervalSinceReferenceDate, y: $0.value) })
                    ])
        }
        .transaction { $0.animation = nil }
    }

    private func monthLabel(_ dates: [Date]) -> some View {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return ViewThatFits(in: .horizontal) {
            Text(verbatim: dates.map(style.month(.abbreviated).format).joined(separator: "/")).fixedSize()
            Text(verbatim: dates.map(style.month(.narrow).format).joined(separator: "/")).fixedSize()
        }
        .textRole(.caption)
        .foregroundStyle(theme.palette.secondaryInk)
    }

    static func day(at point: CGPoint, weeks: [Week], cellSize: CGFloat) -> (date: Date, value: Double?)? {
        guard let hit = HeatmapCell.hit(at: point, cellWidth: cellSize, cellHeight: cellSize, columns: weeks.count) else { return nil }
        return weeks[hit.column].days[hit.row]
    }

    private func columns(_ weeks: [Week], size: CGFloat, scale: HeatmapScale) -> some View {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).year().month(.wide).day().weekday(.wide)
        let today = calendar.startOfDay(for: .now)
        func reading(_ day: (date: Date, value: Double?)) -> HeatmapReading {
            HeatmapReading(label: { style.format(day.date) }, value: day.value, locale: locale, format: format)
        }
        return LazyHStack(alignment: .top, spacing: 2) {
            ForEach(weeks, id: \.start) { week in
                VStack(spacing: 2) {
                    ForEach(0..<7) { row in
                        if let day = week.days[row] {
                            HeatmapCell(
                                color: ChartPalette.heatmap(day.value, scale: scale, in: theme.palette), today: day.date == today
                            )
                            .frame(width: size, height: size)
                        } else {
                            Color.clear.frame(width: size, height: size).accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        .chartTooltip { point, _ in
            Self.day(at: point, weeks: weeks, cellSize: size).map { reading($0).summary }
        }
    }
}

@MainActor final class HeatmapCache<Value> {
    private let prepare: (Calendar) -> Value
    private var cached: (calendar: Calendar, value: Value)?

    init(prepare: @escaping (Calendar) -> Value) {
        self.prepare = prepare
    }

    func value(for calendar: Calendar) -> Value {
        if let cached, cached.calendar == calendar { return cached.value }
        let value = prepare(calendar)
        cached = (calendar, value)
        return value
    }
}

private extension EnvironmentValues {
    var heatmapCalendar: Calendar {
        var result = calendar
        result.locale = locale
        result.firstWeekday = calendar.firstWeekday
        result.timeZone = timeZone
        return result
    }
}

private func weekdayRow(_ date: Date, in calendar: Calendar) -> Int {
    (calendar.component(.weekday, from: date) - calendar.firstWeekday + 7) % 7
}

private func heatmapMean(_ samples: [(date: Date, value: Double?)]) -> Double? {
    let values = samples.compactMap(\.value).filter(\.isFinite)
    guard !values.isEmpty else { return nil }
    let sum = values.reduce(0, +)
    let count = Double(values.count)
    if sum.isFinite { return sum / count }
    let scale = Double.greatestFiniteMagnitude
    return (values.reduce(0) { $0 + $1 / scale } / count) * scale
}

struct HeatmapScale {
    let steps: [Double: Int]

    func summary(hidden: Bool, format: (Double) -> String) -> Text {
        guard !hidden, let peak = steps.keys.max() else { return Text("No data", bundle: .module) }
        return Text("Maximum \(format(peak))", bundle: .module)
    }

    init(values: [Double?]) {
        let sorted = values.compactMap { $0 }.sorted()
        var steps: [Double: Int] = [:]
        var first = 0
        while first < sorted.count {
            var end = first + 1
            while end < sorted.count && sorted[end] == sorted[first] { end += 1 }
            steps[sorted[first]] = (first + end) * 7 / (2 * sorted.count)
            first = end
        }
        self.steps = steps
    }
}

extension Theme.Palette {
    var heatmapRamp: [Color] { sequentialBlue.isEmpty ? Theme.standard.palette.sequentialBlue : sequentialBlue }
}

private extension ChartPalette {
    static func heatmap(_ value: Double?, scale: HeatmapScale, in palette: Theme.Palette) -> Color {
        guard let value, let step = scale.steps[value] else { return palette.ink.opacity(0.045) }
        let blues = palette.heatmapRamp
        return blues[step * (blues.count - 1) / 6]
    }
}

private struct HeatmapReading {
    let label: () -> String
    let value: Double?
    let locale: Locale
    let format: (Double) -> String
    var detail: String { value.map(format) ?? String(localized: LocalizedStringResource("No data", locale: locale, bundle: .module)) }
    var summary: Text { Text(verbatim: "\(label())\n\(detail)") }
}

struct HeatmapCell: View {
    @Environment(\.theme) private var theme
    let color: Color
    var today = false

    static func hit(at point: CGPoint, cellWidth: CGFloat, cellHeight: CGFloat, columns: Int) -> (row: Int, column: Int)? {
        guard let column = chartCell(at: point.x, length: cellWidth, spacing: 2, count: columns),
            let row = chartCell(at: point.y, length: cellHeight, spacing: 2, count: 7)
        else { return nil }
        return (row, column)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3)
        shape.fill(color)
            .overlay { if today { shape.strokeBorder(theme.palette.ink.opacity(0.4), lineWidth: 1) } }
            .contentShape(.rect)
    }
}

private struct HeatmapStatus: View {
    @Environment(\.theme) private var theme
    let empty: Bool

    var body: some View {
        Text("No data", bundle: .module)
            .textRole(.rowMeta)
            .foregroundStyle(theme.palette.secondaryInk)
            .opacity(empty ? 1 : 0)
            .accessibilityHidden(!empty)
    }
}
