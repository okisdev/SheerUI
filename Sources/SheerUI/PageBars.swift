#if os(iOS)
import SwiftUI
import UIKit

/// A phone page's own bar in place of the navigation bar: the title and its controls on one row over the page's one meta line.
/// The navigation bar keeps room for its own items and folds controls into an overflow menu, so the page lays them out across
/// the full width itself. The meta line keeps its room when there is none, so every page that uses the bar starts its content
/// at the same height.
public struct PageBar<Trailing: View>: View {
    let title: Text
    let meta: Text?
    let trailing: Trailing
    @State private var room: CGFloat = 0
    @State private var naturalWidth: CGFloat = 0

    public init(title: Text, meta: Text? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.meta = meta
        self.trailing = trailing()
    }

    public init(title: LocalizedStringKey, meta: Text? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: Text(title), meta: meta, trailing: trailing)
    }

    private var heading: some View {
        title.font(.title2.weight(.bold)).lineLimit(1).accessibilityAddTraits(.isHeader)
    }

    public var body: some View {
        // The title and its controls share the row while it holds both, measured at their natural widths; otherwise the controls
        // move under the title, scrolling sideways if even that row is too narrow, so the bar never grows past the screen.
        let stacked = naturalWidth > room && room > 0
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Metrics.space8) {
                heading
                Spacer(minLength: 0)
                if !stacked { trailing }
            }
            .frame(minHeight: Metrics.control + 4)
            if stacked {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Metrics.space8) { trailing }
                    ScrollView(.horizontal) { HStack(spacing: Metrics.space8) { trailing } }.scrollIndicators(.hidden)
                }
                .padding(.top, 6)
            }
            (meta ?? Text(verbatim: " ")).font(.caption).foregroundStyle(.secondary).lineLimit(1).padding(.top, stacked ? 4 : -2)
                .accessibilityHidden(meta == nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            room = $0
        }
        .background {
            HStack(spacing: Metrics.space8) {
                heading.fixedSize()
                trailing.fixedSize()
            }
            .fixedSize()
            .hidden()
            .accessibilityHidden(true)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                naturalWidth = $0
            }
        }
        .padding(.horizontal, Metrics.pageInset)
        .padding(.vertical, 6)
    }
}

extension PageBar where Trailing == EmptyView {
    public init(title: Text, meta: Text? = nil) {
        self.init(title: title, meta: meta) { EmptyView() }
    }

    public init(title: LocalizedStringKey, meta: Text? = nil) {
        self.init(title: Text(title), meta: meta) { EmptyView() }
    }
}

extension View {
    /// Replaces the navigation bar of the first page of a stack with `bar`, usually a `PageBar`, pinned above the content, which
    /// scrolls under it with the system's soft edge.
    @ViewBuilder public func pageBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26, *) {
            toolbar(.hidden, for: .navigationBar).scrollEdgeEffectStyle(.soft, for: .top).safeAreaBar(edge: .top, content: bar)
        } else {
            toolbar(.hidden, for: .navigationBar).safeAreaInset(edge: .top) { bar().background(Color.sheet) }
        }
    }

    /// Pins `bar` under the content as the page's action bar; the content scrolls under the system's firm edge, which keeps the
    /// buttons legible over text.
    @ViewBuilder public func bottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26, *) {
            scrollEdgeEffectStyle(.hard, for: .bottom).safeAreaBar(edge: .bottom, content: bar)
        } else {
            safeAreaInset(edge: .bottom) { bar().background(Color.sheet) }
        }
    }

    /// Draws a pushed page's bar in place of the navigation bar: the way back, `title` or the page's `pageBarCenter`, and the
    /// page's `pageCommands` as round glyphs. Apply it where the stack creates the page, with the name the stack knows it by;
    /// a page whose subject changes while it is open names itself with `pageBarTitle`. Because the first page draws its bar with
    /// `pageBar` and the pushed page draws this one, a swipe back moves each bar with its page instead of carrying the system bar
    /// from one to the other. The system's swipe back, which hiding the navigation bar turns off, is kept.
    public func pushedPageBar(title: Text) -> some View { modifier(PushedPageBar(title: title)) }

    public func pushedPageBar(title: LocalizedStringKey) -> some View { pushedPageBar(title: Text(title)) }

    /// The page's own name for its pushed bar, for a page whose subject changes while it is open.
    public func pageBarTitle(_ title: Text) -> some View { transformPreference(PageBarItemsKey.self) { $0.title = title } }

    public func pageBarTitle(_ title: LocalizedStringKey) -> some View { pageBarTitle(Text(title)) }

    /// A control for the middle of the page's pushed bar, in place of its name, such as the span a page shows.
    public func pageBarCenter<Center: View>(@ViewBuilder _ center: () -> Center) -> some View {
        let view = AnyView(center())
        return transformPreference(PageBarItemsKey.self) { $0.center = view }
    }
}

