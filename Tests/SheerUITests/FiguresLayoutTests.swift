import SwiftUI
import Testing

@testable import SheerUI

struct FiguresLayoutTests {
    @Test func aShortRowSpreadsAcrossTheWidthAndALongOneWraps() {
        #expect(FiguresLayout.columns(count: 4, width: 1240, minimum: 150, spacing: 24) == 4)
        #expect(FiguresLayout.columns(count: 9, width: 1240, minimum: 150, spacing: 24) == 7)
        #expect(FiguresLayout.columns(count: 4, width: 300, minimum: 150, spacing: 24) == 1)
        #expect(FiguresLayout.columns(count: 4, width: 0, minimum: 150, spacing: 24) == 1)
        #expect(FiguresLayout.columns(count: 0, width: 1240, minimum: 150, spacing: 24) == 0)
        #expect(FiguresLayout.columns(count: 4, width: .infinity, minimum: 150, spacing: 24) == 4)
    }

    @Test func changesUseTheToneOfTheirOutcome() {
        let palette = Theme.standard.palette
        for (polarity, increase, decrease) in [
            (Figure.Polarity.higherIsBetter, palette.ok, palette.danger), (.higherIsWorse, palette.danger, palette.ok),
            (.neutral, palette.secondaryInk, palette.secondaryInk)
        ] {
            #expect(polarity.tone(for: 2, in: palette) == increase)
            #expect(polarity.tone(for: -2, in: palette) == decrease)
            #expect(polarity.tone(for: 0, in: palette) == palette.secondaryInk)
        }
    }

    @MainActor @Test(arguments: [CGFloat(160), 400])
    func keyFigurePlacesItsReadingOnOneBaselineAboveTheTrend(width: CGFloat) throws {
        var origins: [CGPoint] = []
        let figure = Figure(label: "Rate", value: Text("42"), denominator: Text("100"), change: 2, polarity: .higherIsBetter, trend: [1, 2])
            .frame(width: width)
            .theme { $0.palette.kinds = [.red] }
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { geometry in
                    let _ =
                        origins = layouts.compactMap { text in
                            guard let line = text.layout.first else { return nil }
                            let origin = geometry[text.origin]
                            return CGPoint(x: origin.x + line.origin.x, y: origin.y + line.origin.y)
                        }
                    Color.clear
                }
            }
        let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: figure).cgImage))
        try #require(origins.count == 5)
        let (label, badge, value, slash, denominator) = (origins[0], origins[1], origins[2], origins[3], origins[4])
        #expect(abs(label.y - badge.y) <= 1)
        #expect(badge.x > width / 2)
        #expect(value.y > label.y)
        #expect(abs(value.y - denominator.y) <= 1)
        #expect(value.x == label.x && value.x < slash.x && slash.x < denominator.x)
        for (x, y) in [(1, bitmap.pixelsHigh - 2), (Int(width) - 2, bitmap.pixelsHigh - 39)] {
            let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
            #expect(color.redComponent > color.greenComponent + 0.5 && color.alphaComponent > 0.3)
        }
    }

    @MainActor @Test func figureSeparatesItsReadingDetailAndTrend() throws {
        let label = Text("Rate")
        let value = Text("42")
        let detail = Text("Average")
        func height(_ view: some View) throws -> CGFloat {
            try #require(ImageRenderer(content: view.frame(width: 200)).nsImage).size.height
        }
        let textHeight = try height(label.textRole(.rowMeta)) + height(value.textRole(.figure))
        let stacked = Figure(label: label, value: value, detail: detail, trend: [1, 2])
        #expect(try height(stacked) == 20 + textHeight + 6 + 4 + height(detail.textRole(.rowMeta)) + 16 + 24)
        let key = Figure(label: label, reading: .init(value: value), change: .nan, polarity: .neutral, trend: [1, 2])
        #expect(try height(key) == textHeight + 6 + 16 + 40)
    }

    @MainActor @Test func sparklineFillsAWideFigure() throws {
        let width = 400
        let figure = Figure(label: "Value", value: Text(verbatim: "42"), trend: [1, 2, 3])
            .frame(width: CGFloat(width))
            .theme { $0.palette.kinds = [.red] }
        let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: figure).cgImage))
        #expect(
            (0..<bitmap.pixelsHigh).contains { y in
                guard let color = bitmap.colorAt(x: width - 16, y: y)?.usingColorSpace(.deviceRGB) else { return false }
                return color.redComponent > color.greenComponent + 0.5 && color.alphaComponent > 0.5
            })
    }
}

struct OtherSlotTests {
    @MainActor @Test func theOtherSlotDrawsInTranslucentInkNotAKind() throws {
        let swatch = Rectangle().fill(ChartPalette.color(ChartPalette.otherSlot)).frame(width: 4, height: 4)
            .theme { $0.palette.kinds = [.red] }
        let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: swatch).cgImage))
        let color = try #require(bitmap.colorAt(x: 2, y: 2)?.usingColorSpace(.deviceRGB))
        #expect(abs(color.alphaComponent - 0.3) < 0.05)
        #expect(abs(color.redComponent - color.greenComponent) < 0.05)
    }
}
