import Accessibility
import SwiftUI
#if os(iOS)
import UIKit
#endif

struct ChartAccessibilityText: FormatStyle {
    final class Reading: Equatable {
        private let describe: () -> String
        lazy var description = describe()

        init(_ description: @escaping () -> String) {
            self.describe = description
        }

        static func == (lhs: Reading, rhs: Reading) -> Bool { lhs === rhs || lhs.description == rhs.description }
    }

    func format(_ value: Reading) -> String { value.description }

    static func deferred(_ description: @escaping () -> String) -> Text {
        Text(Reading(description), format: Self())
    }
}

struct ChartAccessibilityEnvironment: Equatable {
    var locale: Locale
    var calendar: Calendar
    var timeZone: TimeZone
    var layoutDirection: LayoutDirection
    var title: Text?
}

@MainActor
final class ChartDescriptorStrings {
    let environment: ChartAccessibilityEnvironment
    #if os(macOS)
    private var host: NSHostingView<Label>?
    #else
    private var host: UIHostingController<Label>?
    #endif
    private var last: (Text, String)?

    init(_ environment: ChartAccessibilityEnvironment) { self.environment = environment }

    func localized(_ key: String.LocalizationValue) -> String {
        String(localized: LocalizedStringResource(key, locale: environment.locale, bundle: .module))
    }

    func seriesName(_ slot: Int) -> String {
        if slot == ChartPalette.otherSlot { return localized("Other") }
        let number = (Decimal(slot) + 1).formatted(.number.locale(environment.locale))
        return localized("Series \(number)")
    }

    var percent: FloatingPointFormatStyle<Double>.Percent { .percent.locale(environment.locale) }

    var duration: (Double) -> String {
        let style = Duration.TimeFormatStyle.time(pattern: .hourMinuteSecond).locale(environment.locale)
        let number = FloatingPointFormatStyle<Double>.number.locale(environment.locale)
        return { seconds in
            guard abs(seconds) < Double(Int64.max) else { return number.format(seconds) }
            return Duration.seconds(seconds).formatted(style)
        }
    }

    func resolve(_ text: Text) -> String {
        if let last, last.0 == text { return last.1 }
        let label = Label(text: text, environment: environment)
        #if os(macOS)
        if let host {
            host.rootView = label
        } else {
            host = NSHostingView(rootView: label)
        }
        let value = (host?.accessibilityChildren()?.first as AnyObject?)?.accessibilityLabel?() ?? ""
        #else
        if let host {
            host.rootView = label
        } else {
            host = UIHostingController(rootView: label)
        }
        let view = host?.view
        view?.bounds.size = CGSize(width: 1, height: 1)
        view?.layoutIfNeeded()
        let element = (view?.accessibilityElements?.first ?? view?.accessibilityElement(at: 0)) as? NSObject
        let value = element?.accessibilityLabel ?? view?.accessibilityLabel ?? ""
        #endif
        last = (text, value)
        return value
    }

    private struct Label: View {
        let text: Text
        let environment: ChartAccessibilityEnvironment

        var body: some View {
            Color.clear.accessibilityElement(children: .ignore).accessibilityLabel(text)
                .environment(\.locale, environment.locale)
                .environment(\.calendar, environment.calendar)
                .environment(\.timeZone, environment.timeZone)
                .environment(\.accessibilityEnabled, true)
        }
    }
}

@MainActor
struct SampleChartAccessibility: @preconcurrency AXChartDescriptorRepresentable {
    let readings: SampleChartReadings
    let environment: ChartAccessibilityEnvironment

    private var data: SampleChartData { readings.data }

    func makeChartDescriptor() -> AXChartDescriptor {
        let strings = ChartDescriptorStrings(environment)
        let descriptor = AXChartDescriptor(title: environment.title.map(strings.resolve), xAxis: xAxis, yAxis: yAxis, series: series(strings))
        descriptor.contentDirection = direction
        return descriptor
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        let strings = ChartDescriptorStrings(environment)
        descriptor.title = environment.title.map(strings.resolve)
        descriptor.xAxis = xAxis
        descriptor.yAxis = yAxis
        descriptor.series = series(strings)
        descriptor.contentDirection = direction
    }

