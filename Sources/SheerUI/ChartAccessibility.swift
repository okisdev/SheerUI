import Accessibility
import SwiftUI

struct ChartAccessibilityText: FormatStyle {
    final class Reading: Equatable {
        let description: () -> String

        init(_ description: @escaping () -> String) {
            self.description = description
        }

        static func == (lhs: Reading, rhs: Reading) -> Bool { lhs === rhs }
    }

    func format(_ value: Reading) -> String { value.description() }

    static func deferred(_ description: @escaping () -> String) -> Text {
        Text(Reading(description), format: Self())
    }
}

struct SampleChartAccessibility: AXChartDescriptorRepresentable {
    let readings: SampleChartReadings
    let environment: EnvironmentValues

    private var data: SampleChartData { readings.data }
    var label: Text { Text("Chart", bundle: .module) }
    var value: Text { ChartAccessibilityText.deferred { summary } }

    private var summary: String {
        let summaries = readings.runs.enumerated().compactMap { index, runs -> String? in
            guard let latest = runs.last?.points.last?.value, let peak = runs.lazy.flatMap(\.points).map(\.value).max() else { return nil }
            let latestValue = data.format(latest)
            let peakValue = latest == peak ? latestValue : data.format(peak)
            let name = data.series[index].name._resolveText(in: environment)
            let values = String(
                localized: LocalizedStringResource("Latest \(latestValue), peak \(peakValue)", locale: environment.locale, bundle: .module))
            return "\(name)\n\(values)"
        }
        return summaries.isEmpty ? Text("No data", bundle: .module)._resolveText(in: environment) : summaries.joined(separator: "\n")
    }

    func makeChartDescriptor() -> AXChartDescriptor {
        let descriptor = AXChartDescriptor(title: label._resolveText(in: environment), xAxis: xAxis, yAxis: yAxis, series: series)
        descriptor.contentDirection = direction
        return descriptor
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        descriptor.title = label._resolveText(in: environment)
        descriptor.xAxis = xAxis
        descriptor.yAxis = yAxis
        descriptor.series = series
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
            gridlinePositions: ChartAxes.valueTicks(in: domain),
            valueDescriptionProvider: data.format)
    }

    private var series: [AXDataSeriesDescriptor] {
        var series = readings.runs.enumerated().compactMap { index, runs -> AXDataSeriesDescriptor? in
            guard !runs.isEmpty else { return nil }
            return AXDataSeriesDescriptor(
                name: data.series[index].name._resolveText(in: environment), isContinuous: runs.count == 1 && data.mode != .step,
                dataPoints: runs.flatMap { run in
                    run.points.map { AXDataPoint(x: $0.date.timeIntervalSinceReferenceDate, y: $0.value) }
                })
        }
        if let projection = data.projection {
            series.append(
                AXDataSeriesDescriptor(
                    name: projection.name._resolveText(in: environment), isContinuous: true,
                    dataPoints: [
                        AXDataPoint(x: projection.start.timeIntervalSinceReferenceDate, y: projection.startValue),
                        AXDataPoint(x: projection.crossing.timeIntervalSinceReferenceDate, y: projection.endValue)
                    ]))
        }
        series += data.references.map { reference in
            AXDataSeriesDescriptor(
                name: reference.name._resolveText(in: environment), isContinuous: true,
                dataPoints: [data.domain.lowerBound, data.domain.upperBound].map {
                    AXDataPoint(x: $0.timeIntervalSinceReferenceDate, y: reference.value)
                })
        }
        return series
    }
}
