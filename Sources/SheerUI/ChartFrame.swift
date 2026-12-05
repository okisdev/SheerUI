import SwiftUI

public enum ChartFrameState {
    case loading
    case empty(Text)
    case failed(Text)
    case loaded
    case switching

    public static func empty(_ message: LocalizedStringKey) -> Self { .empty(Text(message)) }
    public static func failed(_ message: LocalizedStringKey) -> Self { .failed(Text(message)) }
}

extension EnvironmentValues {
    /// Every form that draws series reads these hidden indices in the original input order, independent of palette slots.
    @Entry public var chartHiddenSeries: Set<Int> = []
    @Entry var chartLegendSelection: Binding<Set<Int>>?
    @Entry var chartHighlightedSlot: Binding<Int?>?
    @Entry var chartPlotHeight: CGFloat?
}

extension View {
    /// Shares the palette slot under the pointer between the part charts in this view and anything else that lists the same parts,
    /// so hovering either one marks the other.
    public func chartHighlightedSlot(_ slot: Binding<Int?>) -> some View {
        environment(\.chartHighlightedSlot, slot)
    }

    /// Shares hidden series between a legend and the chart forms in this view.
    public func chartLegendSelection(_ hidden: Binding<Set<Int>>) -> some View {
        modifier(ChartLegendSelection(hidden: hidden))
    }
}

private struct ChartLegendSelection: ViewModifier {
    @Binding var hidden: Set<Int>

    func body(content: Content) -> some View {
        content.environment(\.chartLegendSelection, $hidden).environment(\.chartHiddenSeries, hidden)
    }
}

extension Theme.Density {
    var chartHeight: CGFloat { self == .compact ? 96 : length(160) }
}

public struct ChartReading: View {
    let value: Text
    let denominator: Text?
    @Environment(\.theme) private var theme

    public init(value: Text, denominator: Text? = nil) {
        self.value = value
        self.denominator = denominator
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.space4) {
            value.textRole(.figure).foregroundStyle(theme.palette.ink).contentTransition(.numericText())
            if let denominator {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.space4) {
                    Text(verbatim: "/")
                    denominator
                }
                .textRole(.rowMeta)
                .foregroundStyle(theme.palette.secondaryInk)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

public struct ChartFact {
    let label: Text
    let value: Text

    public init(label: Text, value: Text) {
        self.label = label
        self.value = value
    }

    public init(label: LocalizedStringKey, value: Text) {
        self.init(label: Text(label), value: value)
    }
}

public struct ChartFrame<Content: View>: View {
    private let style: Theme.GroupSurface
    private var reservesValueRow = false
    private let title: Text
    private let trailing: Text?
    private let reading: ChartReading?
    private let facts: [ChartFact]
    private let detail: Text?
    private let legend: ChartLegend?
    private let state: ChartFrameState
    private let height: CGFloat?
    private let content: Content
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel
    @Environment(\.chartHiddenSeries) private var inheritedHidden
    @Environment(\.chartLegendSelection) private var selection
    @State private var hidden: Set<Int> = []

    /// - Parameter height: The plot height. Pass the form's own height when it exceeds the density default.
    public init(
        title: Text, value: Text? = nil, detail: Text? = nil, trailing: Text? = nil, legend: ChartLegend? = nil, state: ChartFrameState = .loaded,
        height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(title: title, value: value, detail: detail, facts: [], trailing: trailing, legend: legend, state: state, height: height, content: content)
        reservesValueRow = true
    }

    /// - Parameter height: The plot height. Pass the form's own height when it exceeds the density default.
    public init(
        title: LocalizedStringKey, value: Text? = nil, detail: Text? = nil, trailing: Text? = nil, legend: ChartLegend? = nil,
        state: ChartFrameState = .loaded, height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: Text(title), value: value, detail: detail, trailing: trailing, legend: legend, state: state, height: height, content: content)
    }

    /// - Parameter height: The plot height. Pass the form's own height when it exceeds the density default.
    public init(
        title: Text, trailing: Text? = nil, legend: ChartLegend? = nil, state: ChartFrameState = .loaded,
        height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(title: title, facts: [], trailing: trailing, legend: legend, state: state, height: height, content: content)
    }

    /// - Parameter height: The plot height. Pass the form's own height when it exceeds the density default.
    @_disfavoredOverload
    public init(
        title: Text, value: LocalizedStringKey? = nil, detail: LocalizedStringKey? = nil, trailing: LocalizedStringKey? = nil,
        legend: ChartLegend? = nil, state: ChartFrameState = .loaded, height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title, value: value.map { Text($0) }, detail: detail.map { Text($0) }, trailing: trailing.map { Text($0) }, legend: legend,
            state: state, height: height, content: content)
    }