struct PageBarItems {
    var title: Text?
    var center: AnyView?
}

struct PageBarItemsKey: PreferenceKey {
    static var defaultValue: PageBarItems { PageBarItems() }

    static func reduce(value: inout PageBarItems, nextValue: () -> PageBarItems) {
        let next = nextValue()
        value.title = next.title ?? value.title
        value.center = next.center ?? value.center
    }
}

private struct PushedPageBar: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let title: Text
    @State private var commandsWidth: CGFloat = 0
    @State private var barWidth: CGFloat = 0
    @State private var centerSize: CGSize = .zero

    private static let height: CGFloat = Metrics.control + 18
    private static let button: CGFloat = Metrics.control + 10
    /// The room between the bar and the page's first content, as much as a section keeps from the next.
    private static let gap: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar(.hidden, for: .navigationBar)
            .background(SwipeBack())
            .reservingBar(height: Self.height + Self.gap)
            .overlayPreferenceValue(PageBarItemsKey.self, alignment: .top) { items in bar(items) }
            .overlayPreferenceValue(PageCommandsKey.self, alignment: .topTrailing) { commands in
                if let commands {
                    HStack(spacing: Metrics.space8) { commands.view }
                        .labelStyle(.iconOnly).menuStyle(.button).buttonStyle(.circle(size: Self.button))
                        .frame(height: Self.height)
                        .onGeometryChange(for: CGFloat.self) {
                            $0.size.width
                        } action: {
                            commandsWidth = $0
                        }
                        .padding(.trailing, Metrics.pageInset)
                        .environment(\.onFloatingBar, true)
                }
            }
            // What the page handed up is drawn here; nothing above sees it as its own.
            .transformPreference(PageBarItemsKey.self) { $0 = PageBarItems() }
            .transformPreference(PageCommandsKey.self) { $0 = nil }
    }

    private func bar(_ items: PageBarItems) -> some View {
        HStack(spacing: Metrics.space8) {
            Button {
                dismiss()
            } label: {
                Label {
                    Text("Back", bundle: .module)
                } icon: {
                    Image(systemName: "chevron.backward")
                }
            }
            .buttonStyle(.circle(size: Self.button))
            .environment(\.onFloatingBar, true)
            Spacer(minLength: 0)
        }
        .overlay {
            // The middle keeps clear of the wider end, the way back or the page's commands, so the two never overlap; a
            // control too wide for the room left, as at the largest text sizes, is drawn smaller rather than over the ends.
            let side = max(Self.button, commandsWidth) + 16
            // With commands too wide to leave any room, the middle keeps the room beside the way back alone.
            let room = barWidth - 2 * side > 0 ? barWidth - 2 * side : max(0, barWidth - 2 * (Self.button + 16))
            let fit =
                centerSize.width > 0 && centerSize.height > 0 ? min(1, room / centerSize.width, (Self.height - 8) / centerSize.height) : 1
            Group {
                if let center = items.center {
                    center.fixedSize()
                        .onGeometryChange(for: CGSize.self) {
                            $0.size
                        } action: {
                            centerSize = $0
                        }
                        .scaleEffect(max(0.4, fit))
                } else {
                    (items.title ?? title).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.85).truncationMode(.middle)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .padding(.horizontal, barWidth - 2 * side > 0 ? side : Self.button + 16)
        }
        .padding(.horizontal, Metrics.pageInset)
        .frame(height: Self.height)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width - 2 * Metrics.pageInset
        } action: {
            barWidth = $0
        }
        .background {
            if #unavailable(iOS 26) { Color.sheet.ignoresSafeArea(edges: .top) }
        }
    }
}

