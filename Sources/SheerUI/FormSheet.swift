import SwiftUI

/// A sheet that completes something: its title over one line saying what it makes, level with the sheet's corner like a page header, the form as cards sized to what it holds (scrolling only past the window's reach), then a footer with at most one secondary command on the leading side and Cancel (or the sheet's own word for leaving, such as Later) and the one finishing command on the trailing side. Escape cancels and Return finishes by default. A sheet that is not `dismissible`, such as a first launch window, has no Cancel and finishes only through its command. While it works, the footer shows the work and the sheet cannot be dismissed.
public struct FormSheet<Content: View, Secondary: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: Text
    var subtitle: Text?
    let action: Text
    var cancel: Text?
    var dismissible: Bool
    var canFinish: Bool
    var working: Text?
    var width: CGFloat
    var finishShortcut: KeyboardShortcut
    let finish: () -> Void
    @ViewBuilder let secondary: Secondary
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var contentHeight: CGFloat = 0

    public init(
        title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, action: LocalizedStringKey, cancel: LocalizedStringKey? = nil, dismissible: Bool = true,
        canFinish: Bool = true,
        working: LocalizedStringKey? = nil,
        width: CGFloat = 560, finishShortcut: KeyboardShortcut = .defaultAction, finish: @escaping () -> Void, @ViewBuilder secondary: () -> Secondary,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: Text(title), subtitle: subtitle.map { Text($0) }, action: Text(action), cancel: cancel.map { Text($0) }, dismissible: dismissible,
            canFinish: canFinish,
            working: working.map { Text($0) },
            width: width, finishShortcut: finishShortcut, finish: finish, secondary: secondary, content: content)
    }

    public init(
        title: Text, subtitle: Text? = nil, action: Text, cancel: Text? = nil, dismissible: Bool = true, canFinish: Bool = true, working: Text? = nil,
        width: CGFloat = 560, finishShortcut: KeyboardShortcut = .defaultAction, finish: @escaping () -> Void, @ViewBuilder secondary: () -> Secondary,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.action = action
        self.cancel = cancel
        self.dismissible = dismissible
        self.canFinish = canFinish
        self.working = working
        self.width = width
        self.finishShortcut = finishShortcut
        self.finish = finish
        self.secondary = secondary()
        self.content = content()
    }

    public var body: some View {
        let length = theme.density.length
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: length(Metrics.space1)) {
                title.foregroundStyle(theme.palette.ink).font(theme.type.sectionFont).lineLimit(1)
                if let subtitle {
                    subtitle.textRole(.rowMeta).foregroundStyle(theme.palette.secondaryInk).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(minHeight: length(Metrics.control))
            .padding(.horizontal, length(Metrics.pageInset))
            .padding(.top, length(Metrics.pageInset))
            .padding(.bottom, length(Metrics.space16))
            ScrollView {
                content
                    .environment(\.cardsFormEmbedded, true)
                    .environment(\.inGroupedList, false)
                    .formStyle(.cards)
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        contentHeight = $0
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(max(contentHeight, 1), 560))
            HStack(spacing: length(Metrics.space8)) {
                secondary
                    .buttonStyle(.capsule)
                    .disabled(working != nil)
                Spacer(minLength: length(Metrics.space12))
                if let working {
                    HStack(spacing: length(Metrics.space8)) {
                        DotMatrix()
                        working.font(theme.type.font(.body, standardStyle: .callout)).foregroundStyle(theme.palette.secondaryInk).lineLimit(1)
                    }
                    .transition(.opacity)
                }
                if dismissible {
                    Button(role: .cancel) {
                        dismiss()
                    } label: {
                        cancel ?? Text(String(localized: "Cancel", bundle: .module))
                    }
                    .buttonStyle(.capsule)
                    .keyboardShortcut(.cancelAction)
                    .disabled(working != nil)
                }
                Button(action: finish) { action }
                    .buttonStyle(.inkCapsule)
                    .keyboardShortcut(finishShortcut)
                    .disabled(!canFinish || working != nil)
            }
            .padding(.horizontal, length(Metrics.pageInset))
            .padding(.top, length(Metrics.space20))
            .padding(.bottom, length(Metrics.pageInset))
            .animation(theme.motion.easeOut(theme.motion.hover * 1.25, reduceMotion: reduceMotion), value: working != nil)
        }
        .frame(width: width)
        .background(theme.palette.sheet)
        .interactiveDismissDisabled(!dismissible || working != nil)
    }
}

