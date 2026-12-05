import SwiftUI

public struct DotTimeline<ID: Hashable>: View {
    public struct Item: Identifiable {
        public var date: Date
        public var hue: ChartHue
        public var tone: KeyPath<Theme.Palette, Color> {
            get { hue.tone }
            set { hue = .tone(newValue) }
        }
        public var name: Text
        public var id: ID

        public init(date: Date, hue: ChartHue, name: Text, id: ID) {
            self.date = date
            self.hue = hue
            self.name = name
            self.id = id
        }

        public init(date: Date, hue: ChartHue, name: LocalizedStringKey, id: ID) {
            self.init(date: date, hue: hue, name: Text(name), id: id)
        }

        public init(date: Date, tone: KeyPath<Theme.Palette, Color>, name: Text, id: ID) {
            self.init(date: date, hue: .tone(tone), name: name, id: id)
        }

        public init(date: Date, tone: KeyPath<Theme.Palette, Color>, name: LocalizedStringKey, id: ID) {
            self.init(date: date, tone: tone, name: Text(name), id: id)
        }
    }

    public struct Lane {
        public var name: Text
        public var items: [Item]
        public var value: Text?

        public init(name: Text, items: [Item], value: Text? = nil) {
            self.name = name
            self.items = items
            self.value = value
        }

        public init(name: LocalizedStringKey, items: [Item], value: Text? = nil) {
            self.init(name: Text(name), items: items, value: value)
        }
    }

    struct Mark: Identifiable {
        let item: Item
        let x: CGFloat
        let level: Int
        var overflow: [Item] = []
        var id: ID { item.id }
        var y: CGFloat { CGFloat(3 - level) * DotTimeline.diameter }
    }

    @MainActor private final class PreparedLane {
        let index: Int
        let lane: Lane
        var badgeSizes: [ID: CGSize] = [:]
        private let layout = ChartLayoutCache<CGFloat, [Mark]>()

        init(index: Int, lane: Lane) {
            self.index = index
            self.lane = lane
        }

        func marks(on scale: RowTimeScale) -> [Mark] {
            layout.value(for: scale.width) { swarm(lane.items, on: scale) }
        }
    }

    @Environment(\.chartHiddenSeries) private var hidden
    private let lanes: [PreparedLane]
    private let domain: ClosedRange<Date>
    private let onSelect: (ID) -> Void
    @Environment(\.theme) private var theme
    nonisolated private static var diameter: CGFloat { 7 }

    public init(lanes: [Lane], domain: ClosedRange<Date>, onSelect: @escaping (ID) -> Void) {
        self.lanes = lanes.enumerated().map { index, lane in
            var visible = lane
            visible.items = lane.items.filter { domain.contains($0.date) }.sorted { $0.date < $1.date }
            return PreparedLane(index: index, lane: visible)
        }
        self.domain = domain
        self.onSelect = onSelect
    }

    static func swarm(_ sortedItems: [Item], on scale: RowTimeScale) -> [Mark] {
        var marks: [Mark] = []
        var last = [Int]()
        for item in sortedItems {
            let x = scale.x(item.date)
            if let level = last.firstIndex(where: { x - marks[$0].x >= diameter }) {
                last[level] = marks.count
                marks.append(Mark(item: item, x: x, level: level))
            } else if last.count < 3 {
                let level = last.count
                last.append(marks.count)
                marks.append(Mark(item: item, x: x, level: level))
            } else {
                marks[last[2]].overflow.append(item)
            }
        }
        return marks
    }

    static func hit(at point: CGPoint, marks: [Mark], badgeSizes: [ID: CGSize] = [:]) -> Mark? {
        marks.last { mark in
            let badge = mark.overflow.isEmpty ? nil : badgeSizes[mark.id]
            return abs(mark.x - point.x) <= (badge?.width ?? diameter) / 2 && abs(mark.y - point.y) <= (badge?.height ?? diameter) / 2
        }
    }

    public var body: some View {
        let visible = lanes.visibleChartSeries(hiding: hidden)
        TimeChartRows(rows: visible, name: \.lane.name, value: \.lane.value, domain: domain) { lane, scale, point in
            guard let mark = Self.hit(at: point, marks: lane.marks(on: scale), badgeSizes: lane.badgeSizes) else { return nil }
            return mark.overflow.isEmpty ? mark.item.name : Text("\(mark.overflow.count + 1) events", bundle: .module)
        } marks: { lane, scale, _ in
            let marks = lane.marks(on: scale)
            ZStack {
                ForEach(marks) { mark in
                    markView(mark, in: lane).position(x: mark.x, y: mark.y)
                }
            }
            .transaction { $0.animation = nil }
        }
        .chartAccessibility(summary: Text("\(visible.reduce(0) { $0 + $1.lane.items.count }) events", bundle: .module), selection: selection(in: visible)) {
            strings in
            ChartAccessibilityData(
                xAxis: .date,
                series: visible.map { lane in
                    .init(
                        name: strings.resolve(lane.lane.name),
                        points: lane.lane.items.map { .init(x: $0.date.timeIntervalSinceReferenceDate, label: strings.resolve($0.name)) })
                })
        }
    }

    private struct FocusID: Hashable {
        let lane: Int
        let item: ID
    }

    private func selection(in lanes: [PreparedLane]) -> ChartMarkSelection {
        let items = lanes.flatMap { lane in lane.lane.items.map { (lane: lane, item: $0) } }
        return ChartMarkSelection(count: items.count, ids: items.map { FocusID(lane: $0.lane.index, item: $0.item.id) }) { index in
            let (lane, item) = items[index]
            return chartSummary([lane.lane.name, item.name, Text(item.date, format: .dateTime.year().month().day().hour().minute().second())])
        } activate: {
            onSelect(items[$0].item.id)
        }
    }

    @ViewBuilder private func markView(_ mark: Mark, in lane: PreparedLane) -> some View {
        if mark.overflow.isEmpty {
            Button {
                onSelect(mark.id)
            } label: {
                Circle().fill(mark.item.hue.style(in: theme.palette))
                    .frame(width: Self.diameter, height: Self.diameter)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        } else {
            #if os(macOS)
            PopUpMenu {
                MenuItem(mark.item.name) { onSelect(mark.id) }
                ForEach(mark.overflow) { item in
                    MenuItem(item.name) { onSelect(item.id) }
                }
            } label: {
                overflowLabel(mark)
            }
            .onGeometryChange(for: CGSize.self, of: \.size) { lane.badgeSizes[mark.id] = $0 }
            #else
            Menu {
                Button {
                    onSelect(mark.id)
                } label: {
                    mark.item.name
                }
                ForEach(mark.overflow) { item in
                    Button {
                        onSelect(item.id)
                    } label: {
                        item.name
                    }
                }
            } label: {
                overflowLabel(mark)
            }
            .onGeometryChange(for: CGSize.self, of: \.size) { lane.badgeSizes[mark.id] = $0 }
            #endif
        }
    }

    private func overflowLabel(_ mark: Mark) -> some View {
        Text(mark.overflow.count + 1, format: .number)
            .textRole(.caption)
            .monospacedDigit()
            .foregroundStyle(theme.palette.ink)
            .fixedSize()
    }
}
