#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Observation
import SwiftUI

/// A short confirmation for an action whose result does not show where the person is, such as a copy or an export.
public struct Toast: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let title: String
    public let systemImage: String
}

/// The toast on screen, shared by every window; the key window draws it.
@MainActor @Observable
public final class Toasts {
    public static let shared = Toasts()
    public private(set) var current: Toast?
    private var dismissal: Task<Void, Never>?

    public func show(_ title: String, systemImage: String = "checkmark.circle.fill") {
        let toast = Toast(title: title, systemImage: systemImage)
        current = toast
        dismissal?.cancel()
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled, self?.current?.id == toast.id else { return }
            self?.current = nil
        }
    }
}

/// Copies text and says so with a toast.
public enum Clipboard {
    @MainActor public static func copy(_ text: String, toast title: String? = nil) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
        Toasts.shared.show(title ?? String(localized: "Copied", bundle: .module), systemImage: "doc.on.doc.fill")
    }
}

public enum ToastPlacement: String, Sendable, CaseIterable {
    case top, bottom, topLeading, topTrailing, bottomLeading, bottomTrailing

    var alignment: Alignment {
        switch self {
        case .top: .top
        case .bottom: .bottom
        case .topLeading: .topLeading
        case .topTrailing: .topTrailing
        case .bottomLeading: .bottomLeading
        case .bottomTrailing: .bottomTrailing
        }
    }

    var edge: Edge { alignment.vertical == .top ? .top : .bottom }
}

extension View {
    /// Draws the shared toast in the key window.
    public func toastHost(placement: ToastPlacement = .bottom) -> some View {
        overlay(alignment: placement.alignment) { ToastHost(placement: placement) }
    }
}

private struct ToastHost: View {
    let placement: ToastPlacement
    @Environment(\.theme) var theme
    #if os(macOS)
    @Environment(\.controlActiveState) private var activeState
    private var isActive: Bool { activeState == .key }
    private var topInset: CGFloat { Metrics.titlebarHeight }
    #else
    @Environment(\.scenePhase) private var scenePhase
    private var isActive: Bool { scenePhase == .active }
    private var topInset: CGFloat { 0 }
    #endif
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var toasts = Toasts.shared

    var body: some View {
        let length = theme.density.length
        ZStack {
            if isActive, let toast = toasts.current {
                HStack(spacing: length(Metrics.space8)) {
                    Image(systemName: toast.systemImage)
                        .foregroundStyle(theme.palette.secondaryInk)
                    Text(toast.title)
                        .foregroundStyle(theme.palette.ink)
                        .font(theme.type.font(.body, standardStyle: .callout, standardWeight: .medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, length(Metrics.space16))
                .frame(height: length(Metrics.nestedRowHeight))
                .floatingSurface(Capsule(), shadow: 16)
                .id(toast.id)
                .transition(reduceMotion ? .opacity : .move(edge: placement.edge).combined(with: .opacity))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
                .onAppear { AccessibilityNotification.Announcement(toast.title).post() }
            }
        }
        .padding(.horizontal, placement.alignment.horizontal == .center ? 0 : length(Metrics.space28))
        .padding(placement.edge == .top ? .top : .bottom, length(Metrics.space28) + (placement.edge == .top ? topInset : 0))
        .animation(
            reduceMotion ? .easeOut(duration: theme.motion.hover * (5 / 6)) : .spring(duration: theme.motion.fold * 1.5, bounce: 0), value: toasts.current
        )
        .allowsHitTesting(false)
    }
}
