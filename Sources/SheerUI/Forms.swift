import SwiftUI

public struct CardsFormStyle: FormStyle {
    @Environment(\.theme) private var theme
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        CardsFormBody(content: configuration.content).environment(\.insideCard, true)
            .textRole(.body)
            .foregroundStyle(theme.palette.ink)
            .scrollContentBackground(.hidden)
            .labelStyle(SettingsLabelStyle())
            .labeledContentStyle(SettingsRowStyle())
            .toggleStyle(SettingsToggleStyle())
            .textFieldStyle(.plain)
    }
}

extension EnvironmentValues {
    /// Set by a container that scrolls and sizes the form itself, such as a form sheet.
    @Entry var cardsFormEmbedded = false
    /// Set by a grouped list, whose scroll and page inset a nested grouped list or form joins as more groups.
    @Entry var inGroupedList = false
}

private struct CardsFormBody: View {
    /// Room between the bar above and the first group, which may have no title of its own to space it.
    #if os(macOS)
    static let topInset = Metrics.space8
    #else
    static let topInset = Metrics.space16
    #endif

    @Environment(\.theme) var theme
    let content: FormStyleConfiguration.Content
    @Environment(\.cardsFormEmbedded) private var embedded
    @Environment(\.inGroupedList) private var inList

    var body: some View {
        if inList {
            sections
        } else if embedded {
            sections.padding(.horizontal, theme.density.length(Metrics.pageInset))
        } else {
            ScrollView {
                sections
                    .padding(.horizontal, theme.density.length(Metrics.pageInset))
                    .padding(.top, theme.density.length(Self.topInset))
                    .padding(.bottom, theme.density.length(Metrics.space24))
            }
            .scrollEdgesUnderBars()
        }
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: theme.density.length(Metrics.sectionSpacing)) {
            ForEach(sections: content) { section in
                SettingsSection(section: section)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension FormStyle where Self == CardsFormStyle {
    public static var cards: CardsFormStyle { CardsFormStyle() }
}

/// Something the page or its subject needs said before its content: a glyph and one sentence on a tint of its tone, with at most
/// one action at the end. The sample state of an app, a device that needs attention or an update to restart for are notices; a
/// message inside a form row is not.
public struct Notice<Action: View>: View {
    @Environment(\.theme) private var theme
    let text: Text
    var systemImage = "arrow.clockwise.circle.fill"
    var tint: Color?
    @ViewBuilder let action: Action

    public init(text: Text, systemImage: String = "arrow.clockwise.circle.fill", tint: Color = .orange, @ViewBuilder action: () -> Action) {
        self.init(text: text, systemImage: systemImage, action: action)
        self.tint = tint
    }

    public init(text: Text, systemImage: String = "arrow.clockwise.circle.fill", @ViewBuilder action: () -> Action) {
        self.text = text
        self.systemImage = systemImage
        self.action = action()
    }

    public var body: some View {
        let tint = tint ?? theme.palette.warning
        HStack(spacing: theme.density.length(Metrics.space10)) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            text
                #if os(iOS)
            .font(.subheadline.weight(.medium))
                #else
            .font(theme.type.font(.body, standardStyle: .callout))
                #endif
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            action
                .controlSize(theme.density.controlSize(.small))
        }
        #if os(iOS)
        // On a phone a notice is as round as the cards beside it and as tall as a row.
        .padding(.horizontal, theme.density.length(Metrics.cardInset))
        .padding(.vertical, theme.density.length(Metrics.space12))
        .frame(minHeight: Metrics.formRow + 2 * Metrics.formRowPadding)
        .foregroundStyle(theme.palette.ink)
        .background(tint.opacity(0.12), in: .rect(cornerRadius: theme.radius.group, style: .continuous))
        #else
        .padding(.horizontal, theme.density.length(Metrics.space12))
        .padding(.vertical, theme.density.length(Metrics.space10))
        .foregroundStyle(theme.palette.ink)
        .background(tint.opacity(0.12), in: .rect(cornerRadius: theme.radius.row))
        #endif
    }
}

extension Notice where Action == EmptyView {
    public init(text: Text, systemImage: String, tint: Color) {
        self.init(text: text, systemImage: systemImage, tint: tint) { EmptyView() }
    }
}

public struct SettingsSliderRow: View {
    @Environment(\.theme) private var theme
    let title: Text
    let systemImage: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var onCommit: () -> Void = {}

    public init(
        title: LocalizedStringKey, systemImage: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>,
        onCommit: @escaping () -> Void = {}
    ) {
        self.init(title: Text(title), systemImage: systemImage, valueText: valueText, value: value, range: range, onCommit: onCommit)
    }

    public init(
        title: Text, systemImage: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>,
        onCommit: @escaping () -> Void = {}
    ) {
        self.title = title
        self.systemImage = systemImage
        self.valueText = valueText
        self._value = value
        self.range = range
        self.onCommit = onCommit
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.density.length(Metrics.space12)) {
            HStack(spacing: theme.density.length(Metrics.space8)) {
                Label {
                    title
                } icon: {
                    Image(systemName: systemImage)
                }
                Spacer()
                Text(valueText)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.secondaryInk)
            }
            Slider(value: $value, in: range) { editing in
                if !editing { onCommit() }
            }
            .accessibilityLabel(title)
            .modifier(FormControlStyle())
        }
        .textRole(.body)
        .foregroundStyle(theme.palette.ink)
    }
}

