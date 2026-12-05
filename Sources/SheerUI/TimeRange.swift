import SwiftUI

public enum TimeRangeSelection<Preset: Hashable>: Hashable {
    case preset(Preset)
    case custom(start: Date, end: Date)

    fileprivate var draft: TimeRangeDraft? {
        guard case .custom(let start, let end) = self else { return nil }
        return TimeRangeDraft(start: start, end: end)
    }
}

extension TimeRangeSelection: Sendable where Preset: Sendable {}

enum TimeRangeShortcut: CaseIterable {
    case today, yesterday

    var title: Text {
        switch self {
        case .today: Text("Today", bundle: .module)
        case .yesterday: Text("Yesterday", bundle: .module)
        }
    }

    func draft(now: Date = .now, calendar: Calendar) -> TimeRangeDraft {
        let midnight = calendar.startOfDay(for: now)
        switch self {
        case .today: return TimeRangeDraft(start: midnight, end: now)
        case .yesterday: return TimeRangeDraft(start: calendar.startOfDay(for: midnight.addingTimeInterval(-1)), end: midnight)
        }
    }
}

struct TimeRangeDraft {
    var start: Date
    var end: Date
    private(set) var choosingEnd = false

    func isValid(now: Date = .now) -> Bool {
        start < end && end <= now
    }

    mutating func chooseDay(_ day: Date, calendar: Calendar, now: Date = .now) {
        let day = calendar.startOfDay(for: day)
        let anchor = choosingEnd ? calendar.startOfDay(for: start) : day
        if choosingEnd, anchor == day, let interval = calendar.dateInterval(of: .day, for: day) {
            start = interval.start
            end = interval.contains(now) ? now : interval.end
            choosingEnd = false
            return
        }
        start = calendar.placingTime(of: start, on: min(anchor, day))
        end = calendar.placingTime(of: end, on: max(anchor, day))
        choosingEnd.toggle()
    }

    func compactLabel(locale: Locale, calendar: Calendar, timeZone: TimeZone, now: Date = .now) -> String? {
        guard start <= end else { return nil }
        var calendar = calendar
        calendar.timeZone = timeZone
        var style = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: timeZone).hour().minute()
        if !calendar.isDate(start, inSameDayAs: now) || !calendar.isDate(end, inSameDayAs: now) {
            style = style.month(.abbreviated).day()
        }
        if !calendar.isDate(start, equalTo: end, toGranularity: .year) { style = style.year() }
        return style.format(start..<end)
    }
}

#if os(macOS)
private extension FocusedValues {
    @Entry var timeRangeEditorFocused: Bool?
}

public struct TimeRangeControl<Preset: Hashable>: View {
    private let presets: [(id: Preset, title: Text)]
    @Binding private var selection: TimeRangeSelection<Preset>
    @State private var lastPreset: Preset?
    @Environment(\.theme) private var theme
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.locale) private var locale

    public init(presets: [(id: Preset, title: Text)], selection: Binding<TimeRangeSelection<Preset>>) {
        self.presets = presets
        _selection = selection
    }

    public init(presets: [(id: Preset, title: LocalizedStringKey)], selection: Binding<TimeRangeSelection<Preset>>) {
        self.init(presets: presets.map { ($0.id, Text($0.title)) }, selection: selection)
    }

    public var body: some View {
        let title = currentTitle
        let reset = resetPreset
        let height = theme.density.dimension(Metrics.control)
        PopUpPanel {
            TimeRangePanel(presets: presets, selection: $selection)
                .environment(\.calendar, localCalendar)
        } label: {
            MenuCapsuleLabel(current: title, height: Metrics.control, accessoryWidth: reset == nil ? 0 : height)
        }
        .fixedSize()
        .accessibilityLabel(title)
        .overlay(alignment: .trailing) {
            if let reset {
                let label = Text("Reset", bundle: .module)
                Button {
                    selection = .preset(reset)
                } label: {
                    Label {
                        label
                    } icon: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .labelStyle(.iconOnly)
                    .font(.system(size: theme.density.length(Metrics.smallGlyph), weight: .semibold))
                    .foregroundStyle(theme.palette.secondaryInk)
                    .frame(width: height, height: height)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(label)
            }
        }
        .onChange(of: selection, initial: true) { _, value in
            if case .preset(let id) = value { lastPreset = id }
        }
    }

    private var localCalendar: Calendar {
        var result = calendar
        result.locale = locale
        result.firstWeekday = calendar.firstWeekday
        result.timeZone = timeZone
        return result
    }

    private var currentTitle: Text {
        if case .preset(let id) = selection { return presets.first { $0.id == id }?.title ?? Text("Date", bundle: .module) }
        if let label = selection.draft?.compactLabel(locale: locale, calendar: calendar, timeZone: timeZone) {
            return Text(verbatim: label).monospacedDigit()
        }
        return Text("Custom", bundle: .module)
    }

    private var resetPreset: Preset? {
        guard case .custom = selection else { return nil }
        if let lastPreset, presets.contains(where: { $0.id == lastPreset }) { return lastPreset }
        return presets.first?.id
    }
}

