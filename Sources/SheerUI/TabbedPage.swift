import SwiftUI

public struct TabbedPage<Tab: Hashable, Content: View>: View {
    @Environment(\.theme) private var theme
    let tabs: [(value: Tab, title: Text)]
    @Binding var selection: Tab
    @ViewBuilder let content: (Tab) -> Content
    @State private var visited: Set<Tab> = []
    @Environment(\.drillMotion) private var motion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(tabs: [(value: Tab, title: Text)], selection: Binding<Tab>, @ViewBuilder content: @escaping (Tab) -> Content) {
        self.tabs = tabs
        _selection = selection
        self.content = content
    }

    public init(tabs: [(value: Tab, title: LocalizedStringKey)], selection: Binding<Tab>, @ViewBuilder content: @escaping (Tab) -> Content) {
        self.init(tabs: tabs.map { ($0.value, Text($0.title)) }, selection: selection, content: content)
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(tabs, id: \.value) { tab in
                let chosen = tab.value == selection
                if chosen || visited.contains(tab.value) {
                    content(tab.value)
                        .environment(\.pageTitle, tab.title)
                        .environment(
                            \.pageAccessory,
                            tabs.count > 1
                                ? AnyView(
                                    CapsuleTabs(options: tabs, selection: .constant(tab.value)).hidden()
                                        .anchorPreference(key: TabBarPlacement.self, value: .center) { TabBarPlacement(center: $0) })
                                : nil
                        )
                        .backgroundPreferenceValue(PageShowsDetail.self) { opened in
                            Color.clear.preference(key: TabBarPlacement.self, value: TabBarPlacement(opened: opened))
                        }
                        .transformPreference(TabBarPlacement.self) { if !chosen { $0 = .defaultValue } }
                        .transformPreference(PageShowsDetail.self) { if !chosen { $0 = false } }
                        .transformPreference(ConfirmCardShown.self) { if !chosen { $0 = false } }
                        .transformPreference(TabAccessoryKey.self) { if !chosen { $0 = nil } }
                        .opacity(chosen ? 1 : 0)
                        .disabled(!chosen)
                        .allowsHitTesting(chosen)
                        .accessibilityHidden(!chosen)
                        .zIndex(chosen ? 1 : 0)
                }
            }
        }
        .backgroundPreferenceValue(ConfirmCardShown.self) { shown in
            Color.clear.preference(key: TabBarPlacement.self, value: TabBarPlacement(disabled: shown))
        }
        .overlayPreferenceValue(TabBarPlacement.self, alignment: .topLeading) { placement in
            GeometryReader { geometry in
                if tabs.count > 1, !placement.opened {
                    let center = placement.center.map { geometry[$0].y } ?? theme.density.pageHeaderCenter
                    CapsuleTabs(options: tabs, selection: $selection)
                        .disabled(placement.disabled)
                        .padding(.leading, theme.density.length(Metrics.pageInset))
                        .padding(.top, center - theme.density.length(Metrics.control) / 2)
                        .transition(DrillPush(offset: motion.tabOffset, fade: motion.fade))
                }
            }
            .animation(motion.fade, value: placement.opened)
        }
        .transformPreference(TabBarPlacement.self) { $0 = .defaultValue }
        .animation(theme.motion.easeOut(theme.motion.fold * 0.8, reduceMotion: reduceMotion), value: selection)
        .onAppear { visited.insert(selection) }
        .onChange(of: selection) { _, tab in visited.insert(tab) }
    }
}

private struct TabBarPlacement: PreferenceKey {
    var center: Anchor<CGPoint>?
    var opened = false
    var disabled = false

    static var defaultValue: Self { Self() }
    static func reduce(value: inout Self, nextValue: () -> Self) {
        let next = nextValue()
        value.center = value.center ?? next.center
        value.opened = value.opened || next.opened
        value.disabled = value.disabled || next.disabled
    }
}
