import SwiftUI

/// The ground of everything that floats over a page, such as an action bar, a menu, a question or a toast: Liquid Glass on macOS 26, which takes the colour of what moves beneath, answers the pointer when interactive, and turns solid under Reduce Transparency; on earlier systems the sheet with a hairline and a shadow.
struct FloatingSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    var interactive = false
    var opaque = false
    var shadow: CGFloat = 24
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content
                .background(opaque ? theme.palette.sheet : .clear, in: shape)
                .glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            content
                .background(theme.palette.sheet, in: shape)
                .overlay(shape.strokeBorder(theme.palette.hairline))
                .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.14), radius: shadow, x: 0, y: shadow / 3)
        }
    }
}

extension View {
    /// An opaque surface keeps the sheet under its content, for reading at length or over other glass, so only its edge takes the glass.
    func floatingSurface<S: InsettableShape>(_ shape: S, interactive: Bool = false, opaque: Bool = false, shadow: CGFloat = 24) -> some View {
        modifier(FloatingSurface(shape: shape, interactive: interactive, opaque: opaque, shadow: shadow))
    }
}

/// Groups floating glass so neighbouring pieces blend and can flow into one another; on earlier systems it only lays out its content.
struct FloatingGroup<Content: View>: View {
    var spacing: CGFloat?
    @ViewBuilder let content: Content

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

extension EnvironmentValues {
    /// Whether the view sits on a bar that floats over scrolling content, where controls take glass instead of a fill.
    @Entry var onFloatingBar = false
}

/// A control's ground: its fill on the page, or interactive glass on a bar floating over content on macOS 26.
struct ControlGround<S: Shape>: ViewModifier {
    let fill: Color
    let shape: S
    var interactive = true
    var emphasized = false
    @Environment(\.onFloatingBar) private var onFloatingBar

    func body(content: Content) -> some View {
        if onFloatingBar, #available(macOS 26, *) {
            content
                .background(emphasized ? fill : .clear, in: shape)
                .glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            content.background(fill, in: shape)
        }
    }
}

extension View {
    /// An emphasized ground keeps its fill over the glass too, such as a focused search field.
    func controlGround<S: Shape>(_ fill: Color, in shape: S, interactive: Bool = true, emphasized: Bool = false) -> some View {
        modifier(ControlGround(fill: fill, shape: shape, interactive: interactive, emphasized: emphasized))
    }

    /// Room for a header drawn over the content by an overlay, such as one that shows commands the content sends up: content scrolls under it and fades at its edge on macOS 26 as under `floatingBar`; earlier, a plain inset.
    @ViewBuilder func floatingBarRoom(height: CGFloat, spacing: CGFloat) -> some View {
        if #available(macOS 26, *) {
            safeAreaBar(edge: .top, spacing: spacing) { Color.clear.frame(height: height).allowsHitTesting(false) }
        } else {
            safeAreaInset(edge: .top, spacing: spacing) { Color.clear.frame(height: height).allowsHitTesting(false) }
        }
    }

    /// A bar over the top of scrolling content: on macOS 26 the content scrolls under it and fades at its edge, and its controls take glass together; earlier, a plain inset.
    @ViewBuilder func floatingBar<Bar: View>(spacing: CGFloat, @ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(macOS 26, *) {
            safeAreaBar(edge: .top, spacing: spacing) { FloatingGroup { bar() }.environment(\.onFloatingBar, true) }
        } else {
            safeAreaInset(edge: .top, spacing: spacing) { bar() }
        }
    }
}

/// A floating surface that flows into another with the same `id` in its `FloatingGroup` on macOS 26, such as a capsule growing into a panel. An opaque one keeps the sheet under its content for legibility, so only its edge takes the glass.
struct MorphingSurface<S: InsettableShape>: ViewModifier {
    let id: String
    let namespace: Namespace.ID
    let shape: S
    var interactive = false
    var opaque = false
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content
                .background(opaque ? theme.palette.sheet : .clear, in: shape)
                .glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
                .glassEffectID(id, in: namespace)
        } else {
            content.modifier(FloatingSurface(shape: shape, interactive: interactive, shadow: 32))
        }
    }
}

extension View {
    func morphingSurface<S: InsettableShape>(
        _ id: String, in namespace: Namespace.ID, shape: S, interactive: Bool = false, opaque: Bool = false
    )
        -> some View
    {
        modifier(MorphingSurface(id: id, namespace: namespace, shape: shape, interactive: interactive, opaque: opaque))
    }
}

/// Before macOS 26 a surface that cannot flow into its partner scales out of its corner instead.
func floatingTransition(scale: CGFloat, reduceMotion: Bool) -> AnyTransition {
    if #available(macOS 26, *) { return .identity }
    return reduceMotion ? .opacity : .scale(scale: scale, anchor: .bottomTrailing).combined(with: .opacity)
}

extension View {
    /// Fills behind the view with corners that follow its container's on macOS 26, so an inner fill stays concentric with the panel around it at any inset and never rounds less than `radius`; earlier, corners of `radius`.
    @ViewBuilder public func concentricBackground<S: ShapeStyle>(_ style: S, radius: CGFloat) -> some View {
        if #available(macOS 26, *) {
            background(style, in: ConcentricRectangle(corners: .concentric(minimum: .fixed(radius)), isUniform: true))
        } else {
            background(style, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

extension View {
    /// Fades a scroll view's content where it passes under a floating bar on macOS 26, firmly enough that a header's text stays legible over rows of text.
    @ViewBuilder func scrollEdgesUnderBars() -> some View {
        if #available(macOS 26, *) {
            scrollEdgeEffectStyle(.hard, for: .all)
        } else {
            self
        }
    }
}
