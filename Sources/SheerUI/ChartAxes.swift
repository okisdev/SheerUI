import Foundation

public enum ChartValueScale: Sendable, Hashable {
    case decimal
    case binary
}

enum ChartAxes {
    static func valueLabel(_ value: Double, format: (Double) -> String) -> String {
        value == 0 ? "0" : format(value)
    }

    static func valueTicks(in domain: ClosedRange<Double>, valueScale: ChartValueScale = .decimal) -> [Double] {
        let low = domain.lowerBound
        let high = domain.upperBound
        guard low.isFinite, high.isFinite else { return [] }
        if low == high { return [low] }
        if valueScale == .binary {
            let ticks = binaryValueTicks(in: domain)
            if ticks.count >= 2 { return ticks }
        }
        let half = high / 2 - low / 2
        guard half > 0 else { return [low, high] }
        let unit = pow(10, floor(log10(half)))
        for factor in [5.0, 4, 2.5, 2, 1, 0.5] {
            let step = factor * unit
            guard step > 0, step <= half else { continue }
            let first = ceil(low / step)
            let last = floor(high / step)
            guard last - first >= 2 else { continue }
            let middle = ((first + last) / 2).rounded(.towardZero)
            return [middle - 1, middle, middle + 1].map { $0 * step }
        }
        return [low, low / 2 + high / 2, high]
    }

    private static func binaryValueTicks(in domain: ClosedRange<Double>) -> [Double] {
        let low = domain.lowerBound
        let high = domain.upperBound
        let half = high / 2 - low / 2
        let target = max(1, half / 2)
        var step = Double(sign: .plus, exponent: target.exponent, significand: 1)
        if floor(high / step) - ceil(low / step) >= 6 {
            step *= 2
        }

        let first = ceil(low / step)
        let last = floor(high / step)
        let ticks = stride(from: 0.0, through: last - first, by: 1).map { (first + $0) * step }
        return Set(ticks.filter(domain.contains)).sorted()
    }

    struct TimeTick {
        let date: Date
        let label: String
    }

    private struct TimeStep {
        let component: Calendar.Component
        let count: Int
        let interval: TimeInterval

        init(_ component: Calendar.Component, _ count: Int, unit: TimeInterval) {
            self.component = component
            self.count = count
            interval = Double(count) * unit
        }

        func dates(in domain: ClosedRange<Date>, calendar: Calendar) -> [Date] {
            let start = domain.lowerBound
            let end = domain.upperBound
            if interval < 1 {
                let minute = calendar.dateInterval(of: .minute, for: start)?.start ?? start
                let first = floor(start.timeIntervalSince(minute) / interval)
                let count = Int(ceil(end.timeIntervalSince(start) / interval)) + 1
                return (0...count).map { minute.addingTimeInterval((first + Double($0)) * interval) }.filter(domain.contains)
            }

            var tick = calendar.dateInterval(of: component, for: start)?.start ?? start
            if component == .month || component == .year {
                let index = calendar.component(component, from: tick) - (component == .month ? 1 : 0)
                tick = calendar.date(byAdding: component, value: -(index % count), to: tick) ?? tick
            } else if component == .day && tick < start {
                tick = calendar.date(byAdding: .day, value: 1, to: tick) ?? tick
            }

            var dates: [Date] = []
            while tick <= end {
                let next: Date?
                let aligned: Bool
                switch component {
                case .hour:
                    let clock = calendar.dateComponents([.hour, .minute], from: tick)
                    aligned = clock.minute == 0 && (clock.hour ?? 0).isMultiple(of: count)
                    next = calendar.nextDate(after: tick, matching: DateComponents(minute: 0, second: 0), matchingPolicy: .strict)
                case .minute, .second:
                    aligned = calendar.component(component, from: tick).isMultiple(of: count)
                    next = calendar.date(byAdding: component, value: 1, to: tick)
                default:
                    aligned = true
                    next = calendar.date(byAdding: component, value: count, to: tick)
                }
                if aligned && tick >= start { dates.append(tick) }
                guard let next, next > tick else { break }
                tick = next
            }
            return dates
        }
    }

