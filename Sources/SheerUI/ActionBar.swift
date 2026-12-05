import SwiftUI

private struct ActionBarShortcuts: PreferenceKey {
    struct Claim: Equatable, Sendable {
        let id: Namespace.ID
        let key: KeyEquivalent
        let modifiers: EventModifiers
    }

    static let defaultValue: [Claim] = []

    static func reduce(value: inout [Claim], nextValue: () -> [Claim]) {
        value.append(contentsOf: nextValue())
    }
}

extension EnvironmentValues {
    @Entry fileprivate var actionBarShortcutOwners: Set<Namespace.ID>?
}

/// A page's commands together on a floating capsule. Place it in the page's bottom safe area inset.
public struct ActionBar<Content: View>: View {
    private let content: Content
    @Environment(\.theme) private var theme
    @State private var shortcutOwners: Set<Namespace.ID> = []

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        FloatingGroup {
            HStack(spacing: theme.density.length(4)) { content }
                .padding(theme.density.length(5))
                .floatingSurface(Capsule(), shadow: 32)
        }
        .environment(\.actionBarShortcutOwners, shortcutOwners)
        .onPreferenceChange(ActionBarShortcuts.self) { claims in
            var claimed: [KeyEquivalent: Set<Int>] = [:]
            shortcutOwners = Set(
                claims.compactMap { claim in
                    claimed[claim.key, default: []].insert(claim.modifiers.rawValue).inserted ? claim.id : nil
                })
        }
        .transformPreference(ActionBarShortcuts.self) { $0 = [] }
    }
}

/// A command in an action bar. The one that finishes the task can take the ink fill.
public struct ActionBarButton: View {
    public enum Role: Sendable { case plain, ink }

    private let title: Text
    private let systemImage: String?
    private let key: KeyEquivalent?
    private let modifiers: EventModifiers
    private let role: Role
    private let action: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.actionBarShortcutOwners) private var shortcutOwners
    @Namespace private var shortcutID
    @State private var hovering = false

    public init(
        _ title: Text, systemImage: String? = nil, key: KeyEquivalent? = nil, modifiers: EventModifiers = .command, role: Role = .plain,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.key = key
        self.modifiers = modifiers
        self.role = role
        self.action = action
    }

    public init(
        _ title: LocalizedStringKey, systemImage: String? = nil, key: KeyEquivalent? = nil, modifiers: EventModifiers = .command, role: Role = .plain,
        action: @escaping () -> Void
    ) {
        self.init(Text(title), systemImage: systemImage, key: key, modifiers: modifiers, role: role, action: action)
    }

    public var body: some View {
        let ownsShortcut = shortcutOwners.map { enabled && $0.contains(shortcutID) } ?? true
        let shortcutKey = ownsShortcut ? key : nil
        Button(action: action) {
            HStack(spacing: theme.density.length(5)) {
                if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
                title.lineLimit(1)
                if let shortcutKey {
                    KeyHint(shortcutKey, modifiers: modifiers)
                        .theme {
                            if role == .ink {
                                $0.palette.tertiaryInk = $0.palette.sheet.opacity(0.8)
                                $0.palette.control = $0.palette.sheet.opacity(0.12)
                            }
                        }
                        .accessibilityHidden(true)
                }
            }
            .environment(\.keyHintInCapsule, true)
            .textRole(.rowTitle)
            .foregroundStyle(role == .ink ? theme.palette.sheet : theme.palette.ink)
            .padding(.leading, theme.density.length(10))
            .padding(.trailing, theme.density.length(shortcutKey == nil ? 10 : 6))
            .frame(minHeight: theme.density.length(28))
            .background(role == .ink ? theme.palette.ink : hovering && enabled ? theme.palette.hover : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .keyboardShortcut(shortcutKey.map { KeyboardShortcut($0, modifiers: modifiers, localization: .custom) })
        .preference(key: ActionBarShortcuts.self, value: enabled ? key.map { [.init(id: shortcutID, key: $0, modifiers: modifiers)] } ?? [] : [])
        .onHover { hovering = $0 }
        .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
    }
}

#if os(macOS)
/// More commands in an action bar, behind a round glyph as tall as the bar's buttons so its curve follows the bar's.
public struct ActionBarMenu<Content: View>: View {
    private let title: Text
    private let systemImage: String
    private let content: () -> Content
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    public init(_ title: Text, systemImage: String = "ellipsis", @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content
    }

    public init(_ title: LocalizedStringKey, systemImage: String = "ellipsis", @ViewBuilder content: @escaping () -> Content) {
        self.init(Text(title), systemImage: systemImage, content: content)
    }

    public var body: some View {
        let side = theme.density.length(28)
        PopUpMenu(content: content) {
            Image(systemName: systemImage)
                .foregroundStyle(theme.palette.ink)
                .frame(width: side, height: side)
                .background(hovering ? theme.palette.hover : .clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
        .help(title)
        .accessibilityLabel(title)
    }
}
#endif
