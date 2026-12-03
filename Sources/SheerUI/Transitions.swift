import SwiftUI

extension Theme.Motion {
    func tabSlide(reduceMotion: Bool) -> Animation? {
        fold(reduceMotion: reduceMotion)
    }
}

extension AnyTransition {
    public static func pageInsertion(reduceMotion: Bool) -> AnyTransition {
        pageInsertion(fade: Theme.standard.motion.fast(reduceMotion: reduceMotion))
    }

    fileprivate static func pageInsertion(fade: Animation?) -> AnyTransition {
        guard let fade else { return .identity }
        return .asymmetric(insertion: .opacity.animation(fade), removal: .identity)
    }
}

extension View {
    public func pageInsertion() -> some View {
        modifier(PageInsertion())
    }

    /// Dims the displayed result while its replacement is loading.
    public func switching(_ isSwitching: Bool) -> some View {
        modifier(Switching(isSwitching: isSwitching))
    }
}

private struct PageInsertion: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transition(.pageInsertion(fade: theme.motion.fast(reduceMotion: reduceMotion)))
    }
}

private struct Switching: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isSwitching: Bool

    func body(content: Content) -> some View {
        content.animation(isSwitching ? nil : theme.motion.fast(reduceMotion: reduceMotion)) {
            $0.opacity(isSwitching ? 0.5 : 1)
        }
    }
}