    /// - Parameter height: The plot height. Pass the form's own height when it exceeds the density default.
    @_disfavoredOverload
    public init(
        title: Text, trailing: LocalizedStringKey?, legend: ChartLegend? = nil, state: ChartFrameState = .loaded,
        height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(title: title, trailing: trailing.map { Text($0) }, legend: legend, state: state, height: height, content: content)
    }

    /// - Parameter height: The plot height. Pass the form's own height when it exceeds the density default.
    public init(
        title: LocalizedStringKey, trailing: Text? = nil, legend: ChartLegend? = nil, state: ChartFrameState = .loaded,
        height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(title: title, facts: [], trailing: trailing, legend: legend, state: state, height: height, content: content)
    }

    /// - Parameter height: The plot height. Pass the form's own height when it exceeds the density default.
    @_disfavoredOverload
    public init(
        title: LocalizedStringKey, value: LocalizedStringKey? = nil, detail: LocalizedStringKey? = nil, trailing: LocalizedStringKey? = nil,
        legend: ChartLegend? = nil, state: ChartFrameState = .loaded, height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title, value: value.map { Text($0) }, detail: detail.map { Text($0) }, trailing: trailing.map { Text($0) }, legend: legend,
            state: state, height: height, content: content)
    }

    /// - Parameter height: The plot height. Pass the form's own height when it exceeds the density default.
    @_disfavoredOverload
    public init(
        title: LocalizedStringKey, trailing: LocalizedStringKey?, legend: ChartLegend? = nil, state: ChartFrameState = .loaded,
        height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(title: title, trailing: trailing.map { Text($0) }, legend: legend, state: state, height: height, content: content)
    }

    public init(
        style: Theme.GroupSurface, title: Text, value: Text? = nil, detail: Text? = nil, trailing: Text? = nil, legend: ChartLegend? = nil,
        state: ChartFrameState = .loaded, height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(
            style: style, title: title, value: value, detail: detail, facts: [], trailing: trailing, legend: legend, state: state, height: height,
            content: content)
    }

    public init(
        style: Theme.GroupSurface, title: LocalizedStringKey, value: Text? = nil, detail: Text? = nil, trailing: Text? = nil, legend: ChartLegend? = nil,
        state: ChartFrameState = .loaded, height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(
            style: style, title: Text(title), value: value, detail: detail, trailing: trailing, legend: legend, state: state, height: height, content: content)
    }

    @_disfavoredOverload
    public init(
        style: Theme.GroupSurface, title: Text, value: LocalizedStringKey? = nil, detail: LocalizedStringKey? = nil, trailing: LocalizedStringKey? = nil,
        legend: ChartLegend? = nil, state: ChartFrameState = .loaded, height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(
            style: style, title: title, value: value.map { Text($0) }, detail: detail.map { Text($0) }, trailing: trailing.map { Text($0) }, legend: legend,
            state: state, height: height, content: content)
    }

    @_disfavoredOverload
    public init(
        style: Theme.GroupSurface, title: LocalizedStringKey, value: LocalizedStringKey? = nil, detail: LocalizedStringKey? = nil,
        trailing: LocalizedStringKey? = nil, legend: ChartLegend? = nil, state: ChartFrameState = .loaded, height: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            style: style, title: Text(title), value: value, detail: detail, trailing: trailing, legend: legend, state: state, height: height, content: content)
    }

    public init(
        style: Theme.GroupSurface = .plain, title: Text, value: Text? = nil, reading: ChartReading? = nil, detail: Text? = nil, facts: [ChartFact] = [],
        trailing: Text? = nil, legend: ChartLegend? = nil, state: ChartFrameState = .loaded, height: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        self.style = style
        self.title = title
        self.reading = reading ?? value.map { ChartReading(value: $0) }
        self.detail = detail
        self.facts = Array(facts.prefix(2))
        self.trailing = trailing
        self.legend = legend
        self.state = state
        self.height = height
        self.content = content()
    }

    public init(
        style: Theme.GroupSurface = .plain, title: LocalizedStringKey, value: Text? = nil, reading: ChartReading? = nil, detail: Text? = nil,
        facts: [ChartFact] = [], trailing: Text? = nil, legend: ChartLegend? = nil, state: ChartFrameState = .loaded, height: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            style: style, title: Text(title), value: value, reading: reading, detail: detail, facts: facts, trailing: trailing, legend: legend,
            state: state, height: height, content: content)
    }

    public var body: some View {
        let height = max(0, height ?? theme.density.chartHeight)
        let count = legend?.items.count ?? 0
        let hidden = selection ?? $hidden
        ChartHoverBinding { hover in
            VStack(alignment: .leading, spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.space8) {
                        title.textRole(.sectionLabel)
                        Spacer(minLength: 0)
                        trailing.textRole(.rowMeta).foregroundStyle(theme.palette.secondaryInk)
                    }
                    VStack(alignment: .leading, spacing: Metrics.space4) {
                        title.textRole(.sectionLabel)
                        trailing.textRole(.rowMeta).foregroundStyle(theme.palette.secondaryInk)
                    }
                }
                .lineLimit(1)
                if let reading {
                    reading.padding(.top, Metrics.space6)
                }
                if !facts.isEmpty || detail != nil || (reservesValueRow && reading == nil) {
                    ZStack(alignment: .leading) {
                        if facts.isEmpty {
                            detail.foregroundStyle(theme.palette.secondaryInk)
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: Metrics.space16) {
                                ForEach(facts.indices, id: \.self) { index in
                                    HStack(alignment: .firstTextBaseline, spacing: Metrics.space4) {
                                        facts[index].label.foregroundStyle(theme.palette.secondaryInk)
                                        facts[index].value.foregroundStyle(theme.palette.ink)
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                        }
                        if reservesValueRow, reading == nil {
                            Text(verbatim: " ").textRole(.figure).frame(width: 0).hidden()
                        }
                    }
                    .textRole(.rowMeta)
                    .monospacedDigit()
                    .lineLimit(1)
                    .padding(.top, reading == nil ? Metrics.space6 : Metrics.space4)
                }
                if let legend {
                    legend
                        .environment(\.chartLegendSelection, hidden)
                        .padding(.top, Metrics.space16)
                }
                plot
                    .environment(\.chartAccessibilityTitle, title)
                    .environment(\.chartLegendSelection, legend == nil ? selection : hidden)
                    .environment(\.chartHiddenSeries, legend == nil ? inheritedHidden : ChartLegend.validSelection(hidden.wrappedValue, count: count))
                    .environment(\.chartPlotHeight, height)
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .clipped()
                    .padding(.top, Metrics.space16)
            }
            .padding(style == .card ? Metrics.space20 : 0)
            .background {
                if style == .card {
                    RoundedRectangle(cornerRadius: theme.radius.group).fill(theme.palette.group)
                }
            }
            .environment(\.chartHover, hover)
        }
        .onChange(of: count) { _, count in
            if legend != nil { hidden.wrappedValue = ChartLegend.validSelection(hidden.wrappedValue, count: count) }
        }
    }

    @ViewBuilder private var plot: some View {
        switch state {
        case .loading:
            Rectangle().fill(theme.palette.hairline).frame(height: pixel)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .accessibilityLabel(Text("Loading", bundle: .module))
        case .empty(let message), .failed(let message):
            message.textRole(.rowMeta).foregroundStyle(theme.palette.secondaryInk).lineLimit(1)
        case .loaded, .switching:
            content.switching(isSwitching)
        }
    }

    private var isSwitching: Bool {
        if case .switching = state { return true }
        return false
    }
}

