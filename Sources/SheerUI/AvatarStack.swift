import SwiftUI

/// The people on a row, tucked a third of the way under one another. Those beyond the limit share a count at the trailing edge.
/// Each mark can be an `Avatar` or any view of the same size and shape, such as one that loads its own picture.
public struct AvatarStack<Data: RandomAccessCollection, ID: Hashable, Mark: View>: View {
    private let people: Data
    private let id: KeyPath<Data.Element, ID>
    private let limit: Int
    private let size: CGFloat
    private let shape: Avatar.Shape
    private let avatar: (Data.Element) -> Mark
    @Environment(\.theme) private var theme

    public init(
        _ people: Data, id: KeyPath<Data.Element, ID>, limit: Int = 3, size: CGFloat = 24, shape: Avatar.Shape = .roundedSquare,
        @ViewBuilder avatar: @escaping (Data.Element) -> Mark
    ) {
        self.people = people
        self.id = id
        self.limit = max(0, limit)
        self.size = size
        self.shape = shape
        self.avatar = avatar
    }

    public init(
        _ people: Data, limit: Int = 3, size: CGFloat = 24, shape: Avatar.Shape = .roundedSquare, @ViewBuilder avatar: @escaping (Data.Element) -> Mark
    ) where Data.Element: Identifiable, ID == Data.Element.ID {
        self.init(people, id: \.id, limit: limit, size: size, shape: shape, avatar: avatar)
    }

    private var ring: AnyShape {
        switch shape {
        case .circle: AnyShape(Circle().inset(by: -1.5))
        case .roundedSquare: AnyShape(RoundedRectangle(cornerRadius: theme.radius.avatar, style: .continuous).inset(by: -1.5))
        }
    }

    public var body: some View {
        let visible = people.prefix(limit)
        let overflow = avatarOverflow(count: people.count, limit: limit)
        HStack(spacing: 0) {
            ForEach(visible, id: id) { person in
                avatar(person)
                    .frame(width: size, height: size)
                    .background(theme.palette.sheet, in: ring)
                    .padding(.trailing, person[keyPath: id] == visible.last?[keyPath: id] ? 0 : -size / 3)
            }
            if overflow > 0 {
                Text(overflow, format: .number.sign(strategy: .always()))
                    .textRole(.rowMeta)
                    .monospacedDigit()
                    .foregroundStyle(theme.palette.secondaryInk)
                    .padding(.horizontal, theme.density.length(6))
                    .frame(minHeight: theme.density.length(20))
                    .background(theme.palette.group, in: Capsule())
                    .padding(.leading, visible.isEmpty ? 0 : theme.density.length(4))
                    .accessibilityLabel(Text("\(overflow) more", bundle: .module))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

func avatarOverflow(count: Int, limit: Int) -> Int {
    max(0, count - max(0, limit))
}
