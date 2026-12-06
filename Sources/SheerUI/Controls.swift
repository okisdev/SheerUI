import SwiftUI

/// A round glyph button on a soft fill: the page header's and a row's commands. Its title is the help tag and the VoiceOver label.
public struct CircleButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat
    var selected = false
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    public init(size: CGFloat = Metrics.control, selected: Bool = false) {
        self.size = size
        self.selected = selected
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: theme.density.dimension(size) * 0.42, weight: .medium))
            .foregroundStyle(selected ? theme.palette.accentStyle : AnyShapeStyle(enabled ? theme.palette.ink : theme.palette.tertiaryInk))
            .frame(width: theme.density.dimension(size), height: theme.density.dimension(size))
            .modifier(CircleGround(fill: fill(pressed: configuration.isPressed), selected: selected))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .contentShape(.circle)
            .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
            .animation(theme.motion.easeOut(theme.motion.hover * 1.25, reduceMotion: reduceMotion), value: selected)
            .animation(theme.motion.easeOut(theme.motion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
            .onHover { hovering = $0 }
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func fill(pressed: Bool) -> AnyShapeStyle {
        if selected { return AnyShapeStyle(theme.palette.accentStyle.opacity(pressed ? 0.24 : hovering ? 0.2 : 0.15)) }
        return AnyShapeStyle(theme.palette.controlFill(pressed: pressed, hovering: hovering && enabled))
    }
}

/// A round button's ground: its fill, or on a floating bar interactive glass, tinted with the accent when selected.
private struct CircleGround: ViewModifier {
    let fill: AnyShapeStyle
    let selected: Bool
    @Environment(\.onFloatingBar) private var onFloatingBar
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if onFloatingBar, #available(macOS 26, iOS 26, *) {
            content.glassEffect(selected ? .regular.tint(theme.palette.accent ?? .accentColor).interactive() : .regular.interactive(), in: .circle)
        } else {
            content.background(fill, in: .circle)
        }
    }
}

extension ButtonStyle where Self == CircleButtonStyle {
    public static var circle: CircleButtonStyle { CircleButtonStyle() }
    public static func circle(size: CGFloat) -> CircleButtonStyle { CircleButtonStyle(size: size) }
    /// A round toggle: the accent on a tinted fill while it is on.
    public static func circle(selected: Bool) -> CircleButtonStyle { CircleButtonStyle(selected: selected) }
}

