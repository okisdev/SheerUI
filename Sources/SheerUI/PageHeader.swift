import SwiftUI

/// The first line of a page, written into the sheet rather than drawn as a bar: the page's name, or its views as capsule tabs when it has several, or the path to an opened row whose first step leads back and whose last carries the row's artwork; then its count, its commands as round glyphs and its search. Its empty space drags the window.
public struct PageHeader<Trailing: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.onFloatingBar) private var onFloatingBar
    let title: Text
    var subject: Text?
    var artwork: Artwork?
    var meta: Text?
    var back: (() -> Void)?
    @ViewBuilder let trailing: Trailing
    @Environment(\.pageAccessory) private var accessory
    @Environment(\.detailInWindow) private var inWindow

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
        let length = theme.density.length
        HStack(spacing: length(Metrics.space14)) {
            location
                .foregroundStyle(theme.palette.ink)
            Spacer(minLength: length(Metrics.space12))
            HStack(spacing: length(Metrics.space8)) { trailing }
                .buttonStyle(.circle)
        }
        .frame(height: length(Metrics.headerHeight))
        .padding(.leading, inWindow ? Metrics.windowHeaderInset : length(Metrics.pageInset))
        .padding(.trailing, length(Metrics.pageInset))
        .padding(.top, length(inWindow ? Metrics.space7 : onFloatingBar ? Metrics.barPadding : Metrics.pageTop))
        .background { WindowDragArea() }
    }

    @ViewBuilder private var location: some View {
        if let subject, !inWindow {
            HStack(spacing: theme.density.length(Metrics.space8)) {
                Button(action: { back?() }) {
                    title.foregroundStyle(theme.palette.secondaryInk)
                }
                .buttonStyle(.plain)
                .help(Text("Back to \(title)", bundle: .module))
                Text(verbatim: "/").foregroundStyle(theme.palette.tertiaryInk)
                if let artwork { ArtworkView(artwork, size: Metrics.headerArtwork) }
                subject
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .textRole(.pageTitle)
        } else if let subject {
            HStack(spacing: theme.density.length(Metrics.space8)) {
                if let artwork { ArtworkView(artwork, size: Metrics.headerArtwork) }
                subject
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .textRole(.pageTitle)
        } else {
            HStack(alignment: .center, spacing: theme.density.length(Metrics.space10)) {
                if let accessory {
                    accessory
                } else {
                    title
                        .textRole(.pageTitle)
                        .accessibilityAddTraits(.isHeader)
                }
                if let meta {
                    meta
                        .textRole(.body)
                        .foregroundStyle(theme.palette.secondaryInk)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .lineLimit(1)
        }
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
