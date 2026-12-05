import Accessibility
import AppKit
import SwiftUI
import Testing

@testable import SheerUI

@MainActor
struct SampleChartPerformanceTests {
    @Test func descriptorUsesCallerNamesAndLocalizesResourcesInOriginalSeriesOrder() {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let points = [(date: date, value: 1.0)]
        let gapped = [(date: date, value: Double?(2))]
        let plain = String("Measured")
        let resource = LocalizedStringResource("No data", bundle: .module)
        let key: LocalizedStringKey = "Label \(Text(1.5, format: .number))"
        var changed = ChartSeries(name: plain, slot: 0, points: gapped)
        changed.name = Text(verbatim: "Replacement")
        let chart = SampleChart(
            series: [
                ChartSeries(name: plain, slot: 0, points: points), ChartSeries(name: resource, slot: 1, points: gapped),
                ChartSeries(name: Text("Styled").bold(), slot: 2, points: points), changed, ChartSeries(name: key, slot: 4, points: points)
            ], references: [.init(value: 2, name: Text("Target").italic())]
        ) { $0.formatted() }
        var environment = ChartAccessibilityEnvironment(locale: .current, calendar: .current, timeZone: .current, layoutDirection: .leftToRight)
        environment.locale = Locale(identifier: "en_US")
        let descriptor = SampleChartAccessibility(readings: chart.presentation.readings(hidden: []), environment: environment).makeChartDescriptor()
        #expect(descriptor.series.map(\.name) == [plain, "No data", "Styled", "Replacement", "Label 1.5", "Target"])
        environment.locale = Locale(identifier: "fr")
        environment.title = Text("Chart", bundle: .module)
        SampleChartAccessibility(readings: chart.presentation.readings(hidden: [0]), environment: environment).updateChartDescriptor(descriptor)
        #expect(descriptor.title == "Graphique")
        #expect(descriptor.series.map(\.name) == ["Aucune donnée", "Styled", "Replacement", "Label 1,5", "Target"])
        SampleChartAccessibility(readings: chart.presentation.readings(hidden: [0, 1]), environment: environment).updateChartDescriptor(descriptor)
        #expect(descriptor.series.map(\.name) == ["Styled", "Replacement", "Label 1,5", "Target"])
    }

    @Test func chartBodyLimitsFormatterCalls() throws {
        let dates = (0..<500).map { Date(timeIntervalSinceReferenceDate: Double($0)) }
        let series = (0..<14).map { index in
            ChartSeries(name: Text(verbatim: "Series \(index)"), slot: index, points: dates.enumerated().map { ($0.element, Double($0.offset + index)) })
        }
        var formatted: [Double] = []
        let chart = SampleChart(series: series, height: 260) {
            formatted.append($0)
            return "Reading \($0)"
        }
        _ = NSApplication.shared
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 260)
        let host = NSHostingView(rootView: chart.frame(width: frame.width, height: frame.height).environment(\.accessibilityEnabled, true))
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        #expect(!formatted.isEmpty)
        #expect(formatted.count <= 2 * series.count)

        let renderCallCount = formatted.count
        var environment = ChartAccessibilityEnvironment(locale: .current, calendar: .current, timeZone: .current, layoutDirection: .leftToRight)
        environment.locale = Locale(identifier: "en_US")
        environment.timeZone = .gmt
        let accessibility = SampleChartAccessibility(readings: chart.presentation.readings(hidden: []), environment: environment)
        let descriptor = accessibility.makeChartDescriptor()
        let descriptorCallCount = formatted.count
        #expect(descriptorCallCount - renderCallCount <= series.count)
        let xAxis = try #require(descriptor.xAxis as? AXNumericDataAxisDescriptor)
        let yAxis = try #require(descriptor.yAxis)
        #expect(xAxis.range == 0...499)
        let style = Date.FormatStyle(locale: environment.locale, calendar: environment.calendar, timeZone: environment.timeZone)
            .year().month().day().hour().minute().second()
        #expect(xAxis.valueDescriptionProvider(499) == dates[499].formatted(style))
        #expect(descriptor.series.count == series.count)
        for (index, item) in descriptor.series.enumerated() {
            #expect(item.name == "Series \(index)")
            #expect(item.dataPoints.map { $0.xValue.__number } == dates.map(\.timeIntervalSinceReferenceDate))
            #expect(item.dataPoints.compactMap { $0.yValue?.__number } == series[index].points.map(\.value))
        }
        #expect(yAxis.valueDescriptionProvider(499) == "Reading 499.0")
        #expect(formatted.count == descriptorCallCount + 1)
    }

    @Test(.enabled(if: !_isDebugAssertConfiguration())) func stackedChartRenderTime() throws {
        let dates = (0..<2000).map { Date(timeIntervalSinceReferenceDate: Double($0)) }
        let series = (0..<14).map { index in
            let points = dates.enumerated().map { i, date in
                (date, 2 + sin(Double(i) * 0.012 + Double(index)))
            }
            return ChartSeries(name: Text(verbatim: "Series \(index)"), slot: index, points: points)
        }
        let clock = ContinuousClock()
        var measurements: [Duration] = []
        for _ in 0..<4 {
            let elapsed = try clock.measure {
                let chart = SampleChart(series: series, mode: .stacked, height: 260) { String(Int($0)) }
                let image = ImageRenderer(content: chart.frame(width: 1000, height: 260))
                _ = try #require(image.cgImage)
            }
            measurements.append(elapsed)
            print("Stacked chart render \(elapsed)")
        }
        let median = measurements.dropFirst().sorted()[1]
        #expect(median < .milliseconds(50))
    }
}