extension FormSheet where Secondary == EmptyView {
    public init(
        title: Text, subtitle: Text? = nil, action: Text, cancel: Text? = nil, dismissible: Bool = true, canFinish: Bool = true, working: Text? = nil,
        width: CGFloat = 560,
        finishShortcut: KeyboardShortcut = .defaultAction, finish: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title, subtitle: subtitle, action: action, cancel: cancel, dismissible: dismissible, canFinish: canFinish, working: working, width: width,
            finishShortcut: finishShortcut, finish: finish,
            secondary: { EmptyView() },
            content: content)
    }

    public init(
        title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, action: LocalizedStringKey, cancel: LocalizedStringKey? = nil, dismissible: Bool = true,
        canFinish: Bool = true,
        working: LocalizedStringKey? = nil,
        width: CGFloat = 560, finishShortcut: KeyboardShortcut = .defaultAction, finish: @escaping () -> Void, @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title, subtitle: subtitle, action: action, cancel: cancel, dismissible: dismissible, canFinish: canFinish, working: working, width: width,
            finishShortcut: finishShortcut, finish: finish,
            secondary: { EmptyView() },
            content: content)
    }
}

/// A text setting in a card: the label leading and a borderless field trailing, its text in the primary ink.
public struct FieldRow: View {
    @Environment(\.theme) private var theme
    let title: Text
    @Binding var text: String
    var prompt: String
    var monospaced: Bool
    var autofocus: Bool
    @FocusState private var focused: Bool

    public init(_ title: LocalizedStringKey, text: Binding<String>, prompt: String = "", monospaced: Bool = false, autofocus: Bool = false) {
        self.init(Text(title), text: text, prompt: prompt, monospaced: monospaced, autofocus: autofocus)
    }

    public init(_ title: Text, text: Binding<String>, prompt: String = "", monospaced: Bool = false, autofocus: Bool = false) {
        self.title = title
        _text = text
        self.prompt = prompt
        self.monospaced = monospaced
        self.autofocus = autofocus
    }

    public var body: some View {
        LabeledContent {
            TextField(text: $text, prompt: Text(verbatim: prompt)) { title }
                .labelsHidden()
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .monospaced(monospaced)
                .foregroundStyle(theme.palette.ink)
                .focused($focused)
        } label: {
            title
        }
        .textRole(.body)
        .foregroundStyle(theme.palette.ink)
        .onAppear { if autofocus { focused = true } }
    }
}

/// How far a long piece of work has come: a thin capsule track filled to the fraction, with one meta line under it.
public struct ProgressLine: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let fraction: Double?
    let status: String

    public init(fraction: Double?, status: String) {
        self.fraction = fraction
        self.status = status
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.density.length(Metrics.space6)) {
            GeometryReader { proxy in
                Capsule()
                    .fill(theme.palette.selected)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(theme.palette.accentStyle)
                            .frame(width: proxy.size.width * min(1, max(0, fraction ?? 0)))
                            .animation(theme.motion.easeOut(theme.motion.sheet, reduceMotion: reduceMotion), value: fraction)
                    }
            }
            .frame(height: theme.density.length(Metrics.space4))
            Text(status)
                .textRole(.rowMeta)
                .foregroundStyle(theme.palette.secondaryInk)
                .monospacedDigit()
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(status))
        .accessibilityValue(fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "")
    }
}
