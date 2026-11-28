import SwiftUI

/// Everything a component draws with that a product may want its own way: colors, type, corner radii, density and motion. Components read it from the environment, so a product sets it once at its root with `.theme(_:)` and every page, row and control follows; `Theme.standard` is the library's own look.
public struct Theme: Sendable, Equatable {
    public var palette = Palette()
    public var type = TypeScale()
    public var radius = Radii()
    public var density = Density.regular
    public var groups = GroupSurface.card
    public var motion = Motion()

    public init() {}

    public static let standard = Theme()
}

extension Theme {
    public enum GroupSurface: Sendable, Equatable {
        case card, plain
    }

    /// The grounds, inks and fills. Fills and lines are the ink at low opacity so they stay right on any ground.
    public struct Palette: Sendable, Equatable {
        public var ink = Color.primary
        public var secondaryInk = Color.secondary
        public var tertiaryInk = Color(nsColor: .tertiaryLabelColor)
        public var sheet = Color(nsColor: .textBackgroundColor)
        public var control = Color.primary.opacity(0.06)
        public var hover = Color.primary.opacity(0.045)
        /// A row inside a group card already sits on a fill, so its own states are quieter than a control's and stay a clear step apart from each other.
        public var rowHover = Color.primary.opacity(0.03)
        public var rowPressed = Color.primary.opacity(0.055)
        public var selected = Color.primary.opacity(0.08)
        public var hairline = Color.primary.opacity(0.07)
        public var group = Color.primary.opacity(0.035)
        /// What can be acted on or was chosen; nil follows the view's `.tint`.
        public var accent: Color?
        public var ok = Color.green
        public var warning = Color.orange
        public var danger = Color.red
        public var live = Color.blue
        public var done = Color.purple
        /// The categorical hues for things the person tells apart by color, such as labels, accounts or chart series.
        public var kinds: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .indigo, .brown]

        public init() {}

        /// The categorical hue for an index, wrapping around.
        public func kind(_ index: Int) -> Color {
            guard !kinds.isEmpty else { return ink }
            let offset = index % kinds.count
            return kinds[offset < 0 ? offset + kinds.count : offset]
        }
    }

    /// The text roles, set in the system font or in a family the product ships, each relative to a Dynamic Type style.
    public struct TypeScale: Sendable, Equatable {
        /// A font family name; nil is the system font.
        public var family: String?
        public var navigation = Role(size: 13, relativeTo: .body)
        public var pageTitle = Role(size: 17, weight: .semibold, relativeTo: .title2)
        public var sectionLabel = Role(size: 13, weight: .semibold, relativeTo: .headline)
        public var rowTitle = Role(size: 13, relativeTo: .body)
        public var rowMeta = Role(size: 11, relativeTo: .subheadline)
        public var body = Role(size: 13, relativeTo: .body)
        public var caption = Role(size: 10, relativeTo: .caption)
        public var figure = Role(size: 20, weight: .medium, relativeTo: .title3)

        public init() {}

        /// A role's size and weight, relative to a text style. In the system font a role at its style's own size is that style; any other size is set as given.
        public struct Role: Sendable, Equatable {
            public var size: CGFloat
            public var weight: Font.Weight
            public var relativeTo: Font.TextStyle

            public init(size: CGFloat, weight: Font.Weight = .regular, relativeTo: Font.TextStyle) {
                self.size = size
                self.weight = weight
                self.relativeTo = relativeTo
            }
        }

        public func font(_ role: Role) -> Font {
            if let family { return .custom(family, size: role.size, relativeTo: role.relativeTo).weight(role.weight) }
            if role.size == Self.systemSize(role.relativeTo) { return .system(role.relativeTo).weight(role.weight) }
            return .system(size: role.size, weight: role.weight)
        }

        /// The size macOS sets each text style at, so a role left at its style's size keeps the system's own font.
        static func systemSize(_ style: Font.TextStyle) -> CGFloat {
            switch style {
            case .largeTitle: 26
            case .title: 22
            case .title2: 17
            case .title3: 15
            case .headline, .body: 13
            case .callout: 12
            case .subheadline: 11
            case .footnote, .caption, .caption2: 10
            case .extraLargeTitle: 36
            case .extraLargeTitle2: 28
            @unknown default: 13
            }
        }
    }

    public struct Radii: Sendable, Equatable {
        public var sheet: CGFloat = 14
        public var group: CGFloat = 14
        public var card: CGFloat = 16
        public var row: CGFloat = 10
        public var sidebarRow: CGFloat = 9
        public var avatar: CGFloat = 6
        public var badge: CGFloat = 5

        public init() {}
    }

    /// How much room rows, controls and gaps take; regular is the library's standard sizes.
    public enum Density: Sendable, Equatable, CaseIterable {
        case compact
        case regular
        case comfortable

        var scale: CGFloat {
            switch self {
            case .compact: 0.86
            case .regular: 1
            case .comfortable: 1.18
            }
        }

        /// A length from `Metrics` at this density, rounded to whole points.
        public func length(_ standard: CGFloat) -> CGFloat { (standard * scale).rounded() }
    }

    public struct Motion: Sendable, Equatable {
        public var hover: Double = 0.12
        public var press: Double = 0.08
        public var fold: Double = 0.2
        public var sheet: Double = 0.25

        public init() {}

        /// An ease out of `duration`, or none under Reduce Motion.
        public func easeOut(_ duration: Double, reduceMotion: Bool) -> Animation? {
            reduceMotion ? nil : .easeOut(duration: duration)
        }
    }
}

extension EnvironmentValues {
    @Entry public var theme = Theme.standard
}

extension View {
    /// Sets the theme for everything inside.
    public func theme(_ theme: Theme) -> some View {
        environment(\.theme, theme)
    }

    /// Adjusts the theme inherited from outside, such as a denser one for a popover.
    public func theme(_ adjust: @escaping (inout Theme) -> Void) -> some View {
        transformEnvironment(\.theme, transform: adjust)
    }
}

/// A text role applied through the theme, so a product's family and sizes reach every label.
public enum TextRole: Sendable, CaseIterable {
    case navigation
    case pageTitle
    case sectionLabel
    case rowTitle
    case rowMeta
    case body
    case caption
    case figure

    func role(in scale: Theme.TypeScale) -> Theme.TypeScale.Role {
        switch self {
        case .navigation: scale.navigation
        case .pageTitle: scale.pageTitle
        case .sectionLabel: scale.sectionLabel
        case .rowTitle: scale.rowTitle
        case .rowMeta: scale.rowMeta
        case .body: scale.body
        case .caption: scale.caption
        case .figure: scale.figure
        }
    }
}

private struct TextRoleModifier: ViewModifier {
    let role: TextRole
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.font(theme.type.font(role.role(in: theme.type)))
    }
}

extension View {
    /// Sets text in one of the theme's roles.
    public func textRole(_ role: TextRole) -> some View {
        modifier(TextRoleModifier(role: role))
    }
}
