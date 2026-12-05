import SwiftUI
#if os(iOS)
import UIKit
#endif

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
        #if os(macOS)
        public var tertiaryInk = Color(nsColor: .tertiaryLabelColor)
        public var sheet = Color(nsColor: .textBackgroundColor)
        #else
        public var tertiaryInk = Color(uiColor: .tertiaryLabel)
        public var sheet = Color.sheet
        #endif
        public var control = Color.primary.opacity(0.06)
        public var hover = Color.primary.opacity(0.045)
        public var selected = Color.primary.opacity(0.08)
        public var hairline = Color.primary.opacity(0.07)
        #if os(iOS)
        /// A phone in dark mode sits on true black, where the Mac's faint tint disappears.
        public var group = Color.groupFill
        #else
        public var group = Color.primary.opacity(0.035)
        #endif
        /// What can be acted on or was chosen; nil follows the view's `.tint`.
        public var accent: Color?
        public var ok = Color.green
        public var warning = Color.orange
        public var danger = Color.red
        public var live = Color.blue
        public var done = Color.purple
        /// The categorical hues for things the person tells apart by color, such as labels, accounts or chart series.
        public var kinds = categorical
        public var sequentialBlue = blues

        private static let categorical = [
            adaptive(0x2a78d6, 0x3987e5), adaptive(0xeb6834, 0xd95926), adaptive(0x1baf7a, 0x199e70), adaptive(0xeda100, 0xc98500),
            adaptive(0xe87ba4, 0xd55181), adaptive(0x008300, 0x008300), adaptive(0x4a3aa7, 0x9085e9), adaptive(0xe34948, 0xe66767)
        ]
        private static let blues = [
            adaptive(0x86b6ef, 0x6da7ec), adaptive(0x67a1e7, 0x5797e5), adaptive(0x498ddf, 0x4088dd), adaptive(0x2a78d6, 0x2a78d6),
            adaptive(0x256fc8, 0x246ac0), adaptive(0x2165b9, 0x1e5dab), adaptive(0x1c5cab, 0x184f95)
        ]

        private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
            #if os(macOS)
            Color(
                nsColor: NSColor(name: nil) { appearance in
                    let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
                    return NSColor(
                        srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                        blue: CGFloat(rgb & 255) / 255, alpha: 1)
                })
            #else
            Color(
                uiColor: UIColor { traits in
                    let rgb = traits.userInterfaceStyle == .dark ? dark : light
                    return UIColor(
                        red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                        blue: CGFloat(rgb & 255) / 255, alpha: 1)
                })
            #endif
        }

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
        #if os(macOS)
        public var navigation = Role(size: 13, relativeTo: .body)
        public var pageTitle = Role(size: 17, weight: .semibold, relativeTo: .title2)
        public var sectionLabel = Role(size: 13, weight: .semibold, relativeTo: .headline)
        public var rowTitle = Role(size: 13, relativeTo: .body)
        public var rowMeta = Role(size: 11, relativeTo: .subheadline)
        public var body = Role(size: 13, relativeTo: .body)
        public var caption = Role(size: 10, relativeTo: .caption)
        public var figure = Role(size: 20, weight: .medium, relativeTo: .title3)
        #else
        /// On a phone every role is a Dynamic Type style at its own size, so the person's text size reaches every label.
        public var navigation = Role(size: 17, relativeTo: .body)
        public var pageTitle = Role(size: 28, weight: .bold, relativeTo: .title)
        public var sectionLabel = Role(size: 17, weight: .semibold, relativeTo: .headline)
        public var rowTitle = Role(size: 17, relativeTo: .body)
        public var rowMeta = Role(size: 13, relativeTo: .footnote)
        public var body = Role(size: 17, relativeTo: .body)
        public var caption = Role(size: 12, relativeTo: .caption)
        public var figure = Role(size: 22, weight: .semibold, relativeTo: .title2)
        #endif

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

        /// The size the platform sets each text style at, so a role left at its style's size keeps the system's own font.
        static func systemSize(_ style: Font.TextStyle) -> CGFloat {
            #if os(iOS)
            switch style {
            case .largeTitle: 34
            case .title: 28
            case .title2: 22
            case .title3: 20
            case .headline, .body: 17
            case .callout: 16
            case .subheadline: 15
            case .footnote: 13
            case .caption: 12
            case .caption2: 11
            case .extraLargeTitle: 36
            case .extraLargeTitle2: 28
            @unknown default: 17
            }
            #else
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
            #endif
        }
    }

    public struct Radii: Sendable, Equatable {
        public var sheet: CGFloat = 14
        #if os(iOS)
        /// A phone's groups follow the screen's own rounder corners.
        public var group: CGFloat = 26
        public var card: CGFloat = 26
        #else
        public var group: CGFloat = 14
        public var card: CGFloat = 16
        #endif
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
        public var fast: Double = 0.15
        public var fold: Double = 0.2
        public var sheet: Double = 0.25

        public init() {}

        public func fast(reduceMotion: Bool) -> Animation? { easeOut(fast, reduceMotion: reduceMotion) }

        public func fold(reduceMotion: Bool) -> Animation? { easeOut(fold, reduceMotion: reduceMotion) }

        public func sheet(reduceMotion: Bool) -> Animation? { easeOut(sheet, reduceMotion: reduceMotion) }

        /// An ease out lasting up to 0.3 seconds. Reduce Motion disables the animation.
        public func easeOut(_ duration: Double, reduceMotion: Bool) -> Animation? {
            guard !reduceMotion, duration > 0 else { return nil }
            return .easeOut(duration: min(duration, 0.3))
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
