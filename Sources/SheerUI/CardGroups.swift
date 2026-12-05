import SwiftUI

/// Rows on the faint group fill with the card's inset, parted by hairlines: each view the content yields is one row, so a row that
/// draws nothing takes no divider. With `dividers: false` the content is one block, such as a chart or a figure.
public struct CardGroup<Content: View>: View {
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
                        if row.id != rows.first?.id { Rectangle().fill(.hairline).frame(height: 1) }
                        row
                    }
                }
            } else {
                content
            }
        }
        .padding(.horizontal, Metrics.cardInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.groupFill, in: .rect(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}

/// The quiet name over a card, starting where the card's content starts.
public struct CardLabel: View {
    let text: Text

    public init(_ text: Text) { self.text = text }
    public init(_ text: LocalizedStringKey) { self.text = Text(text) }

    public var body: some View {
        text.font(.subheadline.weight(.medium)).foregroundStyle(.secondary).padding(.leading, Metrics.cardInset).accessibilityAddTraits(.isHeader)
    }
}

/// A section of a page of cards: its quiet name over its content, an action for the whole section at the end of the name.
public struct CardSection<Accessory: View, Content: View>: View {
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
        VStack(alignment: .leading, spacing: Metrics.space8) {
            HStack(alignment: .firstTextBaseline) {
                CardLabel(title)
                Spacer(minLength: Metrics.space8)
                accessory.font(.subheadline.weight(.medium)).buttonStyle(.borderless).padding(.trailing, Metrics.cardInset)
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
    let text: Text

    public init(_ text: Text) { self.text = text }
    public init(_ text: LocalizedStringKey) { self.text = Text(text) }

    public var body: some View {
        text.font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Metrics.cardInset)
    }
}

/// A fact in a card: its name on the left, its value on the right, quiet unless `tone` marks it as a problem. A value too long to
/// sit beside its name goes under it, whole, rather than cut.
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
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                label.foregroundStyle(.primary).fixedSize()
                Spacer(minLength: Metrics.space8)
                toned.lineLimit(1).fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                label.foregroundStyle(.primary)
                toned.font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, Metrics.space8)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var toned: some View { value.foregroundStyle(tone.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary)) }
}
