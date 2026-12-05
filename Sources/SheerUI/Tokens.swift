import AppKit
import SwiftUI

/// Every fixed length the app draws with.
public enum Metrics {
    static let space1: CGFloat = 1
    static let space2: CGFloat = 2
    static let space3: CGFloat = 3
    static let space4: CGFloat = 4
    static let space5: CGFloat = 5
    static let space6: CGFloat = 6
    static let space7: CGFloat = 7
    static let space8: CGFloat = 8
    static let space10: CGFloat = 10
    static let space12: CGFloat = 12
    static let space14: CGFloat = 14
    static let space16: CGFloat = 16
    static let space18: CGFloat = 18
    static let space20: CGFloat = 20
    static let space24: CGFloat = 24
    static let space28: CGFloat = 28
    static let space40: CGFloat = 40
    static let windowHeaderInset: CGFloat = 84
    static let gaugeWidth: CGFloat = 8
    static let gaugeHeight: CGFloat = 17
    static let batteryWidth: CGFloat = 24
    static let batteryHeight: CGFloat = 12
    static let menuColumnWidth: CGFloat = 64
    public static let menuPanelWidth: CGFloat = 300
    static let menuTableRowHeight: CGFloat = 22
    static let smallGlyph: CGFloat = 9
    static let disclosureGlyph: CGFloat = 10
    static let smallMark: CGFloat = 11
    static let stateMark: CGFloat = 13
    static let emptyGlyph: CGFloat = 38
    static let fileRowHeight: CGFloat = 38
    static let formRowHeight: CGFloat = 42
    static let sidebarLargeRow: CGFloat = 38
    static let placeholderLabelWidth: CGFloat = 90
    static let placeholderLabelHeight: CGFloat = 11
    static let stateDot: CGFloat = 9
    public static let stepMark: CGFloat = 14
    static let settingsIcon: CGFloat = 22
    static let menuBarArtwork: CGFloat = 18
    public static let searchWidth: CGFloat = 220
    static let narrowSearchWidth: CGFloat = 180
    static let meterWidth: CGFloat = 80
    static let menuMeterWidth: CGFloat = 72
    static let ringSize: CGFloat = 40
    static let figureWidth: CGFloat = 150
    static let titlebarHeight = sidebarTop - space6

    public static let cardRadius: CGFloat = 16
    public static let cardInset: CGFloat = 12
    public static let pagePadding: CGFloat = 24
    public static let sectionSpacing: CGFloat = 20
    public static let rowHeight: CGFloat = 36
    public static let columnWidth: CGFloat = 640
    public static let editorHeight: CGFloat = 160

    public static let sidebarWidth: CGFloat = 220
    public static let sidebarRowHeight: CGFloat = 32
    public static let sidebarTop: CGFloat = 52
    public static let sheetInset: CGFloat = 8
    public static let sheetRadius: CGFloat = 14
    public static let pageInset: CGFloat = 28
    /// A header's top padding, set so the title's letters start as far from the top edge as the page's content does from the side.
    public static let pageTop: CGFloat = pageInset - (headerHeight - titleCapHeight) / 2
    /// The height of a page title's capitals, which the eye takes for the top of the title.
    static let titleCapHeight: CGFloat = 16
    public static let headerHeight: CGFloat = 32
    public static let barInset: CGFloat = 16
    static let barPadding: CGFloat = barInset - (headerHeight - control) / 2
    public static let listRowHeight: CGFloat = 44
    public static let control: CGFloat = 30
    public static let rowControl: CGFloat = 26
    public static let groupRadius: CGFloat = 14
    public static let nestedRowHeight: CGFloat = 36
    public static let disclosureColumn: CGFloat = 14
    public static let rowArtwork: CGFloat = 28
    public static let nestedRowArtwork: CGFloat = 22
    public static let headerArtwork: CGFloat = 26
}

/// The app's grounds: the window behind the sidebar, and the sheet the selected page sits on.
extension ShapeStyle where Self == Color {
    public static var settingsPage: Color { Color(nsColor: .windowBackgroundColor) }
    public static var settingsCard: Color { Color.primary.opacity(0.045) }
    public static var sheet: Color { Color(nsColor: .textBackgroundColor) }
    public static var controlFill: Color { Color.primary.opacity(0.06) }
    public static var hoverFill: Color { Color.primary.opacity(0.045) }
    public static var selectedFill: Color { Color.primary.opacity(0.08) }
    public static var hairline: Color { Color.primary.opacity(0.07) }
    public static var groupFill: Color { Color.primary.opacity(0.035) }
}

/// The text roles the window's chrome and rows use, so every page sets type the same way.
extension Font {
    public static let navigation = Font.body
    public static let pageTitle = Font.title2.weight(.semibold)
    public static let rowTitle = Font.body
    public static let rowMeta = Font.subheadline
    public static let sectionLabel = Font.headline
    /// A figure that answers the page, such as a count or a price, in the design the person chose for numbers.
    public static func figure(design: Font.Design = .default) -> Font { .system(size: 20, weight: .medium, design: design) }
}

extension Theme.Palette {
    var accentStyle: AnyShapeStyle {
        accent.map(AnyShapeStyle.init) ?? AnyShapeStyle(.tint)
    }

    func controlFill(pressed: Bool = false, hovering: Bool) -> Color {
        if pressed { return selected == Theme.standard.palette.selected ? ink.opacity(0.14) : selected }
        if hovering { return hover == Theme.standard.palette.hover ? ink.opacity(0.1) : hover }
        return control
    }

    var shadow: Color { ink == Theme.standard.palette.ink ? .black : ink }

    var material: AnyShapeStyle {
        sheet == Theme.standard.palette.sheet ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(sheet)
    }
}

extension Theme.TypeScale {
    var sectionFont: Font {
        family == nil && sectionLabel == Theme.standard.type.sectionLabel ? .sectionLabel : font(sectionLabel)
    }

    func font(_ role: TextRole, standardStyle: Font.TextStyle? = nil, standardWeight: Font.Weight? = nil) -> Font {
        var resolved = role.role(in: self)
        let standard = role.role(in: Theme.standard.type)
        if let standardWeight, resolved.weight == standard.weight { resolved.weight = standardWeight }
        if let standardStyle, family == nil && resolved.relativeTo == standard.relativeTo {
            resolved.relativeTo = standardStyle
        }
        return font(resolved)
    }

    func fixedFont(_ role: TextRole, size: CGFloat, weight: Font.Weight? = nil, design: Font.Design = .default) -> Font {
        let standard = role.role(in: Theme.standard.type)
        let resolved = role.role(in: self)
        let points = size * resolved.size / standard.size
        let weight = resolved.weight == standard.weight ? weight ?? resolved.weight : resolved.weight
        if let family {
            return .custom(family, size: points, relativeTo: resolved.relativeTo).weight(weight)
        }
        return .system(size: points, weight: weight, design: design)
    }
}

extension Theme.Density {
    var pageHeaderCenter: CGFloat { length(Metrics.pageTop) + length(Metrics.headerHeight) / 2 }
    var pageHeaderExtent: CGFloat { length(Metrics.pageTop) + length(Metrics.headerHeight) }

    func dimension(_ points: CGFloat) -> CGFloat {
        self == .regular ? points : length(points)
    }
}

extension View {
    func defaultTextRole(_ role: TextRole, theme: Theme) -> some View {
        transformEnvironment(\.font) { font in
            let resolved = role.role(in: theme.type)
            if theme.type.family != nil || resolved != role.role(in: Theme.standard.type) {
                font = theme.type.font(resolved)
            }
        }
    }
}