    private var direction: AXChartDescriptor.ContentDirection {
        environment.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    private var xAxis: AXNumericDataAxisDescriptor {
        let locale = environment.locale
        let style = Date.FormatStyle(locale: locale, calendar: environment.calendar, timeZone: environment.timeZone)
            .year().month().day().hour().minute().second()
        let range = data.domain.lowerBound.timeIntervalSinceReferenceDate...data.domain.upperBound.timeIntervalSinceReferenceDate
        return AXNumericDataAxisDescriptor(
            title: String(localized: LocalizedStringResource("Date", locale: locale, bundle: .module)), range: range, gridlinePositions: []
        ) {
            Date(timeIntervalSinceReferenceDate: $0).formatted(style)
        }
    }

    private var yAxis: AXNumericDataAxisDescriptor {
        let domain = data.scale.domain
        let peak = data.segments.lazy.flatMap(\.points).map(\.value).max() ?? 0
        return AXNumericDataAxisDescriptor(
            title: String(localized: LocalizedStringResource("Value", locale: environment.locale, bundle: .module)),
            range: min(0, domain.lowerBound)...max(peak, domain.upperBound),
            gridlinePositions: data.valueTicks,
            valueDescriptionProvider: data.format)
    }

    private func series(_ strings: ChartDescriptorStrings) -> [AXDataSeriesDescriptor] {
        var series = readings.runs.enumerated().compactMap { index, runs -> AXDataSeriesDescriptor? in
            guard !runs.isEmpty else { return nil }
            return AXDataSeriesDescriptor(
                name: data.series[index].descriptorName(in: strings), isContinuous: runs.count == 1 && data.mode != .step,
                dataPoints: runs.flatMap { run in
                    run.points.map { AXDataPoint(x: $0.date.timeIntervalSinceReferenceDate, y: $0.value) }
                })
        }
        if let projection = data.projection {
            series.append(
                AXDataSeriesDescriptor(
                    name: projection.target.descriptorName(in: strings), isContinuous: true,
                    dataPoints: [
                        AXDataPoint(x: projection.start.timeIntervalSinceReferenceDate, y: projection.startValue),
                        AXDataPoint(x: projection.crossing.timeIntervalSinceReferenceDate, y: projection.endValue)
                    ]))
        }
        series += data.references.map { reference in
            AXDataSeriesDescriptor(
                name: reference.descriptorName(in: strings), isContinuous: true,
                dataPoints: [data.domain.lowerBound, data.domain.upperBound].map {
                    AXDataPoint(x: $0.timeIntervalSinceReferenceDate, y: reference.value)
                })
        }
        var markers = data.markers.map { AXDataPoint(x: $0.date.timeIntervalSinceReferenceDate, label: strings.resolve($0.name)) }
        if let start = data.recordingStart {
            markers.insert(
                AXDataPoint(x: start.timeIntervalSinceReferenceDate, label: strings.localized("Recording starts")), at: 0)
        }
        if !markers.isEmpty {
            series.append(AXDataSeriesDescriptor(name: strings.localized("Date"), isContinuous: false, dataPoints: markers))
        }
        return series
    }
}

extension EnvironmentValues {
    @Entry var chartAccessibilityTitle: Text?
}

struct ChartMarkSelection {
    let count: Int
    var ids: [AnyHashable]?
    let value: (Int) -> Text
    let activate: (Int) -> Void

    final class Focus {
        private var index = 0
        private var id: AnyHashable?
        private(set) var hasAdjusted = false

