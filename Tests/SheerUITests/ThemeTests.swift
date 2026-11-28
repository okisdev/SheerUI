import SwiftUI
import Testing

@testable import SheerUI

struct ThemeTests {
    @Test func densityRoundsStandardLengths() {
        #expect(Theme.Density.compact.length(Metrics.control) == 26)
        #expect(Theme.Density.regular.length(Metrics.control) == 30)
        #expect(Theme.Density.comfortable.length(Metrics.control) == 35)
        #expect(Theme.Density.regular.length(1.5) == 2)
    }

    @Test func kindWrapsInBothDirections() {
        var palette = Theme.Palette()
        palette.kinds = [.red, .mint, .pink]
        #expect(palette.kind(4) == .mint)
        #expect(palette.kind(-1) == .pink)
        #expect(palette.kind(-3) == .red)
        #expect(palette.kind(.min) == .mint)
        palette.kinds = []
        #expect(palette.kind(0) == palette.ink)
    }

    @Test func typeScaleResolvesSystemAndCustomFamilies() {
        var scale = Theme.TypeScale()
        let role = Theme.TypeScale.Role(size: 19, weight: .bold, relativeTo: .headline)
        #expect(scale.font(role) == .system(size: 19, weight: .bold))
        #expect(scale.font(Theme.TypeScale.Role(size: 13, weight: .bold, relativeTo: .headline)) == .system(.headline).weight(.bold))
        scale.family = "Georgia"
        #expect(scale.font(role) == .custom("Georgia", size: 19, relativeTo: .headline).weight(.bold))
    }

    @MainActor @Test(arguments: Theme.Density.allCases)
    func rootDensityReachesRowsAndButtons(density: Theme.Density) throws {
        var theme = Theme.standard
        theme.density = density
        let row = ListRow(title: "Row", meta: "") { EmptyView() }
        let button = Button("Continue") {}.buttonStyle(CapsuleButtonStyle())
        let rowImage = try #require(ImageRenderer(content: row.frame(width: 200).theme(theme)).nsImage)
        let buttonImage = try #require(ImageRenderer(content: button.theme { $0.density = density }).nsImage)
        #expect(rowImage.size.height == density.length(Metrics.listRowHeight))
        #expect(buttonImage.size.height == density.length(Metrics.control))
    }

    @MainActor @Test func componentsDrawWithInheritedPalette() throws {
        var theme = Theme.standard
        theme.palette.control = .red
        theme.palette.selected = .green
        theme.palette.kinds = [.pink, .purple]
        let row = ListRow(selected: true) { Color.clear.frame(width: 20, height: 8) }
        let button = Button {
        } label: {
            Color.clear.frame(width: 20, height: 8)
        }
        #expect(try center(row.theme(theme)) == center(Color.green))
        #expect(try center(button.buttonStyle(.capsule).theme(theme)) == center(Color.red))
        #expect(try center(Rectangle().fill(ChartPalette.color(-1)).theme(theme)) == center(Color.purple))
        let prominent = button.buttonStyle(.prominentCapsule).tint(.pink)
        #expect(try center(prominent.theme(theme)) == center(Color.pink))
        theme.palette.accent = .purple
        #expect(try center(prominent.theme(theme)) == center(Color.purple))
    }

    @MainActor private func center(_ view: some View) throws -> NSColor {
        let image = try #require(ImageRenderer(content: view.frame(width: 100, height: 60)).cgImage)
        return try #require(NSBitmapImageRep(cgImage: image).colorAt(x: image.width / 2, y: image.height / 2))
    }
}
