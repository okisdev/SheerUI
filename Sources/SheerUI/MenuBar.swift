#if os(macOS)
import SwiftUI

// MARK: - Status item labels

public struct MenuBarLabel: View {
    @Environment(\.theme) private var theme
    var systemImage: String?
    var value: Text?
    var attention: Bool
    var reserve: Text?

    public init(systemImage: String? = nil, value: Text? = nil, attention: Bool = false, reserve: Text? = nil) {
        self.systemImage = systemImage
        self.value = value
        self.attention = attention
        self.reserve = reserve
    }

    public var body: some View {
        HStack(spacing: theme.density.length(Metrics.space3)) {
            if let systemImage { Image(systemName: systemImage) }
            if value != nil || reserve != nil {
                ZStack(alignment: .leading) {
                    reserve.hidden()
                    value
                }
            }
        }
        .font(theme.type.fixedFont(.caption, size: 12, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(attention ? theme.palette.warning : theme.palette.ink)
        .transaction { $0.animation = nil }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// Two readings stacked in the height of one menu bar line, such as a rate out over a rate in. The
/// glyphs keep a column of their own and each value is right aligned in the width of the reserve,
/// so neither the glyphs nor the item move as the numbers change.
public struct MenuBarStack: View {
    @Environment(\.theme) private var theme
    let top: Text
    let bottom: Text
    let reserve: Text
    let glyphs: (top: String, bottom: String)?
    var attention: Bool

    public init(top: Text, bottom: Text, reserve: Text, glyphs: (top: String, bottom: String)? = nil, attention: Bool = false) {
        self.top = top
        self.bottom = bottom
        self.reserve = reserve
        self.glyphs = glyphs
        self.attention = attention
    }

    public var body: some View {
        HStack(spacing: theme.density.length(Metrics.space3)) {
            if let glyphs {
                VStack(spacing: leading) {
                    Text(glyphs.top)
                    Text(glyphs.bottom)
                }
                .font(theme.type.fixedFont(.caption, size: 9, weight: .bold))
            }
            VStack(alignment: .trailing, spacing: leading) {
                line(top)
                line(bottom)
            }
        }
        .font(theme.type.fixedFont(.caption, size: 9.5, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(attention ? theme.palette.warning : theme.palette.ink)
        .transaction { $0.animation = nil }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private var leading: CGFloat { -theme.density.length(Metrics.space2) }

    private func line(_ text: Text) -> some View {
        ZStack(alignment: .trailing) {
            reserve.hidden()
            text
        }
    }
}

/// A level as a short rounded bar beside a caption read down its side, the way a fuel gauge reads at
/// a glance: how full a disk is, how busy the processor is. Several parts stack from the bottom in
/// their chart colors, such as user time under system time.
public struct MenuBarLevel: View {
    @Environment(\.theme) private var theme
    let caption: String
    let parts: [Double]
    var attention: Bool

    public init(caption: String, fraction: Double, attention: Bool = false) {
        self.init(caption: caption, parts: [fraction], attention: attention)
    }

    public init(caption: String, parts: [Double], attention: Bool = false) {
        self.caption = caption
        self.parts = parts
        self.attention = attention
    }

    private var size: CGSize { CGSize(width: theme.density.length(Metrics.gaugeWidth), height: theme.density.length(Metrics.gaugeHeight)) }
    private var inset: CGFloat { theme.density.length(Metrics.space3) / 2 }

    public var body: some View {
        HStack(spacing: theme.density.length(Metrics.space2)) {
            VStack(spacing: -theme.density.length(Metrics.space5) / 2) {
                ForEach(Array(caption.uppercased().enumerated()), id: \.offset) { _, letter in
                    Text(String(letter))
                }
            }
            .font(theme.type.fixedFont(.caption, size: 6.5, weight: .bold))
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: theme.radius.badge * 0.6, style: .continuous)
                    .strokeBorder(theme.palette.ink.opacity(0.5), lineWidth: 1)
                VStack(spacing: 0) {
                    ForEach(Array(parts.enumerated().reversed()), id: \.offset) { index, part in
                        Rectangle()
                            .fill(attention ? AnyShapeStyle(theme.palette.warning) : theme.palette.series(index))
                            .frame(height: (size.height - inset * 2) * clampedFraction(part))
                    }
                }
                .frame(height: size.height - inset * 2, alignment: .bottom)
                .clipShape(.rect(cornerRadius: theme.radius.badge * 0.3, style: .continuous))
                .padding(inset)
            }
            .frame(width: size.width, height: size.height)
        }
        .foregroundStyle(theme.palette.ink)
        .transaction { $0.animation = nil }
        .fixedSize()
        .chartAccessibility(title: Text(caption), summary: Text(clampedFraction(parts.reduce(0, +)), format: .percent)) { strings in
            ChartAccessibilityData(
                yFormat: strings.percent.format,
                series: [.init(points: parts.enumerated().map { .init(x: Double($0.offset + 1), y: clampedFraction($0.element)) })])
        }
    }
}

/// A battery drawn at the size of a menu bar glyph with its charge filled in and its percent inside,
/// so the reading costs the width of the icon alone. Charging shows a bolt; a low charge turns orange.
public struct MenuBarBattery: View {
    @Environment(\.theme) private var theme
    let percent: Int
    let charging: Bool
    var attention: Bool

    public init(percent: Int, charging: Bool, attention: Bool = false) {
        self.percent = percent
        self.charging = charging
        self.attention = attention
    }

    private var batterySize: CGSize { CGSize(width: theme.density.length(Metrics.batteryWidth), height: theme.density.length(Metrics.batteryHeight)) }

    public var body: some View {
        let length = theme.density.length
        let fraction = clampedFraction(Double(percent) / 100)
        HStack(spacing: length(Metrics.space1)) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: theme.radius.badge * 0.7, style: .continuous)
                    .strokeBorder(theme.palette.ink.opacity(0.45), lineWidth: 1)
                RoundedRectangle(cornerRadius: theme.radius.badge * 0.4, style: .continuous)
                    .fill(attention ? theme.palette.warning : theme.palette.ink.opacity(0.35))
                    .frame(width: max(length(Metrics.space2), (batterySize.width - 2 * length(Metrics.space2)) * fraction))
                    .padding(length(Metrics.space2))
                HStack(spacing: 0) {
                    if charging {
                        Image(systemName: "bolt.fill").font(theme.type.fixedFont(.caption, size: 7, weight: .bold))
                    }
                    Text(percent, format: .number)
                        .font(theme.type.fixedFont(.caption, size: 8.5, weight: .bold))
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity)
            }
            .frame(width: batterySize.width, height: batterySize.height)
            Capsule()
                .fill(theme.palette.ink.opacity(0.45))
                .frame(width: length(Metrics.space3) / 2, height: length(Metrics.space4))
        }
        .foregroundStyle(theme.palette.ink)
        .transaction { $0.animation = nil }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(charging ? Text("Battery, charging", bundle: .module) : Text("Battery", bundle: .module))
        .accessibilityValue(Text(Double(percent) / 100, format: .percent))
    }
}

// MARK: - Popover panel

/// How a menu bar panel parts its sections.
public enum MenuBarPanelStyle: Sendable {
    /// One opaque surface with a hairline between sections, for a panel whose sections each hold a little.
    case plain
    /// Each section on a card of its own over the popover's material, for dense panels of readings.
    case cards
}

extension EnvironmentValues {
    @Entry var menuBarPanelStyle = MenuBarPanelStyle.plain
}

/// The popover of a status item, `width` points wide at the standard density. By default its sections sit on one opaque surface parted by hairlines, so a panel of short sections reads as one list; `.cards` lifts each section onto a card of its own. A plain panel has two edges: hairlines and row fills reach 12 points from its sides, and text and controls stand 20 points in, so a highlighted row is exactly as wide as the hairlines around it.
public struct MenuBarPanel<Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.pixelLength) private var pixel
    let style: MenuBarPanelStyle
    let width: CGFloat
    @ViewBuilder let content: Content