        func resolve(in selection: ChartMarkSelection?) -> Int? {
            guard let selection, selection.count > 0 else {
                index = 0
                id = nil
                hasAdjusted = false
                return nil
            }
            let match = id.flatMap { selection.ids?.prefix(selection.count).firstIndex(of: $0) }
            index = match ?? min(index, selection.count - 1)
            id = selection.id(at: index)
            return index
        }

        func adjusted(_ direction: AccessibilityAdjustmentDirection, in selection: ChartMarkSelection) -> Focus? {
            guard let current = resolve(in: selection) else { return nil }
            let next = Focus()
            switch direction {
            case .increment: next.index = min(current + 1, selection.count - 1)
            case .decrement: next.index = max(0, current - 1)
            @unknown default: return nil
            }
            next.id = selection.id(at: next.index)
            next.hasAdjusted = true
            return next
        }
    }

    private func id(at index: Int) -> AnyHashable? {
        guard let ids, ids.indices.contains(index) else { return nil }
        return ids[index]
    }
}

struct ChartAccessibilityData {
    struct Point {
        let x: Double
        var y: Double?
        var label: String?
    }

    struct Series {
        var name: String?
        var continuous = false
        let points: [Point]
    }

    enum HorizontalAxis {
        case order, date, categories([String]), number(String, (Double) -> String)
    }

    var xAxis: HorizontalAxis = .order
    var yTitle: String?
    var yFormat: ((Double) -> String)?
    var logX: ClosedRange<Double>?
    var logY: ClosedRange<Double>?
    let series: [Series]

    @MainActor func descriptor(title: Text?, strings: ChartDescriptorStrings) -> AXChartDescriptor {
        let environment = strings.environment
        let number = FloatingPointFormatStyle<Double>.number.locale(environment.locale)
        func axis(_ title: String, values: [Double], logRange: ClosedRange<Double>? = nil, format: @escaping (Double) -> String) -> AXNumericDataAxisDescriptor
        {
            let low = values.min() ?? 0
            let high = values.max() ?? 1
            let padding = max(1, low.ulp)
            let range = low < high ? low...high : max(-Double.greatestFiniteMagnitude, low - padding)...min(Double.greatestFiniteMagnitude, high + padding)
            let axis = AXNumericDataAxisDescriptor(title: title, range: logRange ?? range, gridlinePositions: [], valueDescriptionProvider: format)
            if logRange != nil { axis.scaleType = .log10 }
            return axis
        }
        let points = series.flatMap(\.points)
        let x: any AXDataAxisDescriptor
        var categories: [String] = []
        switch xAxis {
        case .order:
            x = axis(strings.localized("Order"), values: points.map(\.x), format: number.format)
        case .date:
            let clock = Date.FormatStyle(locale: environment.locale, calendar: environment.calendar, timeZone: environment.timeZone)
                .year().month().day().hour().minute().second()
            x = axis(strings.localized("Date"), values: points.map(\.x)) { clock.format(Date(timeIntervalSinceReferenceDate: $0)) }
        case .number(let title, let format):
            x = axis(title, values: points.map(\.x), logRange: logX, format: format)
        case .categories(let titles):
            let reserved = Set(titles)
            var occurrences: [String: Int] = [:]
            categories = titles.map { title in
                guard var occurrence = occurrences[title] else {
                    occurrences[title] = 1
                    return title
                }
                var candidate: String
                repeat {
                    occurrence += 1
                    candidate = "\(title) (\(occurrence.formatted(.number.locale(environment.locale))))"
                } while reserved.contains(candidate)
                occurrences[title] = occurrence
                return candidate
            }
            x = AXCategoricalDataAxisDescriptor(title: strings.localized("Name"), categoryOrder: categories)
        }
        let values = points.compactMap(\.y)
        let y = values.isEmpty ? nil : axis(yTitle ?? strings.localized("Value"), values: values, logRange: logY, format: yFormat ?? number.format)
        let series = series.filter { !$0.points.isEmpty }.map { series in
            AXDataSeriesDescriptor(
                name: series.name ?? strings.localized("Value"), isContinuous: series.continuous,
                dataPoints: series.points.map { point in
                    let label = point.label
                    if case .categories = xAxis {
                        return AXDataPoint(x: categories[Int(point.x)], y: point.y, label: label)
                    }
                    return AXDataPoint(x: point.x, y: point.y, label: label)
                })
        }
        let descriptor = AXChartDescriptor(title: title.map(strings.resolve), xAxis: x, yAxis: y, series: series)
        descriptor.contentDirection = environment.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        return descriptor
    }
}

@MainActor
private struct ChartDescriptor: @preconcurrency AXChartDescriptorRepresentable {
    let make: () -> AXChartDescriptor

