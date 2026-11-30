import SwiftUI

/// A sheet that shows rather than completes, such as logs or output: its title over one line of subtitle, the content's own controls, then a round close button bound to Escape, all on one row whose corner sits as far from the top as from the side. The content's `tabAccessory` controls are drawn in that row.
public struct ViewerSheet<Content: View>: View {
    @Environment(\.theme) private var theme
    let title: Text
    var subtitle: Text?
    var width: CGFloat?
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    public init(title: Text, subtitle: Text? = nil, width: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.width = width
        self.content = content()
    }

    public init(title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, width: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: Text(title), subtitle: subtitle.map { Text($0) }, width: width, content: content)
    }

    /// A viewer named by data, such as a file's name, shown as is.
    @_disfavoredOverload
    public init(title: String, subtitle: String? = nil, width: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: Text(title), subtitle: subtitle.map { Text($0) }, width: width, content: content)
    }

    public var body: some View {
        let length = theme.density.length
        VStack(alignment: .leading, spacing: length(Metrics.space16)) {
            HStack(spacing: length(Metrics.space8)) {
                VStack(alignment: .leading, spacing: length(Metrics.space1)) {
                    title
                        .foregroundStyle(theme.palette.ink)
                        .font(theme.type.sectionFont)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let subtitle {
                        subtitle
                            .textRole(.rowMeta)
                            .foregroundStyle(theme.palette.secondaryInk)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: length(Metrics.space12))
                Button(String(localized: "Close", bundle: .module), systemImage: "xmark") { dismiss() }
                    .buttonStyle(.circle)
                    .keyboardShortcut(.cancelAction)
                    .help(String(localized: "Close", bundle: .module))
            }
            .frame(height: length(Metrics.control))
            .padding(.horizontal, length(Metrics.pageInset))
            .padding(.top, length(Metrics.pageInset))
            content
                .defaultTextRole(.body, theme: theme)
                .environment(\.hostsTabAccessory, true)
                .environment(\.inGroupedList, false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlayPreferenceValue(TabAccessoryKey.self, alignment: .topTrailing) { accessory in
            if let accessory {
                HStack(spacing: length(Metrics.space8)) { accessory.view }
                    .buttonStyle(.circle)
                    .frame(height: length(Metrics.control))
                    .padding(.top, length(Metrics.pageInset))
                    .padding(.trailing, length(Metrics.pageInset) + length(Metrics.control) + length(Metrics.space8))
            }
        }
        .background(theme.palette.sheet)
        .frame(minWidth: width ?? 720, idealWidth: width ?? 900, maxWidth: width, minHeight: 460, idealHeight: 620)
    }
}