private extension Theme.Density {
    func controlSize(_ standard: ControlSize) -> ControlSize {
        let sizes = ControlSize.allCases
        guard self != .regular, let index = sizes.firstIndex(of: standard) else { return standard }
        return sizes[self == .compact ? max(0, index - 1) : min(sizes.count - 1, index + 1)]
    }
}

private struct FormControlStyle: ViewModifier {
    @Environment(\.theme) var theme
    @ViewBuilder func body(content: Content) -> some View {
        let control = content.transformEnvironment(\.controlSize) { $0 = theme.density.controlSize($0) }
        if let accent = theme.palette.accent { control.tint(accent) } else { control }
    }
}

private struct SettingsSection: View {
    @Environment(\.theme) var theme
    let section: SectionConfiguration

    var body: some View {
        let length = theme.density.length
        VStack(alignment: .leading, spacing: length(Metrics.space8)) {
            if !section.header.isEmpty {
                section.header
                    #if os(iOS)
                // On a phone a section's name is a quiet label over its card, starting where the rows' content starts.
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.palette.secondaryInk)
                .padding(.leading, length(Metrics.cardInset))
                    #else
                .font(theme.type.sectionFont)
                .foregroundStyle(theme.palette.ink)
                    #endif
                    .accessibilityAddTraits(.isHeader)
            }
            if !section.content.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    // Rows keep their own identity, so a row opening under another moves the ones below instead of rebuilding them.
                    ForEach(section.content) { row in
                        let isLast = row.id == section.content.last?.id
                        let padded =
                            row
                            .frame(maxWidth: .infinity, minHeight: length(Metrics.formRow), alignment: .leading)
                            .padding(.vertical, length(Metrics.formRowPadding))
                        #if os(iOS)
                        padded.overlayPreferenceValue(SettingsTextLeading.self) { anchor in
                            if !isLast {
                                GeometryReader { geometry in
                                    Rectangle().fill(theme.palette.hairline).frame(height: 1)
                                        .padding(.leading, anchor.map { geometry[$0].x } ?? 0)
                                        .frame(maxHeight: .infinity, alignment: .bottom)
                                }
                            }
                        }
                        #else
                        padded
                        if !isLast {
                            Rectangle().fill(theme.palette.hairline).frame(height: 1)
                        }
                        #endif
                    }
                }
                .padding(.horizontal, length(Metrics.cardInset))
                .padding(.vertical, length(Metrics.space2))
                .background(theme.palette.group, in: .rect(cornerRadius: theme.radius.group, style: .continuous))
            }
            if !section.footer.isEmpty {
                section.footer
                    #if os(iOS)
                .textRole(.caption)
                .padding(.horizontal, length(Metrics.cardInset))
                    #else
                .font(theme.type.font(.body, standardStyle: .callout))
                    #endif
                    .foregroundStyle(theme.palette.secondaryInk)
            }
        }
    }
}

/// A form row's name with a line under it saying what the setting does, so related settings can share a card and each keeps its
/// explanation. It takes the form's label style, so its icon sits in the same column as the other rows'.
public struct DetailLabel: View {
    @Environment(\.theme) private var theme
    let title: Text
    let detail: Text
    let systemImage: String

    public init(_ title: Text, detail: Text, systemImage: String) {
        self.title = title
        self.detail = detail
        self.systemImage = systemImage
    }

