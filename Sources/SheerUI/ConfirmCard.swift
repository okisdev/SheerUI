import SwiftUI

/// A question asked inside the window rather than in a system alert: a card on the sheet over the dimmed content it is about, with its answers as capsules. An answer with no role is the one the question proposes and is filled with ink; a cancel answer is soft; a destructive one is soft with its title in the danger color. Give the proposed answer `.keyboardShortcut(.defaultAction)` and the cancel answer `.keyboardShortcut(.cancelAction)`.
public struct ConfirmCard<Field: View, Actions: View>: View {
    private let title: Text
    private let message: Text?
    private let field: Field?
    private let actions: Actions
    @Environment(\.theme) private var theme

    /// A question with a field to fill in before answering, such as a password.
    public init(_ title: Text, message: Text? = nil, @ViewBuilder field: () -> Field, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.message = message
        self.field = field()
        self.actions = actions()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.radius.card, style: .continuous)
        VStack(alignment: .leading, spacing: theme.density.length(Metrics.space16)) {
            VStack(alignment: .leading, spacing: theme.density.length(Metrics.space6)) {
                title.textRole(.sectionLabel).foregroundStyle(theme.palette.ink)
                if let message { message.textRole(.body).foregroundStyle(theme.palette.secondaryInk) }
            }
            .frame(width: 300, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            if let field {
                field
                    .textFieldStyle(.plain)
                    .padding(.horizontal, theme.density.length(Metrics.space12))
                    .frame(height: theme.density.length(Metrics.control))
                    .background(theme.palette.group, in: .rect(cornerRadius: theme.radius.row, style: .continuous))
            }
            HStack(spacing: theme.density.length(Metrics.space8)) { actions }
                .buttonStyle(ConfirmButtonStyle())
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(theme.density.length(Metrics.space20))
        .frame(minWidth: 340, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
        .floatingSurface(shape, opaque: true, shadow: 28)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

extension ConfirmCard where Field == EmptyView {
    public init(_ title: Text, message: Text? = nil, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.message = message
        field = nil
        self.actions = actions()
    }
}

extension EnvironmentValues {
    @Entry fileprivate var answerConfirmCard: @MainActor () -> Void = {}
}

private struct ConfirmButtonStyle: PrimitiveButtonStyle {
    @Environment(\.answerConfirmCard) private var answer

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) {
            configuration.trigger()
            answer()
        } label: {
            configuration.label
        }
        .buttonStyle(CapsuleButtonStyle(weight: configuration.role == nil ? .ink : .plain, size: Metrics.rowControl))
    }
}

/// Whether a question is up anywhere below, so controls outside the dimmed view can stand down while it is answered.
private struct ConfirmCardShown: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// Calls `action` when a `confirmCard` question below this view appears or is answered, so a shortcut outside the dimmed view, such as Escape on a sidebar, can stand down meanwhile.
    public func onConfirmCardChange(_ action: @escaping (Bool) -> Void) -> some View {
        onPreferenceChange(ConfirmCardShown.self) { shown in action(shown) }
    }

    /// Asks a `ConfirmCard` question over this view while `isPresented` is true, with the view under it disabled; each answer sets it back to false.
    public func confirmCard<Actions: View>(
        isPresented: Binding<Bool>, title: Text, message: Text? = nil, @ViewBuilder actions: @escaping () -> Actions
    ) -> some View {
        modifier(ConfirmCardHost(isPresented: isPresented, title: title, message: message, field: { EmptyView() }, actions: actions))
    }

    /// Asks a `ConfirmCard` question with a field to fill in.
    public func confirmCard<Field: View, Actions: View>(
        isPresented: Binding<Bool>, title: Text, message: Text? = nil, @ViewBuilder field: @escaping () -> Field,
        @ViewBuilder actions: @escaping () -> Actions
    ) -> some View {
        modifier(ConfirmCardHost(isPresented: isPresented, title: title, message: message, field: field, actions: actions))
    }
}

private struct ConfirmCardHost<Field: View, Actions: View>: ViewModifier {
    @Binding var isPresented: Bool
    let title: Text
    let message: Text?
    let field: () -> Field
    let actions: () -> Actions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .disabled(isPresented)
            .accessibilityHidden(isPresented)
            .preference(key: ConfirmCardShown.self, value: isPresented)
            .overlay {
                ZStack {
                    if isPresented {
                        Color.black.opacity(0.18)
                            .contentShape(.rect)
                            .transition(.opacity)
                        ConfirmCard(title, message: message, field: field, actions: actions)
                            .environment(\.answerConfirmCard, { isPresented = false })
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
                    }
                }
                .animation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.1), value: isPresented)
            }
    }
}