    static func timeTicks(in domain: ClosedRange<Date>, calendar: Calendar, locale: Locale) -> [TimeTick] {
        let duration = domain.upperBound.timeIntervalSince(domain.lowerBound)
        var steps: [TimeStep] = []
        func add(_ component: Calendar.Component, _ counts: [Int], unit: Double) {
            steps += counts.map { TimeStep(component, $0, unit: unit) }
        }
        if duration > 0 && duration < 6 {
            let unit = pow(10, floor(log10(duration / 4)))
            steps += [1, 2, 5, 10].map { TimeStep(.second, $0, unit: unit) }.filter { $0.interval < 1 }
        }
        add(.second, [1, 2, 5, 10, 15, 30], unit: 1)
        add(.minute, [1, 2, 5, 10, 15, 30], unit: 60)
        add(.hour, [1, 2, 3, 6, 12], unit: 3600)
        add(.month, [1, 3, 6], unit: 30.4375 * 86400)
        add(.weekOfYear, [1, 2], unit: 7 * 86400)
        add(.day, [1, 2, 3, 4, 5], unit: 86400)
        add(.weekOfYear, [3], unit: 7 * 86400)
        add(.month, [2, 4], unit: 30.4375 * 86400)
        let year = 365.25 * 86400
        let yearMagnitude = pow(10, max(0, floor(log10(duration / (4 * year)))))
        if let unit = Int(exactly: yearMagnitude), unit <= Int.max / 10 {
            add(.year, [1, 2, 5, 3, 4, 6, 8, 10].map { $0 * unit }, unit: year)
        }

        var best: [Date] = []
        var chosen = TimeStep(.second, 1, unit: 1)
        var alternate: (TimeStep, [Date])?
        for step in steps where (2...12).contains(duration / step.interval) {
            let dates = step.dates(in: domain, calendar: calendar)
            if alternate == nil && (7...12).contains(dates.count) {
                alternate = (step, dates)
            }
            guard (4...6).contains(dates.count), best.isEmpty || abs(dates.count - 5) < abs(best.count - 5) else { continue }
            chosen = step
            best = dates
            if dates.count == 5 { break }
        }
        if best.isEmpty, let (step, dates) = alternate {
            chosen = TimeStep(step.component, 2, unit: step.interval)
            best = stride(from: 0, to: dates.count, by: 2).map { dates[$0] }
        }
        return labelledTicks(best.isEmpty ? [domain.lowerBound] : best, step: chosen, calendar: calendar, locale: locale)
    }