    public init(style: MenuBarPanelStyle = .plain, width: CGFloat = Metrics.menuPanelWidth, @ViewBuilder content: () -> Content) {
        self.style = style
        self.width = width
        self.content = content()
    }

    public var body: some View {
        let length = theme.density.length
        Group {
            switch style {
            case .plain:
                VStack(alignment: .leading, spacing: 0) {
                    Group(subviews: content) { sections in
                        ForEach(sections) { section in
                            if section.id != sections.first?.id {
                                Rectangle()
                                    .fill(theme.palette.hairline)
                                    .frame(height: pixel)
                                    .padding(.horizontal, length(Metrics.space12))
                            }
                            section
                                .padding(.horizontal, length(Metrics.space20))
                                .padding(.vertical, length(Metrics.space10))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.vertical, length(Metrics.space4))
                .background(theme.palette.sheet)
            case .cards:
                VStack(alignment: .leading, spacing: length(Metrics.space6)) {
                    Group(subviews: content) { sections in
                        ForEach(sections) { section in
                            section
                                .padding(.horizontal, length(Metrics.space12))
                                .padding(.vertical, length(Metrics.space10))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    theme.palette.group == Theme.standard.palette.group ? Color.menuCard : theme.palette.group,
                                    in: .rect(cornerRadius: theme.radius.card * 0.75, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: theme.radius.card * 0.75, style: .continuous)
                                        .strokeBorder(
                                            theme.palette.hairline == Theme.standard.palette.hairline
                                                ? theme.palette.ink.opacity(0.08) : theme.palette.hairline,
                                            lineWidth: 0.5)
                                }
                        }
                    }
                }
                .padding(length(Metrics.space8))
            }
        }
        .environment(\.menuBarPanelStyle, style)
        .theme { theme in
            if style == .plain { theme.groups = .plain }
        }
        .frame(width: length(width))
        .textRole(.rowMeta)
        .foregroundStyle(theme.palette.ink)
        .monospacedDigit()
    }
}

/// One section of a panel under its name: in secondary ink on a plain panel, where it only parts a list, and in the accent color on cards, where a panel reads as a stack of named parts. The trailing slot holds column titles or one small command.
public struct MenuBarSection<Trailing: View, Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.menuBarPanelStyle) private var style
    let title: Text
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    public init(title: Text, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing()
        self.content = content()
    }

    public init(title: LocalizedStringKey, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.init(title: Text(title), trailing: trailing, content: content)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.density.length(Metrics.space6)) {
            HStack(spacing: theme.density.length(Metrics.space8)) {
                title
                    .font(theme.type.font(.rowMeta, standardWeight: .semibold))
                    .foregroundStyle(style == .cards ? AnyShapeStyle(theme.palette.accentStyle) : AnyShapeStyle(theme.palette.secondaryInk))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: theme.density.length(Metrics.space8))
                trailing
                    .textRole(.rowMeta)
                    .foregroundStyle(theme.palette.secondaryInk)
            }
            content
        }
        .defaultTextRole(.rowMeta, theme: theme)
    }
}