/// A capsule button: soft for most commands, accented for emphasis, or filled with ink to complete a task. A soft capsule for a destructive role sets its title in the danger color.
public struct CapsuleButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public enum Weight: Sendable { case plain, prominent, ink }

    var weight: Weight
    var size: CGFloat
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    /// How far the text has grown past its standard size, so the capsule grows with its title; it stays 1 where text does not scale.
    @ScaledMetric(relativeTo: .body) private var scaledHundred: CGFloat = 100

    public init(weight: Weight = .plain, size: CGFloat = Metrics.control) {
        self.weight = weight
        self.size = size
    }

    public init(prominent: Bool) {
        self.init(weight: prominent ? .prominent : .plain)
    }

    public func makeBody(configuration: Configuration) -> some View {
        let foreground: AnyShapeStyle =
            switch weight {
            case .plain: AnyShapeStyle(configuration.role == .destructive ? theme.palette.danger : theme.palette.ink)
            case .prominent: AnyShapeStyle(theme.palette.sheet == Theme.standard.palette.sheet ? .white : theme.palette.sheet)
            case .ink: AnyShapeStyle(theme.palette.sheet)
            }
        return configuration.label
            .font(theme.type.font(.body, standardWeight: .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, theme.density.length(size < Metrics.control ? Metrics.space12 : Metrics.space16))
            .frame(minHeight: theme.density.dimension(size) * max(1, scaledHundred / 100))
            .background(fill(pressed: configuration.isPressed), in: .capsule)
            .opacity(enabled ? 1 : weight == .ink ? 0.4 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .contentShape(.capsule)
            .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
            .animation(theme.motion.easeOut(theme.motion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }

    private func fill(pressed: Bool) -> AnyShapeStyle {
        switch weight {
        case .plain: AnyShapeStyle(theme.palette.controlFill(pressed: pressed, hovering: hovering))
        case .prominent: AnyShapeStyle(theme.palette.accentStyle.opacity(pressed ? 0.8 : hovering ? 0.92 : 1))
        case .ink: AnyShapeStyle(theme.palette.ink.opacity(pressed ? 0.8 : hovering ? 0.92 : 1))
        }
    }
}

extension ButtonStyle where Self == CapsuleButtonStyle {
    public static var capsule: CapsuleButtonStyle { CapsuleButtonStyle() }
    public static func capsule(size: CGFloat) -> CapsuleButtonStyle { CapsuleButtonStyle(size: size) }
    public static var prominentCapsule: CapsuleButtonStyle { CapsuleButtonStyle(weight: .prominent) }
    public static var inkCapsule: CapsuleButtonStyle { CapsuleButtonStyle(weight: .ink) }
}

/// The page's search: a capsule field that Command F focuses and Escape clears. On a phone it spans the width it is given at a
/// touch height, for a page whose own bar replaces the navigation bar and so cannot show the system's search.
public struct CapsuleSearchField: View {
    @Environment(\.theme) private var theme
    let prompt: Text
    @Binding var text: String
    private var width: CGFloat?
    @FocusState private var focused: Bool

    public init(prompt: LocalizedStringKey, text: Binding<String>, width: CGFloat) {
        self.init(prompt: Text(prompt), text: text, width: width)
    }

    public init(prompt: LocalizedStringKey, text: Binding<String>) {
        self.init(prompt: Text(prompt), text: text)
    }

    public init(prompt: Text, text: Binding<String>, width: CGFloat) {
        self.init(prompt: prompt, text: text)
        self.width = width
    }

    public init(prompt: Text, text: Binding<String>) {
        self.prompt = prompt
        self._text = text
    }

    public var body: some View {
        HStack(spacing: theme.density.length(Metrics.space6)) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(theme.palette.secondaryInk)
                .accessibilityHidden(true)
            TextField(text: $text, prompt: prompt) { prompt }
                .textFieldStyle(.plain)
                .focused($focused)
                #if os(macOS)
            .onExitCommand {
                text = ""; focused = false
            }
                #else
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .accessibilityAddTraits(.isSearchField)
                #endif
            if !text.isEmpty {
                Button(String(localized: "Clear Search", bundle: .module), systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.palette.tertiaryInk)
                    .help(String(localized: "Clear Search", bundle: .module))
                    #if os(iOS)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
                    #endif
            }
        }
        .padding(.horizontal, theme.density.length(Metrics.space12))
        .textRole(.body)
        .foregroundStyle(theme.palette.ink)
        #if os(iOS)
        .frame(maxWidth: width ?? .infinity, minHeight: 44)
        #else
        .frame(width: width ?? theme.density.length(Metrics.searchWidth), height: theme.density.length(Metrics.control))
        #endif
        .controlGround(focused ? theme.palette.selected : theme.palette.control, in: .capsule, interactive: false, emphasized: focused)
        .background {
            Button(String(localized: "Find", bundle: .module)) { focused = true }
                .keyboardShortcut("f")
                .hidden()
                .accessibilityElement(children: .ignore)
                .accessibilityHidden(true)
        }
    }
}

/// Views of one subject as capsule segments: the chosen one on the selection fill.
extension CapsuleTabs {
    /// A phone's bar holds a title, the tabs and a menu on one line, so each tab keeps less padding than on a Mac.
    static var tabPadding: CGFloat {
        #if os(iOS)
        Metrics.space10
        #else
        Metrics.space14
        #endif
    }
}

public struct CapsuleTabs<Value: Hashable>: View {
    @Environment(\.theme) private var theme
    var label: Text?
    private let options: [(value: Value, title: Text, count: Int?)]
    @Binding var selection: Value
    var size: CGFloat
    @Namespace private var namespace
    /// How far the text has grown past its standard size, so the capsules grow with it instead of clipping larger text; it stays 1
    /// where text does not scale.
    @ScaledMetric(relativeTo: .body) private var scaledHundred: CGFloat = 100
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    /// Each tab's span along the row, so a finger sliding across the row lands on the tab under it.
    @State private var spans: [Int: ClosedRange<CGFloat>] = [:]
    /// The tab under a finger sliding along the row, which shows as chosen until the finger lifts and chooses it.
    @GestureState private var sliding: Int?
    #endif

    public init(
        _ label: LocalizedStringKey, options: [(value: Value, title: LocalizedStringKey)], selection: Binding<Value>, size: CGFloat = Metrics.control
    ) {
        self.init(Text(label), options: options.map { ($0.value, Text($0.title)) }, selection: selection, size: size)
    }

    public init(_ label: Text, options: [(value: Value, title: Text)], selection: Binding<Value>, size: CGFloat = Metrics.control) {
        self.init(options: options, selection: selection, size: size)
        self.label = label
    }

    public init(options: [(value: Value, title: LocalizedStringKey)], selection: Binding<Value>, size: CGFloat = Metrics.control) {
        self.init(options: options.map { ($0.value, Text($0.title)) }, selection: selection, size: size)
    }

    public init(options: [(value: Value, title: Text)], selection: Binding<Value>, size: CGFloat = Metrics.control) {
        self.init(options: options.map { ($0.value, $0.title, nil) }, selection: selection, size: size)
    }

    public init(options: [(value: Value, title: LocalizedStringKey, count: Int?)], selection: Binding<Value>, size: CGFloat = Metrics.control) {
        self.init(options: options.map { ($0.value, Text($0.title), $0.count) }, selection: selection, size: size)
    }

    public init(options: [(value: Value, title: Text, count: Int?)], selection: Binding<Value>, size: CGFloat = Metrics.control) {
        self.options = options
        self._selection = selection
        self.size = size
    }

    private var height: CGFloat { theme.density.dimension(size) * max(1, scaledHundred / 100) }

    public var body: some View {
        if let label {
            tabs.accessibilityRepresentation {
                Picker(selection: $selection) {
                    ForEach(options, id: \.value) { option in
                        option.title.tag(option.value)
                    }
                } label: {
                    label
                }
            }
        } else {
            tabs
        }
    }

    private var tabs: some View {
        #if os(iOS)
        let lit = sliding ?? options.firstIndex { $0.value == selection }
        #endif
        return HStack(spacing: theme.density.length(Metrics.space2)) {
            ForEach(Array(options.enumerated()), id: \.element.value) { index, option in
                #if os(iOS)
                // A phone slides its finger along the row as along the tab bar, so the tabs take one gesture for taps and slides
                // instead of a button each, which would fire under a slide that ends near it.
                tabLabel(option, chosen: index == lit)
                    .modifier(RowSurface(selected: index == lit, radius: height / 2, namespace: namespace))
                    .onGeometryChange(for: ClosedRange<CGFloat>.self) {
                        let frame = $0.frame(in: .named(Self.row))
                        return frame.minX...frame.maxX
                    } action: {
                        spans[index] = $0
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(option.value == selection ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { selection = option.value }
                #else
                let chosen = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    tabLabel(option, chosen: chosen)
                }
                .buttonStyle(.plain)
                .modifier(RowSurface(selected: chosen, radius: height / 2, namespace: namespace))
                .accessibilityAddTraits(chosen ? .isSelected : [])
                #endif
            }
        }
        #if os(iOS)
        .coordinateSpace(.named(Self.row))
        .contentShape(.capsule)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.row))
                .updating($sliding) { drag, under, _ in under = tab(at: drag.location.x) }
                .onEnded { drag in
                    guard let index = tab(at: drag.location.x) else { return }
                    selection = options[index].value
                }
        )
        .sensoryFeedback(.selection, trigger: lit)
        .animation(theme.motion.tabSlide(reduceMotion: reduceMotion), value: lit)
        #endif
        .animation(theme.motion.tabSlide(reduceMotion: reduceMotion), value: selection)
        .padding(theme.density.length(Metrics.space2))
        .frame(height: height)
        .controlGround(theme.palette.control, in: .capsule, interactive: false)
        .fixedSize()
    }

    private func tabLabel(_ option: (value: Value, title: Text, count: Int?), chosen: Bool) -> some View {
        HStack(spacing: theme.density.length(Metrics.space4)) {
            option.title
            if let count = option.count {
                Text(count, format: .number)
                    .monospacedDigit()
                    .foregroundStyle(RowSecondaryInk(resting: theme.palette.tertiaryInk))
            }
        }
        .font(theme.type.font(.body, standardWeight: .medium))
        .foregroundStyle(RowSecondaryInk(resting: chosen ? theme.palette.ink : nil))
        .padding(.horizontal, theme.density.length(Self.tabPadding) * max(1, scaledHundred / 100))
        .frame(height: height - 2 * theme.density.length(Metrics.space2))
        .contentShape(.capsule)
    }

    #if os(iOS)
    private static var row: String { "CapsuleTabs.row" }

    /// The tab under `x`, or the nearest one when the finger has slid past either end of the row.
    private func tab(at x: CGFloat) -> Int? {
        spans.min { distance($0.value, x) < distance($1.value, x) }?.key
    }

    private func distance(_ span: ClosedRange<CGFloat>, _ x: CGFloat) -> CGFloat {
        span.contains(x) ? 0 : min(abs(span.lowerBound - x), abs(span.upperBound - x))
    }
    #endif
}

/// The page's one finishing move, floating at the foot of the sheet beside the figure it acts on.
public struct ActionCapsule<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: theme.density.length(Metrics.space12)) { content }
            .defaultTextRole(.body, theme: theme)
            .foregroundStyle(theme.palette.ink)
            .padding(.leading, theme.density.length(Metrics.space20))
            .padding(.trailing, theme.density.length(Metrics.space6))
            .padding(.vertical, theme.density.length(Metrics.space6))
            .floatingSurface(Capsule(), shadow: 16)
    }
}
