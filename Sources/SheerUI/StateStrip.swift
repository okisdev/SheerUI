import SwiftUI

public struct StateStrip: View {
    public enum State: Sendable {
        case running, starting, failed, stopped

        fileprivate var label: Text {
            switch self {
            case .running: Text("Running", bundle: .module)
            case .starting: Text("Starting", bundle: .module)
            case .failed: Text("Failed", bundle: .module)
            case .stopped: Text("Stopped", bundle: .module)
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

        var accessibilityInterval: Text { Text(interval, format: .interval.year().month().day().hour().minute().second()) }

        var summary: Text {
            let duration = Text(interval, format: .components(style: .abbreviated, fields: [.day, .hour, .minute, .second]))
            return Text("\(label)\n\(accessibilityInterval) (\(duration))", bundle: .module)
        }

        func tooltip(timeZone: TimeZone) -> Text {
            let seconds = interval.upperBound.timeIntervalSince(interval.lowerBound)
            var style = Date.IntervalFormatStyle(timeZone: timeZone).hour().minute()
            if seconds < 60 { style = style.second() }
            let times = Text(interval, format: style)
            return Text("\(label)\n\(times) (\(StateStrip.duration(seconds)))", bundle: .module)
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

    nonisolated private static func duration(_ seconds: TimeInterval) -> Text {
        Text(Duration.seconds(seconds), format: .units(allowed: [.days, .hours, .minutes, .seconds, .milliseconds], width: .abbreviated, maximumUnitCount: 2))
    }

    public var body: some View {
        let visible = rows.indices.filter { !hidden.contains($0) }
        if !visible.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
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
                legend(for: visible)
            }
            .textRole(.rowMeta)
            .foregroundStyle(theme.palette.secondaryInk)
            .transaction { $0.animation = nil }
        }
    }

    private func legend(for visible: [Int]) -> some View {
        let totals = visible.reduce(into: [State?: TimeInterval]()) { $0.merge(rows[$1].totals, uniquingKeysWith: +) }
        let order: [State?] = [.running, .starting, .failed, .stopped, nil]
        return SummaryLayout(spacing: 8) {
            ForEach(order.filter { totals[$0] != nil }, id: \.self) { state in
                HStack(spacing: 4) {
                    fill(for: state)
                        .frame(width: 12, height: 8)
                        .clipShape(.rect(cornerRadius: 2))
                        .accessibilityHidden(true)
                    state?.label ?? Text("Not recorded", bundle: .module)
                    Self.duration(totals[state, default: 0]).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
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
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("\(row.name)\n\(run.label)", bundle: .module))
                        .accessibilityValue(run.accessibilityInterval)
                        .accessibilityHint(run.summary)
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
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("\(row.name)\n\(mark.label)", bundle: .module))
                        .accessibilityValue(Text(mark.date, format: .dateTime))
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
