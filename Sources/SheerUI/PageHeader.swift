import SwiftUI

struct DrillHeader {
    let title: Text
    let subject: Text
    let artwork: Artwork?
    let environment: EnvironmentValues
    var id: AnyHashable? { environment.drillID }
    let back: (() -> Void)?
    let trailing: AnyView
}

struct DrillHeaderKey: PreferenceKey {
    static var defaultValue: DrillHeader? { nil }
    static func reduce(value: inout DrillHeader?, nextValue: () -> DrillHeader?) { value = value ?? nextValue() }
}

/// The first line of a page, written into the sheet rather than drawn as a bar: the page's name, or its views as capsule tabs when it has several, or the path to an opened row whose first step leads back and whose last carries the row's artwork; then its count, its commands as round glyphs and its search. Its empty space drags the window.
public struct PageHeader<Trailing: View>: View {
    @Environment(\.theme) private var theme
    let title: Text
    var subject: Text?
    var artwork: Artwork?
    var meta: Text?
    var back: (() -> Void)?
    @ViewBuilder let trailing: Trailing
    @Environment(\.pageAccessory) private var accessory
    @Environment(\.detailInWindow) private var inWindow

    @Environment(\.collectsDrillHeader) private var collectsHeader
    @Environment(\.self) private var environment

    public init(title: Text, subject: Text? = nil, artwork: Artwork? = nil, meta: Text? = nil, back: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing)
    {
        self.title = title
        self.subject = subject
        self.artwork = artwork
        self.meta = meta
        self.back = back
        self.trailing = trailing()
    }

    public init(
        title: LocalizedStringKey, subject: Text? = nil, artwork: Artwork? = nil, meta: Text? = nil, back: (() -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(title: Text(title), subject: subject, artwork: artwork, meta: meta, back: back, trailing: trailing)
    }

    public var body: some View {
        if collectsHeader, let subject, !inWindow, environment.isEnabled {
            Color.clear
                .frame(height: theme.density.pageHeaderExtent)
                .allowsHitTesting(false)
                .preference(
                    key: DrillHeaderKey.self,
                    value: DrillHeader(
                        title: title, subject: subject, artwork: artwork, environment: environment, back: back,
                        trailing: AnyView(HStack(spacing: theme.density.length(Metrics.space8)) { trailing })))
        } else {
            bar.transformEnvironment(\.drillID) { if collectsHeader { $0 = nil } }
        }
    }

    private var bar: some View {
        let length = theme.density.length
        return HStack(spacing: length(Metrics.space14)) {
            location
                .geometryGroup()
                .foregroundStyle(theme.palette.ink)
            Spacer(minLength: length(Metrics.space12))
            HStack(spacing: length(Metrics.space8)) { trailing }
                .buttonStyle(.circle)
        }
        .frame(height: length(Metrics.headerHeight))
        .padding(.leading, inWindow ? Metrics.windowHeaderInset : length(Metrics.pageInset))
        .padding(.trailing, length(Metrics.pageInset))
        .padding(.top, length(Metrics.pageTop))
        .background(alignment: .top) { if !inWindow { ground } }
        #if os(macOS)
        .background { WindowDragArea() }
        #endif
    }

    /// The sheet behind the header, fading out across the room under it, so content scrolling up passes under the header instead
    /// of through its title on every visit to the page, while content at rest starts below the fade and stays clear.
    private var ground: some View {
        let length = theme.density.length
        return VStack(spacing: 0) {
            theme.palette.sheet.frame(height: theme.density.pageHeaderExtent)
            LinearGradient(colors: [theme.palette.sheet, theme.palette.sheet.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: length(Metrics.barPadding))
        }
        .frame(height: theme.density.pageHeaderExtent, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var location: some View {
        HStack(spacing: theme.density.length(subject == nil ? Metrics.space10 : Metrics.space8)) {
            if subject == nil, let accessory {
                accessory
            } else if subject == nil || !inWindow {
                title
                    .fontWeight(subject == nil ? theme.type.pageTitle.weight : .regular)
                    .foregroundStyle(subject == nil ? theme.palette.ink : theme.palette.secondaryInk)
                    .contentTransition(environment.accessibilityReduceMotion ? .opacity : .interpolate)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHidden(subject != nil)
                    .overlay {
                        if subject != nil {
                            Button(action: { back?() }) { Color.clear.contentShape(.rect) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(title)
                                .help(Text("Back to \(title)", bundle: .module))
                        }
                    }
            }
            if let subject {
                if !inWindow { Text(verbatim: "/").foregroundStyle(theme.palette.tertiaryInk) }
                if let artwork {
                    ArtworkView(artwork, size: Metrics.headerArtwork)
                        .drillElement(.artwork)
                }
                subject
                    .truncationMode(.middle)
                    .drillElement(.title)
            } else if let meta {
                meta
                    .textRole(.body)
                    .foregroundStyle(theme.palette.secondaryInk)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .textRole(.pageTitle)
        .lineLimit(1)
    }
}

extension PageHeader where Trailing == EmptyView {
    public init(title: Text, subject: Text? = nil, artwork: Artwork? = nil, meta: Text? = nil, back: (() -> Void)? = nil) {
        self.init(title: title, subject: subject, artwork: artwork, meta: meta, back: back) { EmptyView() }
    }

    public init(title: LocalizedStringKey, subject: Text? = nil, artwork: Artwork? = nil, meta: Text? = nil, back: (() -> Void)? = nil) {
        self.init(title: Text(title), subject: subject, artwork: artwork, meta: meta, back: back) { EmptyView() }
    }
}
