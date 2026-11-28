import SwiftUI

public enum DrillElement: Hashable {
    case artwork, title
}

extension View {
    public func matchedLabel(id: some Hashable, in namespace: Namespace.ID, isSource: Bool = true) -> some View {
        modifier(MatchedLabel(id: id, namespace: namespace, isSource: isSource))
    }

    public func drillID(_ id: some Hashable) -> some View {
        environment(\.drillID, AnyHashable(id))
    }

    public func drillElement(_ element: DrillElement) -> some View {
        modifier(DrillMatch(element: element))
    }
}

extension EnvironmentValues {
    @Entry var drillID: AnyHashable?
    @Entry var drillNamespace: Namespace.ID?
    @Entry var drillSourceSide: DrillSide?
    @Entry var collectsDrillHeader = false

    var drillMotion: DrillMotion {
        DrillMotion(fold: theme.motion.fold, density: theme.density, reduced: accessibilityReduceMotion)
    }
}

struct DrillMotion {
    let fold: Double
    let density: Theme.Density
    let reduced: Bool

    var matchesGeometry: Bool { !reduced && fold > 0 }
    var fade: Animation? { fold > 0 ? .easeOut(duration: fold * 0.8) : nil }
    var push: Animation? { matchesGeometry ? .spring(response: fold * 1.6, dampingFraction: 1) : fade }
    var rowOffset: CGFloat { matchesGeometry ? -density.length(Metrics.space12) : 0 }
    var detailOffset: CGFloat { matchesGeometry ? density.length(Metrics.space18) : 0 }
    var tabOffset: CGFloat { matchesGeometry ? -density.length(Metrics.space6) : 0 }
}

struct DrillTarget {
    let id: AnyHashable

    init?(id: AnyHashable?, artwork: Artwork?) {
        guard let id else { return nil }
        self.id = id
    }
}

private struct DrillMatch: ViewModifier {
    struct Key: Hashable {
        let id: AnyHashable
        let element: DrillElement
    }

    let element: DrillElement
    @Environment(\.drillID) private var id
    @Environment(\.drillNamespace) private var namespace
    @Environment(\.drillSourceSide) private var side

    @ViewBuilder func body(content: Content) -> some View {
        if let id, let namespace {
            content.modifier(
                MatchedLabel(
                    id: Key(id: id, element: element), namespace: namespace, isSource: side?.isSource ?? true,
                    scalesArtwork: element == .artwork))
        } else {
            content
        }
    }
}

struct MatchedLabel<ID: Hashable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID
    let isSource: Bool
    var scalesArtwork = false
    @Environment(\.layoutDirection) private var direction
    @Namespace private var artworkFrame

    func body(content: Content) -> some View {
        let anchor: UnitPoint = direction == .leftToRight ? .leading : .trailing
        Group {
            if scalesArtwork {
                let space = artworkFrame
                content.fixedSize()
                    .visualEffect { picture, geometry in
                        let size = geometry.bounds(of: .named(space))?.size ?? geometry.size
                        let scale =
                            geometry.size.width > 0 && geometry.size.height > 0 ? min(size.width / geometry.size.width, size.height / geometry.size.height) : 1
                        return picture.scaleEffect(scale)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .coordinateSpace(name: space)
                    .matchedGeometryEffect(id: id, in: namespace, properties: .frame, anchor: anchor, isSource: false)
                    .fixedSize()
            } else {
                ViewThatFits(in: .horizontal) {
                    content.fixedSize()
                    content.fixedSize(horizontal: false, vertical: true)
                }
                .matchedGeometryEffect(id: id, in: namespace, properties: .position, anchor: anchor, isSource: false)
            }
        }
        .background {
            if isSource {
                Color.clear.matchedGeometryEffect(id: id, in: namespace, properties: .position, anchor: anchor)
            }
        }
        .transition(.opacity)
    }
}

struct DrillScope<Value: Equatable>: ViewModifier {
    let value: Value
    let showsDetail: Bool
    @Namespace private var namespace
    @Environment(\.drillMotion) private var motion

    func body(content: Content) -> some View {
        content
            .environment(\.drillNamespace, motion.matchesGeometry ? namespace : nil)
            .environment(\.drillID, nil)
            .environment(\.drillSourceSide, nil)
            .environment(\.collectsDrillHeader, false)
            .animation(motion.push, value: value)
            .transformPreference(PageShowsDetail.self) { $0 = $0 || showsDetail }
    }
}

private struct DrillViewport: Shape {
    var coverage: CGFloat
    var animatableData: CGFloat {
        get { coverage }
        set { coverage = newValue }
    }

    func path(in rect: CGRect) -> Path { coverage >= 1 ? Path() : Path(rect) }
}

struct DrillStack<Root: View, Detail: View>: View {
    let showsDetail: Bool
    let back: () -> Void
    var target: DrillTarget?
    @ViewBuilder let root: Root
    @ViewBuilder let detail: Detail
    @Environment(\.drillMotion) private var motion

    var body: some View {
        ZStack(alignment: .top) {
            if showsDetail {
                detail
                    .environment(\.drillSourceSide, .detail(shown: showsDetail))
                    .id(target?.id)
                    .onExitCommand(perform: back)
                    .background {
                        Button(String(localized: "Back", bundle: .module), action: back)
                            .keyboardShortcut("[")
                            .opacity(0)
                            .accessibilityHidden(true)
                    }
                    .transition(DrillPush(offset: motion.detailOffset, fade: motion.fade))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            root
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .environment(\.drillSourceSide, .root(showsDetail: showsDetail))
                .offset(x: showsDetail ? motion.rowOffset : 0)
                .opacity(showsDetail ? 0 : 1)
                .clipShape(DrillViewport(coverage: showsDetail ? 1 : 0))
                .disabled(showsDetail)
                .allowsHitTesting(!showsDetail)
                .accessibilityHidden(showsDetail)
                .transformPreference(PageCommandsKey.self) { if showsDetail { $0 = nil } }
        }
    }
}

/// Exactly one side of a drill supplies each label's position, decided by the state rather than by which views are still on screen, because the outgoing side stays mounted during its removal transition.
enum DrillSide {
    case root(showsDetail: Bool)
    case detail(shown: Bool)

    var isSource: Bool {
        switch self {
        case .root(let showsDetail): !showsDetail
        case .detail(let shown): shown
        }
    }
}

struct DrillPush: Transition {
    let offset: CGFloat
    let fade: Animation?

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .animation(fade) { $0.opacity(phase.isIdentity ? 1 : 0) }
            .offset(x: phase.isIdentity ? 0 : offset)
    }
}