    public init(_ title: LocalizedStringKey, detail: LocalizedStringKey, systemImage: String) {
        self.init(Text(title), detail: Text(detail), systemImage: systemImage)
    }

    public var body: some View {
        Label {
            VStack(alignment: .leading, spacing: theme.density.length(Metrics.space2)) {
                title
                detail
                    .textRole(.caption)
                    .foregroundStyle(theme.palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            #if os(iOS)
            .padding(.vertical, theme.density.length(Metrics.space4))
            #endif
        } icon: {
            Image(systemName: systemImage)
        }
    }
}

/// Where a row's text starts, so a phone's divider begins under the text and leaves the icon column clear.
private struct SettingsTextLeading: PreferenceKey {
    static let defaultValue: Anchor<CGPoint>? = nil
    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) { value = value ?? nextValue() }
}

/// SF Symbols differ in width, so every icon gets the same column to keep titles aligned.
private struct SettingsLabelStyle: LabelStyle {
    @Environment(\.theme) var theme
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: theme.density.length(Metrics.space10)) {
            configuration.icon
                #if os(iOS)
            .font(.title3)
                #endif
                .foregroundStyle(theme.palette.secondaryInk)
                .frame(width: theme.density.length(Metrics.settingsIcon))
            configuration.title
                .anchorPreference(key: SettingsTextLeading.self, value: .leading) { $0 }
        }
    }
}

private struct SettingsRowStyle: LabeledContentStyle {
    @Environment(\.theme) var theme
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: theme.density.length(Metrics.space12)) {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
            configuration.content
                .foregroundStyle(theme.palette.secondaryInk)
                #if os(iOS)
            // A value stays on one line beside its label; it shrinks a little before it would wrap.
            .lineLimit(1)
            .minimumScaleFactor(0.85)
                #endif
        }
    }
}

private struct SettingsToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            Toggle(isOn: configuration.$isOn) {}
                .labelsHidden()
                .toggleStyle(.switch)
                .modifier(FormControlStyle())
        } label: {
            configuration.label
        }
    }
}

/// A row of an Info tab: the label, then a value that copies itself when clicked.
public struct InfoRow: View {
    @Environment(\.theme) private var theme
    let label: Text
    let value: String
    var monospaced = false

    public init(label: Text, value: String, monospaced: Bool = false) {
        self.label = label
        self.value = value
        self.monospaced = monospaced
    }

    public init(label: LocalizedStringKey, value: String, monospaced: Bool = false) {
        self.init(label: Text(label), value: value, monospaced: monospaced)
    }

    public var body: some View {
        LabeledContent {
            Button {
                Clipboard.copy(value)
            } label: {
                Text(value)
                    .textRole(.body)
                    .monospaced(monospaced)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            .buttonStyle(.plain)
            .help(String(localized: "Copy", bundle: .module))
        } label: {
            label
                .textRole(.body)
                .foregroundStyle(theme.palette.ink)
        }
    }
}

/// A key and value table inside an Info tab, such as labels, environment or mounts.
public struct KeyValueTable: View {
    @Environment(\.theme) private var theme
    let keyTitle: Text
    let valueTitle: Text
    let pairs: [(key: String, value: String)]

    public init(keyTitle: Text, valueTitle: Text, pairs: [(key: String, value: String)]) {
        self.keyTitle = keyTitle
        self.valueTitle = valueTitle
        self.pairs = pairs
    }

    public init(keyTitle: LocalizedStringKey, valueTitle: LocalizedStringKey, pairs: [(key: String, value: String)]) {
        self.init(keyTitle: Text(keyTitle), valueTitle: Text(valueTitle), pairs: pairs)
    }

    public var body: some View {
        Grid(alignment: .leading, horizontalSpacing: theme.density.length(Metrics.space16), verticalSpacing: theme.density.length(Metrics.space6)) {
            GridRow {
                keyTitle
                valueTitle
            }
            .font(theme.type.font(.caption, standardStyle: .footnote, standardWeight: .semibold))
            .foregroundStyle(theme.palette.secondaryInk)
            ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                GridRow {
                    Text(pair.key).lineLimit(1).truncationMode(.middle)
                    Text(pair.value).foregroundStyle(theme.palette.secondaryInk).lineLimit(1).truncationMode(.middle)
                }
                .textSelection(.enabled)
            }
        }
        .textRole(.body)
        .foregroundStyle(theme.palette.ink)
    }
}