public struct ChartLegend: View {
    public struct Item {
        let name: Text
        let slot: Int
        let value: (Date?) -> Text

        /// A nil moment requests the latest value.
        public init(name: Text, slot: Int, value: @escaping (Date?) -> Text) {
            self.name = name
            self.slot = slot
            self.value = value
        }

        public init(name: LocalizedStringKey, slot: Int, value: @escaping (Date?) -> Text) {
            self.init(name: Text(name), slot: slot, value: value)
        }
    }

    fileprivate let items: [Item]
    @Environment(\.chartLegendSelection) private var selection
    @State private var local: Set<Int> = []
    @Environment(\.theme) private var theme

    public init(items: [Item]) { self.items = items }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var body: some View {
        let hidden = selection ?? $local
        ChartHoverReader { hover in
            let date = hover.wrappedValue.date
            let values = items.map { $0.value(date) }
            HStack(spacing: theme.density.length(Metrics.space12)) {
                if items.isEmpty { Text(verbatim: " ") }
                ForEach(items.indices, id: \.self) { index in
                    label(index, value: values[index], hidden: false)
                        .anchorPreference(key: LegendMeasurements.self, value: .bounds) { .init(items: [$0]) }
                        .overlay {
                            overflowLabel(items.count - index)
                                .fixedSize()
                                .anchorPreference(key: LegendMeasurements.self, value: .bounds) { .init(overflow: [$0]) }
                        }
                }
            }
            .fixedSize()
            .hidden()
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .overlayPreferenceValue(LegendMeasurements.self) { anchors in
                GeometryReader { geometry in
                    let total = min(items.count, values.count)
                    let count = Self.visibleCount(
                        items: anchors.items.map { geometry[$0].width }, overflow: anchors.overflow.map { geometry[$0].width },
                        limit: total, available: geometry.size.width, spacing: theme.density.length(Metrics.space12))
                    row(count: count, total: total, values: values, hidden: hidden)
                        .animation(theme.motion.fast(reduceMotion: reduceMotion), value: date)
                }
            }
            .transformPreference(LegendMeasurements.self) { $0 = .defaultValue }
            .textRole(.rowMeta)
            .lineLimit(1)
        }
    }

