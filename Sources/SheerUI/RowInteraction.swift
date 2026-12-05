#if os(macOS)
import AppKit
#endif
import SwiftUI

struct RowInteraction {
    var hovering = false
    var pressed = false

    func fill(in palette: Theme.Palette, selected: Bool, sheet: Bool = false) -> Color {
        if pressed { return palette.control }
        return selected ? (sheet ? palette.sheet : palette.selected) : .clear
    }
}

extension EnvironmentValues {
    @Entry var rowInteraction = RowInteraction()
}

struct RowSecondaryInk: ShapeStyle {
    var resting: Color?

    func resolve(in environment: EnvironmentValues) -> Color {
        let palette = environment.theme.palette
        return environment.rowInteraction.hovering ? palette.ink : resting ?? palette.secondaryInk
    }
}

struct RowSurface: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @Environment(\.pixelLength) private var pixel
    @State private var hovering = false
    @State private var pressed = false
    var selected = false
    let radius: CGFloat
    var namespace: Namespace.ID?
    var sheet = false
    var buttonPressed: Bool?
    var listRole: ListRow.Role?

    func body(content: Content) -> some View {
        let state = RowInteraction(hovering: hovering && enabled && listRole != .static, pressed: (buttonPressed ?? pressed) && enabled)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .opacity(listRole != nil && listRole != .static && state.pressed ? 0.6 : 1)
            .environment(\.rowInteraction, state)
            .background {
                let color = listRole?.fill(for: state, selected: selected, in: theme.palette) ?? state.fill(in: theme.palette, selected: selected, sheet: sheet)
                let fill = shape.fill(color)
                    .overlay {
                        if sheet && selected { shape.strokeBorder(theme.palette.hairline, lineWidth: pixel) }
                    }
                if selected, let namespace, !reduceMotion {
                    fill.matchedGeometryEffect(id: "selection", in: namespace)
                } else {
                    fill
                }
            }
            #if os(macOS)
        .background {
            if state.hovering && buttonPressed == nil && listRole != .static {
                RowPressTracking(pressed: $pressed)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onDisappear { pressed = false }
            }
        }
            #endif
            .contentShape(shape)
            .onHover { hovering = $0 }
            .animation(theme.motion.easeOut(theme.motion.hover, reduceMotion: reduceMotion), value: hovering)
    }
}

#if os(macOS)
private struct RowPressTracking: NSViewRepresentable {
    @Binding var pressed: Bool

    final class Target: NSView {
        var monitor: Any?
    }

    func makeNSView(context: Context) -> Target {
        let view = Target()
        view.monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak view] event in
            if event.type == .leftMouseUp {
                pressed = false
            } else if let view, event.window === view.window, view.bounds.contains(view.convert(event.locationInWindow, from: nil)) {
                pressed = true
            }
            return event
        }
        return view
    }

    func updateNSView(_ view: Target, context: Context) {}

    static func dismantleNSView(_ view: Target, coordinator: ()) {
        if let monitor = view.monitor { NSEvent.removeMonitor(monitor) }
    }
}

#endif

struct RowCommandVisibility: ViewModifier {
    @Environment(\.rowInteraction) private var interaction
    let commands: Bool
    var active = false
    var hasActions = true

    func body(content: Content) -> some View {
        #if os(macOS)
        let visible = commands == (hasActions && (interaction.hovering || active))
        #else
        let visible = commands == hasActions
        #endif
        content
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .disabled(!visible)
            .accessibilityHidden(!visible)
    }
}