extension MenuBarSection where Trailing == EmptyView {
    public init(title: Text, @ViewBuilder content: () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }

    public init(title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(title: Text(title), content: content)
    }
}

/// The headline card of a panel: a ring for how full or busy the thing is with its whole percent
/// inside, the thing's name, and its reading in words.
public struct MenuBarHeadline<Trailing: View>: View {
    @Environment(\.theme) private var theme
    let title: Text
    let value: Text
    let fraction: Double?
    var warning: Bool
    @ViewBuilder let trailing: Trailing

    public init(title: Text, value: Text, fraction: Double?, warning: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.value = value
        self.fraction = fraction
        self.warning = warning
        self.trailing = trailing()
    }

    public init(title: LocalizedStringKey, value: Text, fraction: Double?, warning: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: Text(title), value: value, fraction: fraction, warning: warning, trailing: trailing)
    }

    public var body: some View {
        HStack(spacing: theme.density.length(Metrics.space12)) {
            if let fraction {
                MenuBarRing(fraction: fraction, warning: warning)
            }
            VStack(alignment: .leading, spacing: theme.density.length(Metrics.space1)) {
                title.textRole(.rowTitle).foregroundStyle(theme.palette.secondaryInk)
                value
                    .font(theme.type.font(theme.type.figure))
                    .foregroundStyle(warning ? theme.palette.warning : theme.palette.ink)
                    .contentTransition(.numericText())
            }
            .lineLimit(1)
            Spacer(minLength: theme.density.length(Metrics.space8))
            trailing
        }
        .accessibilityElement(children: .combine)
    }
}

extension MenuBarHeadline where Trailing == EmptyView {
    public init(title: Text, value: Text, fraction: Double?, warning: Bool = false) {
        self.init(title: title, value: value, fraction: fraction, warning: warning, trailing: { EmptyView() })
    }

    public init(title: LocalizedStringKey, value: Text, fraction: Double?, warning: Bool = false) {
        self.init(title: Text(title), value: value, fraction: fraction, warning: warning)
    }
}

struct MenuBarRing: View {
    @Environment(\.theme) var theme
    let fraction: Double
    let warning: Bool