    private static func labelledTicks(_ dates: [Date], step: TimeStep, calendar: Calendar, locale: Locale) -> [TimeTick] {
        let interval = step.interval
        var components = Locale.Components(locale: locale)
        components.hourCycle = .zeroToTwentyThree
        let style = Date.FormatStyle(locale: Locale(components: components), calendar: calendar, timeZone: calendar.timeZone)
        let day = style.month(.abbreviated).day()
        var clock = style.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
        if interval < 60 { clock = style.minute(.twoDigits).second(.twoDigits) }
        let format: Date.FormatStyle =
            switch step.component {
            case .year: style.year()
            case .month: interval >= 365 * 86400 ? style.year() : style.month(.abbreviated).year()
            default: interval >= 86400 ? day : clock
            }
        var labels = dates.map(format.format)
        if interval < 1 {
            let digits = min(9, max(1, Int(ceil(-log10(interval)))))
            let seconds = Duration.UnitsFormatStyle(allowedUnits: [.seconds], width: .narrow, fractionalPart: .show(length: digits)).locale(locale)
            labels = dates.map { date in
                let minute = calendar.dateInterval(of: .minute, for: date)?.start ?? date
                return Duration.seconds(date.timeIntervalSince(minute)).formatted(seconds)
            }
        }
        if Set(labels).count < dates.count {
            labels = dates.map { interval >= 86_400 ? day.year().format($0) : day.format($0) + "\n" + clock.format($0) }
        }
        if Set(labels).count < dates.count {
            let zone = style.timeZone(.iso8601(.short))
            labels = dates.map { clock.format($0) + "\n" + zone.format($0) }
        }
        if Set(labels).count < dates.count, let first = dates.first {
            labels = dates.map {
                Duration.seconds($0.timeIntervalSince(first)).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 1, fractionalSecondsLength: 9)))
            }
        }
        var seen: Set<String> = []
        return zip(dates, labels).compactMap { date, label in
            seen.insert(label).inserted ? TimeTick(date: date, label: label) : nil
        }
    }

    static func timeLabelRanges(_ labels: [(x: CGFloat, width: CGFloat)], width: CGFloat) -> [Range<CGFloat>?] {
        var ranges = [Range<CGFloat>?](repeating: nil, count: labels.count)
        guard width > 0, let first = labels.first, let last = labels.last else { return ranges }
        let gap = min(4, width / 4)
        func range(_ label: (x: CGFloat, width: CGFloat), within bounds: Range<CGFloat>) -> Range<CGFloat> {
            let length = min(label.width, bounds.upperBound - bounds.lowerBound)
            let left = max(bounds.lowerBound, min(bounds.upperBound - length, label.x - length / 2))
            return left..<(left + length)
        }
        if labels.count == 1 { return [range(first, within: 0..<width)] }
        let reserved = min(last.width, max((width - gap) / 2, width - gap - first.width))
        let firstRange = range(first, within: 0..<(width - reserved - gap))
        let lastRange = range(last, within: (firstRange.upperBound + gap)..<width)
        ranges[0] = firstRange
        ranges[labels.count - 1] = lastRange
        var left = firstRange.upperBound + gap
        for index in labels.indices.dropFirst().dropLast() {
            let candidate = range(labels[index], within: 0..<width)
            guard candidate.lowerBound >= left, candidate.upperBound + gap <= lastRange.lowerBound else { continue }
            ranges[index] = candidate
            left = candidate.upperBound + gap
        }
        return ranges
    }

    static func tooltipTop(at y: CGFloat, height: CGFloat, in bounds: ClosedRange<CGFloat>) -> CGFloat {
        max(bounds.lowerBound, min(y, bounds.upperBound - height))
    }

    static func referenceHeadroom(values: [Double], domain: ClosedRange<Double>, height: CGFloat, labelHeight: CGFloat, header: CGFloat) -> CGFloat {
        var inset = header + 3
        let extent = domain.upperBound / 2 - domain.lowerBound / 2
        guard extent > 0 else { return inset }
        for (index, value) in values.sorted(by: >).enumerated() {
            let fraction = (value / 2 - domain.lowerBound / 2) / extent
            guard fraction > 0 else { continue }
            let y = (height - 3) * (1 - fraction)
            let needed = header + CGFloat(index + 1) * labelHeight + 2
            inset = max(inset, (needed - y) / fraction)
        }
        return min(inset, max(0, height - 2 * labelHeight - 3))
    }

    static func labelPositions(_ preferred: [CGFloat], in bounds: ClosedRange<CGFloat>, spacing: CGFloat = 14) -> [CGFloat] {
        let order = preferred.indices.sorted { preferred[$0] == preferred[$1] ? $0 < $1 : preferred[$0] < preferred[$1] }
        var positions = preferred
        var next = bounds.upperBound
        for index in order.reversed() {
            positions[index] = min(preferred[index], next)
            next = positions[index] - spacing
        }
        next = bounds.lowerBound
        for index in order {
            positions[index] = max(positions[index], next)
            next = positions[index] + spacing
        }
        return positions
    }
}