    func makeChartDescriptor() -> AXChartDescriptor {
        let snapshot = make()
        let descriptor = AXChartDescriptor(title: snapshot.title, xAxis: snapshot.xAxis, yAxis: snapshot.yAxis, series: snapshot.series)
        descriptor.contentDirection = snapshot.contentDirection
        return descriptor
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        let updated = make()
        descriptor.title = updated.title
        descriptor.xAxis = updated.xAxis
        descriptor.yAxis = updated.yAxis
        descriptor.series = updated.series
        descriptor.contentDirection = updated.contentDirection
    }
}

extension View {
    func chartAccessibility(
        title: Text? = nil, summary: @autoclosure @escaping () -> Text, selection: @autoclosure @escaping () -> ChartMarkSelection? = nil,
        data: @escaping (ChartDescriptorStrings) -> ChartAccessibilityData
    ) -> some View {
        modifier(
            ChartAccessibilityElement(title: title, summary: summary, selection: selection) { environment in
                let strings = ChartDescriptorStrings(environment)
                return data(strings).descriptor(title: environment.title, strings: strings)
            })
    }
}

struct ChartAccessibilityElement: ViewModifier {
    var title: Text?
    let summary: () -> Text
    var selection: () -> ChartMarkSelection? = { nil }
    let makeDescriptor: (ChartAccessibilityEnvironment) -> AXChartDescriptor
    private let summaries = ChartLayoutCache<ChartAccessibilityEnvironment, Text>()
    private let descriptors = ChartLayoutCache<ChartAccessibilityEnvironment, AXChartDescriptor>()
    @State private var focus = ChartMarkSelection.Focus()
    @Environment(\.chartAccessibilityTitle) private var frameTitle
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        let environment = ChartAccessibilityEnvironment(
            locale: locale, calendar: calendar, timeZone: timeZone, layoutDirection: direction, title: title ?? frameTitle)
        content.accessibilityRepresentation {
            let summary = summaries.value(for: environment, make: summary)
            let descriptor = ChartDescriptor {
                descriptors.value(for: environment) { makeDescriptor(environment) }
            }
            let marks = selection()
            let index = focus.resolve(in: marks)
            let value = environment.title != nil && !focus.hasAdjusted ? summary : index.flatMap { marks?.value($0) }
            let chart = Rectangle()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(environment.title ?? summary)
                .accessibilityValue(value ?? summary, isEnabled: value != nil)
                .accessibilityChartDescriptor(descriptor)
            if let marks {
                chart.accessibilityHint(Text("Activate the focused mark.", bundle: .module), isEnabled: index != nil)
                    .accessibilityAdjustableAction { direction in
                        if let next = focus.adjusted(direction, in: marks) { focus = next }
                    }
                    .accessibilityAction(.default) {
                        if let current = focus.resolve(in: marks) { marks.activate(current) }
                    }
            } else {
                chart.accessibilityAddTraits(.isImage)
            }
        }
    }
}

func chartSummary(_ readings: [Text]) -> Text {
    readings.dropFirst().reduce(readings.first ?? Text("No data", bundle: .module)) { Text("\($0)\n\($1)", bundle: .module) }
}
