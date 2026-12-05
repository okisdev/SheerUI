import SwiftUI

extension EnvironmentValues {
    /// Whether the view stands inside a `CardGroup`, which already insets its rows, so a row does not inset itself again.
    @Entry var insideCard = false
}

/// Rows on the group fill with the card's inset, parted by hairlines: each view the content yields is one row, so a row that draws
/// nothing takes no divider. With `dividers: false` the content is one block, such as a chart or a figure.
public struct CardGroup<Content: View>: View {
    @Environment(\.theme) private var theme
    let dividers: Bool
    let content: Content

    public init(dividers: Bool = true, @ViewBuilder content: () -> Content) {
        self.dividers = dividers
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if dividers {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Rectangle().fill(theme.palette.hairline).frame(height: 1) }
                        row
                    }
                }
            } else {
                content
            }
        }
        .environment(\.insideCard, true)
        .padding(.horizontal, theme.density.length(Metrics.cardInset))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.palette.group, in: .rect(cornerRadius: theme.radius.card, style: .continuous))
    }
}

/// The quiet name over a card, starting where the card's content starts.
public struct CardLabel: View {
    @Environment(\.theme) private var theme
    let text: Text

    public init(_ text: Text) { self.text = text }
    public init(_ text: LocalizedStringKey) { self.text = Text(text) }

    public var body: some View {
        text.font(.subheadline.weight(.medium)).foregroundStyle(theme.palette.secondaryInk)
            .padding(.leading, theme.density.length(Metrics.cardInset))
            .accessibilityAddTraits(.isHeader)
    }
}

/// A section of a page of cards: its quiet name over its content, an action for the whole section at the end of the name.
public struct CardSection<Accessory: View, Content: View>: View {
    @Environment(\.theme) private var theme
    let title: Text
    let accessory: Accessory
    let content: Content

    public init(_ title: Text, @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    public init(_ title: LocalizedStringKey, @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content) {
        self.init(Text(title), accessory: accessory, content: content)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.density.length(Metrics.space8)) {
            HStack(alignment: .firstTextBaseline) {
                CardLabel(title)
                Spacer(minLength: theme.density.length(Metrics.space8))
                if Accessory.self != EmptyView.self {
                    accessory.font(.subheadline.weight(.medium)).buttonStyle(.borderless)
                        .padding(.trailing, theme.density.length(Metrics.cardInset))
                }
            }
            content
        }
    }
}

extension CardSection where Accessory == EmptyView {
    public init(_ title: Text, @ViewBuilder content: () -> Content) {
        self.init(title, accessory: { EmptyView() }, content: content)
    }

    public init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(Text(title), accessory: { EmptyView() }, content: content)
    }
}

/// The note under a card, inset to the card's content.
public struct CardNote: View {
    @Environment(\.theme) private var theme
    let text: Text

    public init(_ text: Text) { self.text = text }
    public init(_ text: LocalizedStringKey) { self.text = Text(text) }

    public var body: some View {
        text.textRole(.rowMeta).foregroundStyle(theme.palette.secondaryInk).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, theme.density.length(Metrics.cardInset))
    }
}

/// A fact in a card: its name on the left, its value on the right, quiet unless `tone` marks it as a problem. A value too wide to
/// sit beside its name goes under it, whole, rather than cut; a value of several lines keeps them all. It is a labeled content, so
/// VoiceOver reads the name with a value that is text and still reaches each control in a value that holds some.
public struct FactLine<Value: View>: View {
    let label: Text
    let tone: Color?
    let value: Value

    public init(label: Text, tone: Color? = nil, @ViewBuilder value: () -> Value) {
        self.label = label
        self.tone = tone
        self.value = value()
    }

    public init(label: LocalizedStringKey, tone: Color? = nil, @ViewBuilder value: () -> Value) {
        self.init(label: Text(label), tone: tone, value: value)
    }

    public var body: some View {
        LabeledContent {
            value
        } label: {
            label
        }
        .labeledContentStyle(FactLineStyle(tone: tone))
    }
}

private struct FactLineStyle: LabeledContentStyle {
    @Environment(\.theme) private var theme
    let tone: Color?

    func makeBody(configuration: Configuration) -> some View {
        let value = configuration.content.foregroundStyle(tone.map { AnyShapeStyle($0) } ?? AnyShapeStyle(theme.palette.secondaryInk))
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                configuration.label.foregroundStyle(theme.palette.ink).fixedSize()
                Spacer(minLength: theme.density.length(Metrics.space8))
                value.multilineTextAlignment(.trailing).fixedSize()
            }
            .padding(.vertical, 6)
            VStack(alignment: .leading, spacing: 2) {
                configuration.label.foregroundStyle(theme.palette.ink)
                value.font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, theme.density.length(Metrics.space8))
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.vertical, 2)
    }
}
