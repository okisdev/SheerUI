import SwiftUI

extension EnvironmentValues {
    /// Whether the view sits under a tab row that holds the view's own controls.
    @Entry public var hostsTabAccessory = false
}

/// The controls of the chosen tab, carried up to the right end of its tab row.
public struct TabAccessoryKey: PreferenceKey {
    public static var defaultValue: TabAccessory? { nil }
    public static func reduce(value: inout TabAccessory?, nextValue: () -> TabAccessory?) { value = nextValue() ?? value }
}

public struct TabAccessory: Equatable {
    public let id: String
    public let view: AnyView
    public static func == (lhs: Self, rhs: Self) -> Bool { false }
}

extension View {
    /// Puts a tab's controls at the right end of the tab row above it, or above the view when no tab row holds it.
    public func tabAccessory<Accessory: View>(_ id: String, @ViewBuilder _ accessory: () -> Accessory) -> some View {
        modifier(TabAccessoryPlacement(id: id, accessory: accessory()))
    }
}

private struct TabAccessoryPlacement<Accessory: View>: ViewModifier {
    @Environment(\.theme) var theme
    let id: String
    let accessory: Accessory
    @Environment(\.hostsTabAccessory) private var hosted

    @Environment(\.isEnabled) private var enabled
    @State private var confirmCardShown = false

    func body(content: Content) -> some View {
        let page = content.onConfirmCardChange { confirmCardShown = $0 }
        let controls = accessory.disabled(confirmCardShown || !enabled)
        if hosted {
            page.preference(key: TabAccessoryKey.self, value: TabAccessory(id: id, view: AnyView(controls)))
        } else {
            VStack(spacing: theme.density.length(Metrics.space10)) {
                HStack(spacing: theme.density.length(Metrics.space8)) {
                    Spacer(minLength: 0)
                    controls
                }
                .buttonStyle(.circle)
                .frame(height: theme.density.length(Metrics.control))
                .padding(.horizontal, theme.density.length(Metrics.pageInset))
                page
            }
        }
    }
}
