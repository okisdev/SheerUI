import SwiftUI

/// A month of days to pick one from, paged by month: the chosen day is filled with the accent, today is set in it, and days before `minimum` or after `maximum` cannot be chosen. Choosing a day keeps the selection's time of day.
public struct MonthCalendar: View {
    private enum Selection {
        case day(Binding<Date>)
        case range(ClosedRange<Date>, (Date) -> Void)

        var dates: ClosedRange<Date> {
            switch self {
            case .day(let binding):
                let date = binding.wrappedValue
                return date...date
            case .range(let dates, _): return dates
            }
        }
    }

    private let selection: Selection
    private let minimum: Date?
    private let maximum: Date?
    @State private var pagedMonth: Date?
    @Environment(\.theme) private var theme
    @Environment(\.calendar) private var calendar

    public init(selection: Binding<Date>, minimum: Date? = nil, maximum: Date? = nil) {
        self.selection = .day(selection)
        self.minimum = minimum
        self.maximum = maximum
    }

    init(range: ClosedRange<Date>, choose: @escaping (Date) -> Void) {
        selection = .range(range, choose)
        minimum = nil
        maximum = nil
    }

    private var month: Date {
        let date = pagedMonth ?? selection.dates.lowerBound
        return calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    private var nextMonth: Date {
        calendar.dateInterval(of: .month, for: month)?.end ?? month
    }

    public var body: some View {
        let cell = theme.density.length(30)
        let dates = selection.dates
        let first = calendar.startOfDay(for: dates.lowerBound)
        let end = dates.upperBound
        let endDay = calendar.startOfDay(for: end)
        let last = first < endDay && end == endDay ? calendar.startOfDay(for: end.addingTimeInterval(-1)) : endDay
        VStack(spacing: theme.density.length(6)) {
            HStack {
                Text(month, format: .dateTime.month(.wide).year()).textRole(.sectionLabel)
                Spacer()
                Button(String(localized: "Previous Month", bundle: .module), systemImage: "chevron.left") { page(-1) }
                    .disabled(minimum.map { month <= $0 } ?? false)
                Button(String(localized: "Next Month", bundle: .module), systemImage: "chevron.right") { page(1) }
                    .disabled(maximum.map { nextMonth > $0 } ?? false)
            }
            .buttonStyle(.circle(size: Metrics.rowControl))
            .padding(.leading, theme.density.length(6))
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                GridRow {
                    ForEach(Array(weekdays.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol).textRole(.caption).foregroundStyle(theme.palette.tertiaryInk).frame(width: cell).accessibilityHidden(true)
                    }
                }
                ForEach(weeks, id: \.self) { week in
                    GridRow {
                        ForEach(week.indices, id: \.self) { index in
                            let day = week[index]
                            if let day {
                                let dayStart = calendar.startOfDay(for: day)
                                DayCell(
                                    day: day, size: cell,
                                    selected: dayStart == first || dayStart == last,
                                    inRange: first < dayStart && dayStart < last, today: calendar.isDateInToday(day),
                                    enabled: (minimum.map { calendar.startOfDay(for: $0) <= day } ?? true) && (maximum.map { dayStart <= $0 } ?? true)
                                ) { choose(day) }
                            } else {
                                Color.clear.frame(width: cell, height: cell)
                            }
                        }
                    }
                }
            }
        }
        .fixedSize()
    }

    private var weekdays: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// The month's days by week, with nil before the first and after the last so each week has seven places.
    private var weeks: [[Date?]] {
        guard let days = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let lead = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: lead)
        cells += days.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
        cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    private func page(_ step: Int) {
        if let next = calendar.date(byAdding: .month, value: step, to: month) { pagedMonth = next }
    }

    private func choose(_ day: Date) {
        switch selection {
        case .day(let date): date.wrappedValue = calendar.placingTime(of: date.wrappedValue, on: day)
        case .range(_, let choose): choose(day)
        }
    }
}

private struct DayCell: View {
    let day: Date
    let size: CGFloat
    let selected: Bool
    let inRange: Bool
    let today: Bool
    let enabled: Bool
    let action: () -> Void
    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(day, format: .dateTime.day())
                .textRole(.body)
                .monospacedDigit()
                .fontWeight(today || selected ? .semibold : .regular)
                .foregroundStyle(
                    selected
                        ? AnyShapeStyle(.white)
                        : !enabled ? AnyShapeStyle(theme.palette.tertiaryInk) : today ? theme.palette.accentStyle : AnyShapeStyle(theme.palette.ink)
                )
                .frame(width: size, height: size)
                .background {
                    if selected {
                        Circle().fill(theme.palette.accentStyle)
                    } else if inRange {
                        RoundedRectangle(cornerRadius: theme.radius.row).fill(theme.palette.accentStyle.opacity(0.15))
                    } else if hovering && enabled {
                        Circle().fill(theme.palette.hover)
                    }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hovering = $0 }
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
        .accessibilityAddTraits(selected || inRange ? .isSelected : [])
    }
}

extension Calendar {
    func placingTime(of time: Date, on day: Date) -> Date {
        let clock = dateComponents([.hour, .minute], from: time)
        return date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0, second: 0, of: day) ?? day
    }
}
