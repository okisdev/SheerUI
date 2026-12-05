import SwiftUI

public struct StateStrip: View {
    public enum State: Sendable {
        case running, starting, failed, stopped

        fileprivate var label: Text { Text(resource) }

        fileprivate var resource: LocalizedStringResource {
            switch self {
            case .running: LocalizedStringResource("Running", bundle: .module)
            case .starting: LocalizedStringResource("Starting", bundle: .module)
            case .failed: LocalizedStringResource("Failed", bundle: .module)
            case .stopped: LocalizedStringResource("Stopped", bundle: .module)
            }
        }
    }

    public struct Span: Equatable, Sendable {
        public var start: Date
        public var end: Date
        public var state: State

        public init(start: Date, end: Date, state: State) {
            self.start = start
            self.end = end
            self.state = state
        }
    }

    public typealias Mark = Tick

    public struct Tick {
        public var date: Date
        public var name: Text

        public var label: Text {
            get { name }
            set { name = newValue }
        }

        public init(date: Date, label: Text) {
            self.init(date: date, name: label)
        }

        public init(date: Date, label: LocalizedStringKey) {
            self.init(date: date, label: Text(label))
        }

        public init(date: Date, name: Text) {
            self.date = date
            self.name = name
        }

        public init(date: Date, name: LocalizedStringKey) {
            self.init(date: date, name: Text(name))
        }
    }

    public struct Row {
        public var name: Text
        public var spans: [Span]
        public var ticks: [Tick]

        public init(name: Text, spans: [Span], ticks: [Tick] = []) {
            self.name = name
            self.spans = spans
            self.ticks = ticks
        }

        public init(name: LocalizedStringKey, spans: [Span], ticks: [Tick] = []) {
            self.init(name: Text(name), spans: spans, ticks: ticks)
        }

        public var marks: [Mark] {
            get { ticks }
            set { ticks = newValue }
        }

        public init(name: Text, spans: [Span], marks: [Mark]) {
            self.init(name: name, spans: spans, ticks: marks)
        }

        public init(name: LocalizedStringKey, spans: [Span], marks: [Mark]) {
            self.init(name: Text(name), spans: spans, marks: marks)
        }

        func visibleSpans(in domain: ClosedRange<Date>) -> [(span: Span, interval: Range<Date>)] {
            spans.compactMap { span -> (span: Span, interval: Range<Date>)? in
                let start = max(span.start, domain.lowerBound)
                let end = min(span.end, domain.upperBound)
                guard start < end else { return nil }
                return (span, start..<end)
            }.sorted { $0.span.start < $1.span.start }
        }
    }

    struct Run {
        let interval: Range<Date>
        let state: State?

        var label: Text { state?.label ?? Text("Not recorded", bundle: .module) }

        func tooltip(timeZone: TimeZone) -> Text {
            let seconds = interval.upperBound.timeIntervalSince(interval.lowerBound)
            guard let duration = chartDurationText(seconds) else { return label }
            var style = Date.IntervalFormatStyle(timeZone: timeZone).hour().minute()
            if seconds < 60 { style = style.second() }
            let times = Text(interval, format: style)
            return Text("\(label)\n\(times) (\(duration))", bundle: .module)
        }
    }

    struct Band {
        let name: Text
        let runs: [Run]
        let marks: [Mark]
        let totals: [State?: TimeInterval]

        init(_ row: Row, in domain: ClosedRange<Date>) {
            name = row.name
            marks = row.marks.filter { domain.contains($0.date) }.sorted { $0.date < $1.date }
            var remaining = row.visibleSpans(in: domain)[...]
            var active: [Span] = []
            var cursor = domain.lowerBound
            var runs: [Run] = []
            var totals: [State?: TimeInterval] = [:]
            while cursor < domain.upperBound {
                while let next = remaining.first, next.interval.lowerBound <= cursor {
                    active.append(next.span)
                    remaining.removeFirst()
                }
                while let top = active.last, top.end <= cursor { active.removeLast() }
                let end = min(active.last?.end ?? domain.upperBound, remaining.first?.interval.lowerBound ?? domain.upperBound)
                runs.append(Run(interval: cursor..<end, state: active.last?.state))
                totals[active.last?.state, default: 0] += end.timeIntervalSince(cursor)
                cursor = end
            }
            self.runs = runs
            self.totals = totals
        }

        func tooltip(at x: CGFloat, scale: RowTimeScale, timeZone: TimeZone) -> Text? {
            guard scale.width > 0, (0...scale.width).contains(x) else { return nil }
            let date = scale.date(at: x)
            if let mark = marks.nearest(to: date, by: \.date), abs(scale.x(mark.date) - x) <= 4 {
                let time = Text(mark.date, format: Date.FormatStyle(timeZone: timeZone).hour().minute().second())
                return Text("\(mark.label)\n\(time)", bundle: .module)
            }
            let index = runs.insertionIndex(for: date, by: \.interval.lowerBound)
            if index < runs.count, runs[index].interval.lowerBound == date { return runs[index].tooltip(timeZone: timeZone) }
            return index > 0 ? runs[index - 1].tooltip(timeZone: timeZone) : nil
        }
    }

    @Environment(\.pixelLength) private var pixel
    @Environment(\.timeZone) private var timeZone
    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hidden
    private let rows: [Band]
    private let domain: ClosedRange<Date>

