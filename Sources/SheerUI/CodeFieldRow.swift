#if os(macOS)
import SwiftUI

public struct CodeFieldRow: View {
    @Environment(\.theme) private var theme
    @Binding private var text: String
    private let title: Text
    private let systemImage: String?
    private let placeholder: String
    private let hint: Text?
    private let summary: (String) -> Text
    private let validate: (String) -> String?
    private let apply: @MainActor (String) async -> String?

    @State private var editing = false
    @State private var original = ""
    @State private var draft = ""
    @State private var applyError: String?
    @State private var applying = false

    public init(
        _ title: Text, systemImage: String? = nil, text: Binding<String>, placeholder: String = "", hint: Text? = nil,
        summary: @escaping (String) -> Text, validate: @escaping (String) -> String? = { _ in nil },
        apply: @escaping @MainActor (String) async -> String? = { _ in nil }
    ) {
        self.title = title
        self.systemImage = systemImage
        _text = text
        self.placeholder = placeholder
        self.hint = hint
        self.summary = summary
        self.validate = validate
        self.apply = apply
    }

    public init(
        _ title: LocalizedStringKey, systemImage: String? = nil, text: Binding<String>, placeholder: String = "", hint: Text? = nil,
        summary: @escaping (String) -> Text, validate: @escaping (String) -> String? = { _ in nil },
        apply: @escaping @MainActor (String) async -> String? = { _ in nil }
    ) {
        self.init(Text(title), systemImage: systemImage, text: text, placeholder: placeholder, hint: hint, summary: summary, validate: validate, apply: apply)
    }

    public var body: some View {
        LabeledContent {
            HStack(spacing: theme.density.length(Metrics.space8)) {
                summary(text).lineLimit(1)
                Button {
                    original = text
                    draft = text
                    applyError = nil
                    editing = true
                } label: {
                    Text("Edit…", bundle: .module)
                }
                .buttonStyle(.capsule(size: Metrics.rowControl))
                .fixedSize()
            }
        } label: {
            if let systemImage {
                Label {
                    title
                } icon: {
                    Image(systemName: systemImage)
                }
            } else {
                title
            }
        }
        .sheet(isPresented: $editing) {
            let validationError = validate(draft)
            FormSheet(
                title: title, action: Text("Apply", bundle: .module), canFinish: draft != original && validationError == nil,
                working: applying ? Text("Working", bundle: .module) : nil, finishShortcut: KeyboardShortcut(.return, modifiers: .command),
                finish: finish
            ) {
                CodeField(text: $draft, placeholder: placeholder, hint: hint, error: validationError ?? applyError)
                    .accessibilityLabel(title)
                    .disabled(applying)
                    .onChange(of: draft) { applyError = nil }
                    .padding(.horizontal, theme.density.length(Metrics.pageInset))
            }
        }
    }

    private func finish() {
        guard !applying, draft != original, validate(draft) == nil else { return }
        applying = true
        applyError = nil
        let value = draft
        Task { @MainActor in
            applyError = await apply(value)
            if applyError == nil {
                text = value
                editing = false
            }
            applying = false
        }
    }
}
#endif
