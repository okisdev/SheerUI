import SwiftUI
import Testing

@testable import SheerUI

struct SidebarTests {
    @Test(arguments: [(1, Font.TextStyle.subheadline, 11.0), (2, .body, 13), (3, .title3, 15)])
    func sidebarFontsFollowSystemIconSize(mode: Int, style: Font.TextStyle, points: CGFloat) {
        #expect(SidebarScale(mode: mode, theme: .standard).font == .system(style).weight(.regular))

        var theme = Theme.standard
        theme.type.family = "Helvetica Neue"
        #expect(SidebarScale(mode: mode, theme: theme).font == .custom("Helvetica Neue", size: points, relativeTo: style).weight(.regular))
    }

    @Test(arguments: [false, true])
    func sidebarHoverKeepsTheSelectionFill(selected: Bool) {
        var palette = Theme.Palette()
        palette.hover = .red
        palette.selected = .green
        palette.control = .blue
        for hovering in [false, true] {
            let row = RowInteraction(hovering: hovering)
            #expect(row.fill(in: palette, selected: selected) == (selected ? palette.selected : .clear))
            #expect(RowInteraction(hovering: hovering, pressed: true).fill(in: palette, selected: selected) == palette.control)
        }
    }

    @Test func firstRowStaysBelowTheWindowControls() {
        let floor = Metrics.sidebarTop - Metrics.titlebarHeight
        #expect(SidebarList<Int, EmptyView>.firstRowTop(headerCenter: 5, rowHeight: 32) == floor)
        #expect(SidebarList<Int, EmptyView>.firstRowTop(headerCenter: 43, rowHeight: 32) == 27)
    }

    @Test func fixedWidthIgnoresDrags() {
        #expect(SidebarWidth.fixed.clamped(400) == Metrics.sidebarWidth)
        #expect(SidebarWidth.fixed(240).clamped(100) == 240)
    }

    @Test(arguments: zip([100.0, 180, 250, 360, 900, .nan, .infinity], [180.0, 180, 250, 360, 360, 220, 220]))
    func resizableWidthStaysInItsRange(drag: Double, expected: Double) {
        let width = Double(SidebarWidth.resizable.clamped(CGFloat(drag)))
        #expect(width == expected)
    }

    @Test func resizableIdealFallsInsideItsRange() {
        #expect(SidebarWidth.resizable(ideal: 500, range: 200...300).ideal == 300)
    }

    @Test(arguments: [
        (2, MoveCommandDirection.up, 2),
        (1, .down, 1),
        (0, .up, 2),
        (0, .down, 1),
        (3, .up, 3),
        (3, .down, 3),
        (1, .left, 1),
        (1, .right, 1)
    ])
    func moveCommandsFollowOrderAndStopAtEnds(selection: Int, direction: MoveCommandDirection, expected: Int) {
        #expect(SidebarList<Int, EmptyView>.step(from: selection, in: [2, 0, 1], direction: direction) == expected)
    }

    @Test(arguments: [MoveCommandDirection.up, .down])
    func emptyOrderKeepsSelection(direction: MoveCommandDirection) {
        #expect(SidebarList<Int, EmptyView>.step(from: 0, in: [], direction: direction) == 0)
    }

    @Test(arguments: [MoveCommandDirection.up, .down])
    func singleItemKeepsSelection(direction: MoveCommandDirection) {
        #expect(SidebarList<Int, EmptyView>.step(from: 0, in: [0], direction: direction) == 0)
    }
}