    public init(rows: [Row], domain: ClosedRange<Date>) {
        self.rows = rows.map { Band($0, in: domain) }
        self.domain = domain
    }

    public var body: some View {
        let visible = rows.indices.filter { !hidden.contains($0) }
        let totals = visible.reduce(into: [State?: TimeInterval]()) { $0.merge(rows[$1].totals, uniquingKeysWith: +) }
        let order: [State?] = [.running, .starting, .failed, .stopped, nil]
        let states = order.filter { totals[$0] != nil }
        VStack(alignment: .leading, spacing: 0) {
            if !visible.isEmpty {
                TimeRowColumns {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(visible, id: \.self) { index in
                            rows[index].name.lineLimit(1).frame(height: 24)
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(visible, id: \.self) { index in
                                band(for: rows[index]).chartRowBounds(index)
                            }
                        }
                        .chartRowTooltips(domain: domain) { index, point, size in
                            guard rows.indices.contains(index) else { return nil }
                            return rows[index].tooltip(at: point.x, scale: RowTimeScale(domain: domain, width: size.width), timeZone: timeZone)
                        }
                        RowTimeAxis(domain: domain)
                    }
                }
                legend(states: states, totals: totals)
            }
        }
        .textRole(.rowMeta)
        .foregroundStyle(theme.palette.secondaryInk)
        .transaction { $0.animation = nil }
        .chartAccessibility(
            summary: chartSummary(
                states.compactMap { state in
                    guard let duration = chartDurationText(totals[state, default: 0]) else { return nil }
                    let name = state?.label ?? Text("Not recorded", bundle: .module)
                    return Text("\(name): \(duration)", bundle: .module)
                })
        ) { strings in
            ChartAccessibilityData(
                xAxis: .date, yFormat: strings.duration,
                series: visible.map { index in
                    let row = rows[index]
                    let runs = row.runs.map { run in
                        var resource = run.state?.resource ?? LocalizedStringResource("Not recorded", bundle: .module)
                        resource.locale = strings.environment.locale
                        let name = String(localized: resource)
                        let details = chartSpanDetails(
                            run.interval, locale: resource.locale, calendar: strings.environment.calendar, timeZone: strings.environment.timeZone)
                        return ChartAccessibilityData.Point(
                            x: run.interval.lowerBound.timeIntervalSinceReferenceDate,
                            y: run.interval.upperBound.timeIntervalSince(run.interval.lowerBound),
                            label: strings.localized("\(name)\n\(details.interval) (\(details.duration))"))
                    }
                    let marks = row.marks.map { ChartAccessibilityData.Point(x: $0.date.timeIntervalSinceReferenceDate, label: strings.resolve($0.name)) }
                    return .init(name: strings.resolve(row.name), points: (runs + marks).sorted { $0.x < $1.x })
                })
        }
    }

    private func legend(states: [State?], totals: [State?: TimeInterval]) -> some View {
        return SummaryLayout(spacing: 8) {
            ForEach(states, id: \.self) { state in
                HStack(spacing: 4) {
                    fill(for: state)
                        .frame(width: 12, height: 8)
                        .clipShape(.rect(cornerRadius: 2))
                        .accessibilityHidden(true)
                    state?.label ?? Text("Not recorded", bundle: .module)
                    chartDurationText(totals[state, default: 0]).monospacedDigit()
                }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder private func fill(for state: State?) -> some View {
        if let state {
            ChartPalette.state(state, in: theme.palette)
        } else {
            Canvas { context, size in
                var path = Path()
                for x in stride(from: -size.height, to: size.width, by: 4) {
                    path.move(to: CGPoint(x: x, y: size.height))
                    path.addLine(to: CGPoint(x: x + size.height, y: 0))
                }
                context.stroke(path, with: .color(theme.palette.ink.opacity(0.08)), lineWidth: 1)
            }
        }
    }

    private func band(for row: Band) -> some View {
        GeometryReader { geometry in
            let scale = RowTimeScale(domain: domain, width: geometry.size.width)
            let midY = geometry.size.height / 2
            ZStack {
                ForEach(row.runs, id: \.interval.lowerBound) { run in
                    let start = scale.x(run.interval.lowerBound)
                    let end = scale.x(run.interval.upperBound)
                    let width = max(pixel, end - start)
                    let left = min(start, max(0, scale.width - width))
                    fill(for: run.state)
                        .frame(width: width, height: 14)
                        .clipShape(.rect(cornerRadius: 4))
                        .position(x: left + width / 2, y: midY)
                        .zIndex(end - start < pixel ? 1 : 0)
                }
                ForEach(row.marks.indices, id: \.self) { index in
                    let mark = row.marks[index]
                    Rectangle()
                        .frame(width: 2, height: 18)
                        .overlay(alignment: .top) { Rectangle().frame(width: 6, height: 2) }
                        .foregroundStyle(theme.palette.ink)
                        .opacity(0.6)
                        .position(x: scale.x(mark.date), y: midY)
                        .zIndex(2)
                }
            }
            .clipped()
        }
        .frame(height: 24)
    }
}

private extension ChartPalette {
    static func state(_ state: StateStrip.State, in palette: Theme.Palette) -> Color {
        switch state {
        case .running: palette.ok
        case .starting: palette.warning
        case .failed: palette.danger
        case .stopped: palette.tertiaryInk
        }
    }
}