struct TimeRangePanel<Preset: Hashable>: View {
    let presets: [(id: Preset, title: Text)]
    @Binding var selection: TimeRangeSelection<Preset>
    @Environment(\.calendar) private var calendar
    @Environment(\.theme) private var theme
    @FocusedValue(\.timeRangeEditorFocused) private var editorFocused
    @FocusState private var presetsFocused: Bool

    var body: some View {
        TimeRangeColumns {
            ScrollView { rows.menuRowsAcceptKeys(editorFocused != true) }
                .scrollBounceBehavior(.basedOnSize)
                .focusable()
                .focusEffectDisabled()
                .focused($presetsFocused)
                .accessibilityRepresentation { rows.environment(\.menuNavigator, nil) }
                .frame(minWidth: theme.density.length(120))
            HStack { Divider() }
            TimeRangeEditor(draft: selection.draft, calendar: calendar, apply: apply)
                .focusedValue(\.timeRangeEditorFocused, true)
        }
        .fixedSize()
        .defaultFocus($presetsFocused, true)
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(presets, id: \.id) { preset in
                let selected = selection == .preset(preset.id)
                MenuItem(preset.title, selected: selected) {
                    selection = .preset(preset.id)
                } trailing: {
                    Image(systemName: "checkmark").foregroundStyle(theme.palette.accentStyle).opacity(selected ? 1 : 0)
                }
            }
            if !presets.isEmpty { MenuDivider() }
            ForEach(TimeRangeShortcut.allCases, id: \.self) { shortcut in
                MenuItem(shortcut.title) { apply(shortcut.draft(calendar: calendar)) }
            }
        }
        .padding(PopUpPresenter.inset)
    }

    private func apply(_ draft: TimeRangeDraft) {
        selection = .custom(start: draft.start, end: draft.end)
    }
}

private struct TimeRangeColumns: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = subviews[2].sizeThatFits(.unspecified).height
        let column = ProposedViewSize(width: nil, height: height)
        let width = subviews.reduce(CGFloat.zero) { $0 + $1.sizeThatFits(column).width }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = ProposedViewSize(width: nil, height: bounds.height)
        var x = bounds.minX
        for subview in subviews {
            let width = subview.sizeThatFits(column).width
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }
}

private struct TimeRangeEditor: View {
    @State private var draft: TimeRangeDraft
    let apply: (TimeRangeDraft) -> Void
    @Environment(\.calendar) private var calendar
    @Environment(\.dismissPopUp) private var dismiss
    @Environment(\.menuNavigator) private var navigator
    @Environment(\.theme) private var theme

    init(draft: TimeRangeDraft?, calendar: Calendar, apply: @escaping (TimeRangeDraft) -> Void) {
        let end = calendar.dateInterval(of: .minute, for: .now)?.start ?? .now
        _draft = State(initialValue: draft ?? TimeRangeDraft(start: end.addingTimeInterval(-3600), end: end))
        self.apply = apply
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.density.length(Metrics.space12)) {
            let prompt = draft.choosingEnd ? Text("Choose an end day", bundle: .module) : Text("Choose a start day", bundle: .module)
            prompt.textRole(.sectionLabel)
            MonthCalendar(range: min(draft.start, draft.end)...max(draft.start, draft.end)) { draft.chooseDay($0, calendar: calendar) }
            Form {
                DatePicker(selection: $draft.start, displayedComponents: .hourAndMinute) { Text("Start", bundle: .module) }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text("Start", bundle: .module))
                DatePicker(selection: $draft.end, displayedComponents: .hourAndMinute) { Text("End", bundle: .module) }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text("End", bundle: .module))
            }
            .formStyle(.columns)
            .datePickerStyle(.field)
            HStack(spacing: theme.density.length(Metrics.space6)) {
                Spacer()
                Button(action: dismiss) { Text("Cancel", bundle: .module) }
                    .buttonStyle(.capsule)
                    .keyboardShortcut(.cancelAction)
                TimelineView(.explicit([draft.end])) { _ in
                    Button {
                        guard draft.isValid() else { return }
                        apply(draft)
                        dismiss()
                    } label: {
                        Text("Apply", bundle: .module)
                    }
                    .buttonStyle(.inkCapsule)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.isValid())
                }
            }
        }
        .padding(theme.density.length(Metrics.space16))
        .onHover { if $0 { navigator?.highlight(nil) } }
    }
}
#endif
