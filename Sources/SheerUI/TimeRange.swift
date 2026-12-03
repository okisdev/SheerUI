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

struct TimeRangeDraft {
    var start: Date
    var end: Date

    func isValid(now: Date = .now) -> Bool {
        start < end && end <= now
    }

    func compactLabel(locale: Locale, calendar: Calendar, timeZone: TimeZone) -> String? {
        guard start <= end else { return nil }
        var calendar = calendar
        calendar.timeZone = timeZone
        var style = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: timeZone).month(.abbreviated).day().hour().minute()
        if !calendar.isDate(start, equalTo: end, toGranularity: .year) { style = style.year() }
        return style.format(start..<end)
    }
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
        HStack(spacing: theme.density.length(Metrics.space6)) {
            if !presets.isEmpty {
                CapsuleTabs(options: presets.map { (TimeRangeSelection.preset($0.id), $0.title) }, selection: $selection)
            }
            PopUpPanel {
                TimeRangeEditor(draft: selection.draft) { selection = .custom(start: $0.start, end: $0.end) }
            } label: {
                customTitle
                    .lineLimit(1)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.ink)
                    .padding(.horizontal, theme.density.length(Metrics.space14))
                    .frame(height: theme.density.dimension(Metrics.control))
                    .controlGround(selection.draft == nil ? theme.palette.control : theme.palette.selected, in: .capsule)
                    .contentShape(.capsule)
            }
            .accessibilityAddTraits(selection.draft == nil ? [] : .isSelected)

            if selection.draft != nil, let resetPreset {
                let reset = Text("Reset", bundle: .module)
                Button {
                    selection = .preset(resetPreset)
                } label: {
                    Label {
                        reset
                    } icon: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                }
                .buttonStyle(.circle)
                .help(reset)
            }
        }
        .onChange(of: selection, initial: true) { _, value in
            if case .preset(let id) = value { lastPreset = id }
        }
    }

    private var customTitle: Text {
        if let label = selection.draft?.compactLabel(locale: locale, calendar: calendar, timeZone: timeZone) {
            return Text(verbatim: label)
        }
        return Text("Custom", bundle: .module)
    }

    private var resetPreset: Preset? {
        if let lastPreset, presets.contains(where: { $0.id == lastPreset }) { return lastPreset }
        return presets.first?.id
    }
}

private struct TimeRangeEditor: View {
    @State private var draft: TimeRangeDraft
    let apply: (TimeRangeDraft) -> Void
    @Environment(\.dismissPopUp) private var dismiss
    @Environment(\.theme) private var theme

    init(draft: TimeRangeDraft?, apply: @escaping (TimeRangeDraft) -> Void) {
        let end = Calendar.current.dateInterval(of: .minute, for: .now)?.start ?? .now
        _draft = State(initialValue: draft ?? TimeRangeDraft(start: end.addingTimeInterval(-3600), end: end))
        self.apply = apply
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: theme.density.length(Metrics.space12)) {
            Form {
                DatePicker(selection: $draft.start, displayedComponents: [.date, .hourAndMinute]) { Text("Start", bundle: .module) }
                DatePicker(selection: $draft.end, in: ...Date.now, displayedComponents: [.date, .hourAndMinute]) { Text("End", bundle: .module) }
            }
            .formStyle(.columns)
            .datePickerStyle(.field)
            HStack(spacing: theme.density.length(Metrics.space6)) {
                Button(action: dismiss) { Text("Cancel", bundle: .module) }
                    .buttonStyle(.capsule)
                    .keyboardShortcut(.cancelAction)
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
        .padding(theme.density.length(Metrics.space16))
        .fixedSize()
    }
}