extension View {
    /// Reserves the bar's room above the content as a bar the content scrolls under with the system's soft edge, for a bar drawn
    /// over it.
    @ViewBuilder fileprivate func reservingBar(height: CGFloat) -> some View {
        if #available(iOS 26, *) {
            // The system sizes the edge effect from what the bar draws and passes over a clear color, so the room is filled with an
            // invisible one to soften content under the whole bar.
            scrollEdgeEffectStyle(.soft, for: .top).safeAreaBar(edge: .top) { Color.black.opacity(0.001).frame(height: height) }
        } else {
            safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: height) }
        }
    }
}

/// Keeps the system's swipe back to the page before, which the system turns off along with the bar it hides. The gestures stay
/// the system's own, with their feel and their cancel; they are only allowed to begin again where there is a page to go back to.
private struct SwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let edge = navigationController?.interactivePopGestureRecognizer else { return }
            edge.isEnabled = true
            edge.delegate = PopGate.shared
            if #available(iOS 26, *), let content = navigationController?.interactiveContentPopGestureRecognizer {
                content.isEnabled = true
                content.delegate = PopGate.shared
            }
        }
    }
}

@MainActor
private final class PopGate: NSObject, UIGestureRecognizerDelegate {
    static let shared = PopGate()

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let navigation = Self.navigation(from: gesture.view), navigation.viewControllers.count > 1, navigation.transitionCoordinator == nil,
            navigation.topViewController?.navigationItem.hidesBackButton != true, let view = gesture.view
        else { return false }
        let touched = view.hitTest(gesture.location(in: view), with: nil)
        // A stack inside the page with pages of its own, at any depth, goes back first, so the swipe pops its page rather than an
        // outer one.
        var inner = Self.navigation(from: touched)
        while let current = inner, current !== navigation {
            if current.viewControllers.count > 1 { return false }
            inner = Self.navigation(from: current.view.superview)
        }
        // A swipe from inside the page goes back only where nothing under the finger can still scroll back sideways, as when
        // paging back to the page before in a row of pages; the edge swipe always goes back.
        guard gesture !== navigation.interactivePopGestureRecognizer else { return true }
        let direction = view.effectiveUserInterfaceLayoutDirection
        var hit = touched
        while let current = hit {
            if let scroll = current as? UIScrollView, Self.canScrollBack(scroll, in: direction) { return false }
            hit = current.superview
        }
        return true
    }

    /// A sideways scroller already at its start waits for the swipe back, so a swipe toward the page before on the first of a row
    /// of pages goes back rather than bouncing; a swipe the other way fails the swipe back at once and pages on.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard let scroll = other.view as? UIScrollView, other === scroll.panGestureRecognizer, Self.scrollsSideways(scroll) else { return false }
        return !Self.canScrollBack(scroll, in: (gesture.view ?? scroll).effectiveUserInterfaceLayoutDirection)
    }

    private static func scrollsSideways(_ scroll: UIScrollView) -> Bool {
        scroll.isScrollEnabled && scroll.contentSize.width + scroll.adjustedContentInset.left + scroll.adjustedContentInset.right > scroll.bounds.width + 1
    }

    /// Whether the scroller can still move toward its start: its left end in a left to right layout, its right end in a right to
    /// left one, where the swipe back also runs the other way.
    private static func canScrollBack(_ scroll: UIScrollView, in direction: UIUserInterfaceLayoutDirection) -> Bool {
        guard scrollsSideways(scroll) else { return false }
        let start = -scroll.adjustedContentInset.left
        let end = scroll.contentSize.width - scroll.bounds.width + scroll.adjustedContentInset.right
        return direction == .rightToLeft ? scroll.contentOffset.x < end - 1 : scroll.contentOffset.x > start + 1
    }

    /// The navigation controller nearest to `view` in the responder chain.
    private static func navigation(from view: UIView?) -> UINavigationController? {
        var responder: UIResponder? = view
        while let next = responder, !(next is UINavigationController) { responder = next.next }
        return responder as? UINavigationController
    }
}
#endif
