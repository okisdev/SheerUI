#if os(iOS)
import SwiftUI
import UIKit

/// A phone's places as glyphs along the bottom of the screen, on the page's own ground: the chosen one sits on a filled capsule,
/// the rest are in secondary ink, with no band, label or glass, because the content is the brightest thing on screen.
public struct IconTabBar<Value: Hashable>: View {
    public struct Item {
        let value: Value
        let title: Text
        let systemImage: String

        public init(_ value: Value, title: Text, systemImage: String) {
            self.value = value
            self.title = title
            self.systemImage = systemImage
        }

        public init(_ value: Value, title: LocalizedStringKey, systemImage: String) {
            self.init(value, title: Text(title), systemImage: systemImage)
        }
    }

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @State private var width: CGFloat = 0
    /// Where a slide's finger is, cleared by the system when the slide ends or is cancelled, so the capsule never stays
    /// where an interrupted slide left it.
    @GestureState private var dragX: CGFloat?
    /// Whether the touch under way has travelled along the bar, set as it moves and cleared when the next touch begins, so a
    /// finger that slides away and comes back is still a slide when it lifts.
    @State private var wandered = false
    /// The keyboard covers the foot of the screen, where the bar sits, so the bar steps away while it is up rather than ride on it.
    @State private var keyboardShown = false
    private let items: [Item]
    @Binding private var selected: Value
    private let reselect: ((Value) -> Void)?

    /// `reselect` hears a tap on the place already chosen, which by the platform's convention returns that place to its start.
    public init(_ items: [Item], selection: Binding<Value>, reselect: ((Value) -> Void)? = nil) {
        self.items = items
        _selected = selection
        self.reselect = reselect
    }

    private func select(_ value: Value) {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0)) {
            selected = value
        }
    }

    private var slot: CGFloat { items.isEmpty ? 0 : width / CGFloat(items.count) }

    /// The place under `x`, a position from the bar's left edge as touches report it; places count from the leading edge, which
    /// is the right one in a right to left layout.
    private func index(at x: CGFloat) -> Int {
        guard slot > 0, !items.isEmpty else { return 0 }
        let visual = min(items.count - 1, max(0, Int(x / slot)))
        return direction == .rightToLeft ? items.count - 1 - visual : visual
    }

    /// Travel along the bar rather than up or down from it: past a few points sideways, and more sideways than vertical.
    private static func alongBar(_ translation: CGSize) -> Bool {
        abs(translation.width) > Metrics.space4 && abs(translation.width) >= abs(translation.height)
    }

    /// The middle of place `index`, from the bar's left edge.
    private func center(of index: Int) -> CGFloat {
        let visual = direction == .rightToLeft ? items.count - 1 - index : index
        return slot * (CGFloat(visual) + 0.5)
    }

    public var body: some View {
        let selectedIndex = items.firstIndex { $0.value == selected } ?? 0
        // The capsule rides under the finger while it slides, and rests on the chosen place otherwise.
        let center = dragX.map { min(max($0, slot / 2), width - slot / 2) } ?? center(of: selectedIndex)
        let lit = dragX.map(index(at:)) ?? selectedIndex
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                Image(systemName: item.systemImage)
                    .symbolVariant(.fill)
                    .font(.system(.title3, weight: .medium))
                    .foregroundStyle(index == lit ? theme.palette.ink : theme.palette.secondaryInk)
                    .frame(width: Metrics.tabItemWidth, height: Metrics.tabItemHeight)
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                    .accessibilityElement()
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(item.value == selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { item.value == selected ? reselect?(item.value) : select(item.value) }
                    .help(item.title)
            }
        }
        .background {
            // The capsule is placed from the bar's left edge in either direction, as touches are measured.
            if width > 0, !items.isEmpty {
                Color.clear.overlay(alignment: .leading) {
                    Capsule().fill(theme.palette.selected)
                        .frame(width: Metrics.tabItemWidth, height: Metrics.tabItemHeight)
                        .offset(x: center - Metrics.tabItemWidth / 2)
                        .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0), value: dragX == nil)
                }
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
        // One gesture takes both taps and slides, because a button under a slide still fires when the finger lifts near it and
        // sends the selection back to where the slide began.
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($dragX) { drag, x, _ in
                    guard slot > 0, x != nil || Self.alongBar(drag.translation) else { return }
                    x = drag.location.x
                }
                .onChanged { drag in
                    if drag.translation == .zero { wandered = false }
                    if Self.alongBar(drag.translation) { wandered = true }
                }
                .onEnded { drag in
                    guard slot > 0 else { return }
                    let slid = wandered
                    wandered = false
                    let under = index(at: drag.location.x)
                    if !slid {
                        // A finger that barely moved is a tap; one that went up or down instead of along the bar did not mean
                        // the bar and changes nothing.
                        guard abs(drag.translation.height) <= Metrics.space8 * 2 else { return }
                        if items[under].value == selected { reselect?(selected) } else { select(items[under].value) }
                        return
                    }
                    // A slide lands on the place under the finger or, thrown, carries on to the next place in its direction,
                    // never further, so a fast slide that stops on a place stays there.
                    let ahead = index(at: drag.location.x + drag.velocity.width * Metrics.tabThrowLookahead)
                    select(items[min(under + 1, max(under - 1, ahead))].value)
                }
        )
        .padding(.horizontal, Metrics.space16)
        .padding(.top, Metrics.space8)
        .background(theme.palette.sheet)
        .background(alignment: .top) {
            // Content scrolling down to the bar fades into it rather than being cut at its edge.
            LinearGradient(colors: [theme.palette.sheet.opacity(0), theme.palette.sheet], startPoint: .top, endPoint: .bottom)
                .frame(height: Metrics.space24)
                .offset(y: -Metrics.space24)
                .allowsHitTesting(false)
        }
        .sensoryFeedback(.selection, trigger: lit)
        .opacity(keyboardShown ? 0 : 1)
        .allowsHitTesting(!keyboardShown)
        .accessibilityHidden(keyboardShown)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardShown = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardShown = false }
    }
}
#endif