    var body: some View {
        ZStack {
            Circle().stroke(theme.palette.control, lineWidth: theme.density.length(Metrics.space4))
            Circle()
                .trim(from: 0, to: clampedFraction(fraction))
                .stroke(
                    warning ? AnyShapeStyle(theme.palette.warning) : theme.palette.accentStyle,
                    style: StrokeStyle(lineWidth: theme.density.length(Metrics.space4), lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Text(Int((clampedFraction(fraction) * 100).rounded()), format: .number)
                .font(theme.type.fixedFont(.caption, size: 13, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .frame(width: theme.density.length(Metrics.ringSize), height: theme.density.length(Metrics.ringSize))
        .foregroundStyle(theme.palette.ink)
        .accessibilityHidden(true)
    }
}

/// Two or three readings side by side above the chart they belong to, each centered over its name
/// and the dot of its series color, so a reading and its line in the chart are matched by color.
public struct MenuBarReadings: View {
    @Environment(\.theme) private var theme
    let readings: [MenuBarReading]

    public init(_ readings: [MenuBarReading]) {
        self.readings = readings
    }

    public var body: some View {
        let length = theme.density.length
        HStack(alignment: .top, spacing: length(Metrics.space8)) {
            ForEach(readings.indices, id: \.self) { index in
                let reading = readings[index]
                VStack(spacing: length(Metrics.space2)) {
                    reading.value
                        .font(theme.type.font(theme.type.figure))
                        .foregroundStyle(reading.warning ? theme.palette.warning : theme.palette.ink)
                        .contentTransition(.numericText())
                    HStack(spacing: length(Metrics.space4)) {
                        if let slot = reading.slot {
                            Circle().fill(theme.palette.series(slot)).frame(width: length(Metrics.space7), height: length(Metrics.space7))
                        }
                        reading.label.foregroundStyle(theme.palette.secondaryInk)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .defaultTextRole(.rowMeta, theme: theme)
    }
}

public struct MenuBarReading {
    let label: Text
    let value: Text
    let slot: Int?
    let warning: Bool

    public init(label: Text, value: Text, slot: Int? = nil, warning: Bool = false) {
        self.label = label
        self.value = value
        self.slot = slot
        self.warning = warning
    }

    public init(label: LocalizedStringKey, value: Text, slot: Int? = nil, warning: Bool = false) {
        self.init(label: Text(label), value: value, slot: slot, warning: warning)
    }
}

/// A name with its value right aligned, and optionally a bar for how full or busy it is between
/// them, so a card of rows reads down two columns.
public struct MenuBarRow: View {
    @Environment(\.theme) private var theme
    let label: Text
    let value: Text?
    let fraction: Double?
    var warning: Bool
    var open: (() -> Void)?

    public init(label: Text, value: Text? = nil, fraction: Double? = nil, warning: Bool = false, open: (() -> Void)? = nil) {
        self.label = label
        self.value = value
        self.fraction = fraction
        self.warning = warning
        self.open = open
    }

    public init(_ label: LocalizedStringKey, value: Text? = nil, fraction: Double? = nil, warning: Bool = false, open: (() -> Void)? = nil) {
        self.init(label: Text(label), value: value, fraction: fraction, warning: warning, open: open)
    }

    public var body: some View {
        if let open {
            Button(action: open) { content }
                .buttonStyle(MenuBarRowButtonStyle())
        } else {
            content
        }
    }

    private var content: some View {
        HStack(spacing: theme.density.length(Metrics.space10)) {
            label
                .foregroundStyle(theme.palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(fraction == nil ? 2 : 0)
            Spacer(minLength: theme.density.length(Metrics.space8))
            if let fraction {
                Meter(value: fraction, warning: warning).frame(width: theme.density.length(Metrics.menuMeterWidth))
            }
            if let value {
                value
                    .foregroundStyle(warning && fraction == nil ? AnyShapeStyle(theme.palette.warning) : AnyShapeStyle(RowSecondaryInk()))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .contentTransition(.numericText())
                    .layoutPriority(1)
            }
        }
        .defaultTextRole(.rowMeta, theme: theme)
        .frame(minHeight: theme.density.length(Metrics.space20))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A short table of the things using a resource, such as the apps reading and writing a disk: each
/// row its icon and name, then one right aligned column per measure, titled in the section's
/// trailing slot through `MenuBarColumns`.
public struct MenuBarTable<Data: RandomAccessCollection>: View where Data.Element: Identifiable {
    @Environment(\.theme) private var theme
    let data: Data
    let row: (Data.Element) -> MenuBarTableRow

    public init(_ data: Data, row: @escaping (Data.Element) -> MenuBarTableRow) {
        self.data = data
        self.row = row
    }

    public var body: some View {
        let length = theme.density.length
        VStack(spacing: length(Metrics.space2)) {
            ForEach(data) { element in
                let item = row(element)
                let line = HStack(spacing: length(Metrics.space8)) {
                    if let artwork = item.artwork {
                        ArtworkView(artwork, size: Metrics.menuBarArtwork)
                    }
                    item.title
                        .foregroundStyle(theme.palette.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: length(Metrics.space8))
                    ForEach(item.values.indices, id: \.self) { index in
                        Text(item.values[index])
                            .foregroundStyle(RowSecondaryInk())
                            .frame(width: length(MenuBarColumns.width), alignment: .trailing)
                            .contentTransition(.numericText())
                    }
                }
                .frame(minHeight: length(Metrics.menuTableRowHeight))
                .contentShape(.rect)
                .accessibilityElement(children: .combine)
                if let open = item.open {
                    Button(action: open) { line }.buttonStyle(MenuBarRowButtonStyle())
                } else {
                    line
                }
            }
        }
        .defaultTextRole(.rowMeta, theme: theme)
    }
}

public struct MenuBarTableRow {
    let artwork: Artwork?
    let title: Text
    let values: [String]
    let open: (() -> Void)?

    public init(artwork: Artwork? = nil, title: Text, values: [String], open: (() -> Void)? = nil) {
        self.artwork = artwork
        self.title = title
        self.values = values
        self.open = open
    }

    public init(artwork: Artwork? = nil, title: LocalizedStringKey, values: [String], open: (() -> Void)? = nil) {
        self.init(artwork: artwork, title: Text(title), values: values, open: open)
    }

    /// A row named by data, such as an app's name, shown as is.
    @_disfavoredOverload
    public init(artwork: Artwork? = nil, title: some StringProtocol, values: [String], open: (() -> Void)? = nil) {
        self.init(artwork: artwork, title: Text(title), values: values, open: open)
    }
}

/// The column titles of a `MenuBarTable`, set in its section's trailing slot so they sit on the
/// section's name line, each right aligned over its column.
public struct MenuBarColumns: View {
    @Environment(\.theme) private var theme
    static let width = Metrics.menuColumnWidth
    let titles: [Text]

    public init(_ titles: [Text]) {
        self.titles = titles
    }

    public init(_ titles: [LocalizedStringKey]) {
        self.init(titles.map { Text($0) })
    }

    public var body: some View {
        HStack(spacing: theme.density.length(Metrics.space8)) {
            ForEach(titles.indices, id: \.self) { index in
                titles[index].frame(width: theme.density.length(Self.width), alignment: .trailing)
            }
        }
        .defaultTextRole(.rowMeta, theme: theme)
    }
}

/// The figures under a chart, such as its peak, at either end of one quiet line.
public struct MenuBarFootnote: View {
    @Environment(\.theme) private var theme
    let leading: Text
    let trailing: Text?

    public init(leading: Text, trailing: Text? = nil) {
        self.leading = leading
        self.trailing = trailing
    }

    public var body: some View {
        HStack(spacing: theme.density.length(Metrics.space8)) {
            leading
            Spacer(minLength: theme.density.length(Metrics.space8))
            trailing
        }
        .defaultTextRole(.rowMeta, theme: theme)
        .foregroundStyle(theme.palette.secondaryInk)
        .contentTransition(.numericText())
    }
}

/// The last card of a panel: the commands that leave the popover, the first of them the page the
/// panel summarizes.
public struct MenuBarCommands<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: theme.density.length(Metrics.space8)) {
            content
                .buttonStyle(.capsule)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MenuBarRowButtonStyle: ButtonStyle {
    @Environment(\.theme) var theme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, theme.density.length(Metrics.space4))
            .modifier(RowSurface(radius: theme.radius.row * 0.6, buttonPressed: configuration.isPressed))
            .padding(.horizontal, -theme.density.length(Metrics.space4))
    }
}

extension ShapeStyle where Self == Color {
    /// A card of a menu bar panel: lifted off the popover's material in light and dark alike.
    static var menuCard: Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .vibrantDark]) != nil
                    ? NSColor.white.withAlphaComponent(0.07)
                    : NSColor.white.withAlphaComponent(0.72)
            })
    }
}
#endif