    nonisolated static func visibleCount(items: [CGFloat], overflow: [CGFloat], limit: Int, available: CGFloat, spacing: CGFloat) -> Int {
        var prefix: CGFloat = 0
        var visible = 0
        let count = min(limit, items.count)
        for index in 0..<count {
            if overflow.indices.contains(index), prefix + overflow[index] <= available { visible = index }
            prefix += items[index] + spacing
        }
        return prefix - spacing <= available ? count : visible
    }

    private func label(_ index: Int, value: Text, hidden: Bool) -> some View {
        HStack(spacing: theme.density.length(Metrics.space4)) {
            dot(items[index], hidden: hidden)
            items[index].name
            value.monospacedDigit().foregroundStyle(theme.palette.secondaryInk).contentTransition(.numericText())
        }
    }

    private func overflowLabel(_ count: Int) -> some View {
        Text(count, format: .number.sign(strategy: .always())).monospacedDigit()
    }

    private func row(count: Int, total: Int, values: [Text], hidden: Binding<Set<Int>>) -> some View {
        HStack(spacing: theme.density.length(Metrics.space12)) {
            ForEach(0..<count, id: \.self) { index in
                let isHidden = hidden.wrappedValue.contains(index)
                if total > 1 {
                    Button {
                        Self.toggle(index, count: total, hidden: &hidden.wrappedValue)
                    } label: {
                        label(index, value: values[index], hidden: isHidden)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isHidden ? [] : .isSelected)
                } else {
                    label(index, value: values[index], hidden: isHidden)
                }
            }
            if count < total {
                #if os(macOS)
                PopUpMenu {
                    ForEach(count..<total, id: \.self) { index in
                        let item = items[index]
                        MenuItem(item.name, selected: !hidden.wrappedValue.contains(index)) {
                            Self.toggle(index, count: total, hidden: &hidden.wrappedValue)
                        } leading: {
                            dot(item, hidden: hidden.wrappedValue.contains(index))
                        } trailing: {
                            values[index].monospacedDigit()
                        }
                    }
                } label: {
                    overflowLabel(total - count)
                        .accessibilityLabel(chartOverflowLabel(total - count))
                }
                #else
                Menu {
                    ForEach(count..<total, id: \.self) { index in
                        Toggle(
                            isOn: Binding {
                                !hidden.wrappedValue.contains(index)
                            } set: { _ in
                                Self.toggle(index, count: total, hidden: &hidden.wrappedValue)
                            }
                        ) {
                            Text("\(items[index].name): \(values[index])", bundle: .module)
                        }
                    }
                } label: {
                    overflowLabel(total - count)
                        .accessibilityLabel(chartOverflowLabel(total - count))
                }
                #endif
            }
        }
        .fixedSize()
    }

    private func dot(_ item: Item, hidden: Bool) -> some View {
        Circle().strokeBorder(ChartPalette.color(item.slot), lineWidth: 1)
            .background { if !hidden { Circle().fill(ChartPalette.color(item.slot)) } }
            .frame(width: theme.density.length(Metrics.space6), height: theme.density.length(Metrics.space6))
    }

    nonisolated static func validSelection(_ hidden: Set<Int>, count: Int) -> Set<Int> {
        var valid = hidden.filter { (0..<count).contains($0) }
        if valid.count == count { valid.remove(0) }
        return valid
    }

    nonisolated static func toggle(_ index: Int, count: Int, hidden: inout Set<Int>) {
        hidden = validSelection(hidden, count: count)
        guard (0..<count).contains(index) else { return }
        if hidden.contains(index) {
            hidden.remove(index)
        } else if hidden.count + 1 < count {
            hidden.insert(index)
        }
    }
}

private struct LegendMeasurements: PreferenceKey {
    var items: [Anchor<CGRect>] = []
    var overflow: [Anchor<CGRect>] = []
    static var defaultValue: Self { Self() }
    static func reduce(value: inout Self, nextValue: () -> Self) {
        let next = nextValue()
        value.items += next.items
        value.overflow += next.overflow
    }
}

func chartOverflowLabel(_ count: Int) -> Text {
    Text("\(count) more series", bundle: .module)
}
