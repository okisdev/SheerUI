import AppKit
import SwiftUI
import Testing

@testable import SheerUI

@MainActor
struct ListsTests {
    private struct Item: Identifiable {
        let id: Int
    }

    @Test(arguments: [
        (2 as Int?, MoveCommandDirection.down, 9),
        (9, .up, 2),
        (4, .up, 4),
        (1, .down, 1),
        (nil, .down, 4),
        (nil, .up, 1),
        (8, .down, 4),
        (8, .up, 1)
    ])
    func listSelectionFollowsVisibleGroups(selection: Int?, direction: MoveCommandDirection, expected: Int) {
        let groups = [[4, 2], [], [9, 1]]
        #expect(steppedSelection(from: selection, in: groups.flatMap { $0 }, direction: direction) == expected)
    }

    @Test(arguments: [Int?.none, 8], [MoveCommandDirection.up, .down])
    func emptyListHasNoSelection(selection: Int?, direction: MoveCommandDirection) {
        #expect(steppedSelection(from: selection, in: [], direction: direction) == nil)
    }

    @Test func groupsAcceptStringVariables() throws {
        let title = String("Section".prefix(7))
        let items = [Item(id: 1), Item(id: 2)]
        let group = ListGroup(title, count: 2) { Text(verbatim: "Row") }
        let trailing = ListGroup(title: title, count: 2, trailing: { Text(verbatim: "Command") }) { Text(verbatim: "Row") }
        let data = ListGroup(title, items) { Text($0.id, format: .number) }
        let dataTrailing = ListGroup(title, items, trailing: { Text(verbatim: "Command") }) { Text($0.id, format: .number) }

        #expect(group.title == Text(verbatim: title))
        #expect(trailing.title == Text(verbatim: title))
        #expect(data.title == Text(verbatim: title))
        #expect(dataTrailing.title == Text(verbatim: title))
        #expect(group.count == 2 && trailing.count == 2 && data.count == 2 && dataTrailing.count == 2)
        _ = try size(group)
        _ = try size(trailing)
        _ = try size(data)
        _ = try size(dataTrailing)
    }

    @Test(arguments: [String?.none, "Section"])
    func groupsAcceptOptionalStringTitles(title: String?) throws {
        let items = [Item(id: 1), Item(id: 2)]
        let group = ListGroup(title) { Text(verbatim: "Row") }
        let trailing = ListGroup(title: title, trailing: { Text(verbatim: "Command") }) { Text(verbatim: "Row") }
        let data = ListGroup(title, items) { Text($0.id, format: .number) }
        let dataTrailing = ListGroup(title, items, trailing: { Text(verbatim: "Command") }) { Text($0.id, format: .number) }
        let expected = title.map { Text(verbatim: $0) }

        #expect(group.title == expected)
        #expect(trailing.title == expected)
        #expect(data.title == expected)
        #expect(dataTrailing.title == expected)
        _ = try size(group)
        _ = try size(trailing)
        _ = try size(data)
        _ = try size(dataTrailing)
    }

    @Test(arguments: [false, true])
    func groupsAcceptConditionalTitles(flag: Bool) throws {
        let group = ListGroup(flag ? "A" : nil) { Text(verbatim: "Row") }
        #expect(group.title == (flag ? Text(verbatim: "A") : nil))
        _ = try size(group)
    }

    @Test func groupsLocalizeLiteralTitles() throws {
        let items = [Item(id: 1)]
        let group = ListGroup("Section") { Text(verbatim: "Row") }
        let trailing = ListGroup(title: "Section", trailing: { Text(verbatim: "Command") }) { Text(verbatim: "Row") }
        let data = ListGroup("Section", items) { Text($0.id, format: .number) }
        let dataTrailing = ListGroup("Section", items, trailing: { Text(verbatim: "Command") }) { Text($0.id, format: .number) }

        #expect(group.title == Text("Section"))
        #expect(trailing.title == Text("Section"))
        #expect(data.title == Text("Section"))
        #expect(dataTrailing.title == Text("Section"))
        _ = try size(group)
        _ = try size(trailing)
        _ = try size(data)
        _ = try size(dataTrailing)

        let key: LocalizedStringKey = "Section"
        _ = try size(ListGroup(key) { Text(verbatim: "Row") })
    }

    @Test func groupsPreserveCallerText() throws {
        let title = Text("Section", tableName: "Sections", bundle: .main).italic()
        let items = [Item(id: 1)]
        let group = ListGroup(title) { Text(verbatim: "Row") }
        let trailing = ListGroup(title: title, trailing: { Text(verbatim: "Command") }) { Text(verbatim: "Row") }
        let data = ListGroup(title, items) { Text($0.id, format: .number) }
        let dataTrailing = ListGroup(title, items, trailing: { Text(verbatim: "Command") }) { Text($0.id, format: .number) }

        #expect(group.title == title)
        #expect(trailing.title == title)
        #expect(data.title == title)
        #expect(dataTrailing.title == title)
        _ = try size(group)
        _ = try size(trailing)
        _ = try size(data)
        _ = try size(dataTrailing)
    }

    @Test func untitledGroupsOmitTheHeaderAndCommand() throws {
        let items = [Item(id: 1)]
        let group = ListGroup(nil, count: 2) { Color.clear.frame(height: 20) }
        let trailing = ListGroup(title: nil, count: 2, trailing: { Color.red.frame(height: 100) }) { Color.clear.frame(height: 20) }
        let data = ListGroup(nil, items) { _ in Color.clear.frame(height: 20) }
        let dataTrailing = ListGroup(nil, items, trailing: { Color.red.frame(height: 100) }) { _ in Color.clear.frame(height: 20) }

        #expect(try size(group).height == 24)
        #expect(try size(trailing).height == 24)
        #expect(try size(data).height == 24)
        #expect(try size(dataTrailing).height == 24)
        #expect(try size(ListGroup { Color.clear.frame(height: 20) }).height == 24)
        #expect(try size(ListGroup(trailing: { Color.red.frame(height: 100) }) { Color.clear.frame(height: 20) }).height == 24)
    }

    @Test func emptyDataGroupsKeepAZeroCount() throws {
        let items: [Item] = []
        let group = ListGroup("Section", items) { Text($0.id, format: .number) }
        #expect(group.count == 0)
        _ = try size(group)
    }

    @Test(arguments: [Theme.GroupSurface.card, .plain], [false, true])
    func groupSurfacePartsEagerAndLazyRows(surface: Theme.GroupSurface, lazy: Bool) throws {
        #expect(Theme.standard.groups == .card)
        var theme = Theme.standard
        theme.groups = surface
        theme.palette.group = .red
        theme.palette.hairline = .blue
        let content = Group {
            if lazy {
                ListGroup(nil, [Item(id: 0), Item(id: 1)]) { _ in Color.clear.frame(height: 10) }
            } else {
                ListGroup {
                    Color.clear.frame(height: 10)
                    Color.clear.frame(height: 10)
                }
            }
        }
        let image = try #require(ImageRenderer(content: content.frame(width: 100).theme(theme)).cgImage)
        let pixels = NSBitmapImageRep(cgImage: image)
        let fill = try #require(pixels.colorAt(x: 50, y: 5)?.usingColorSpace(.sRGB))
        let divider = try #require(pixels.colorAt(x: 50, y: image.height / 2)?.usingColorSpace(.sRGB))
        switch surface {
        case .card:
            #expect(image.height == 25)
            #expect(fill.redComponent > 0.9)
            #expect(divider.blueComponent > 0.9)
        case .plain:
            #expect(image.height == 22)
            #expect(fill.alphaComponent == 0)
            #expect(divider.alphaComponent == 0)
        }
    }

    @Test func originalRowInitializersDefaultToItem() {
        typealias Row = ListRow<Text, EmptyView>
        let standard = Row.init(dot:artwork:title:meta:metaIsError:truncation:selected:open:trailing:)
        let standardActions = Row.init(dot:artwork:title:meta:metaIsError:truncation:selected:open:trailing:actions:)
        let custom = Row.init(selected:open:content:)
        let customActions = Row.init(selected:open:content:actions:)
        let label = { Text(verbatim: "Value") }
        #expect(standard(nil, nil, "Row", "", false, .tail, false, nil, label).role == .item)
        #expect(standardActions(nil, nil, "Row", "", false, .tail, false, nil, label, EmptyView.init).role == .item)
        #expect(custom(false, nil, label).role == .item)
        #expect(customActions(false, nil, label, EmptyView.init).role == .item)
        #expect(Row(content: label).role == .item)
    }

    @Test(arguments: [false, true], [false, true])
    func rolesResolvePointerFeedback(hovering: Bool, pressed: Bool) {
        let pointer = RowInteraction(hovering: hovering, pressed: pressed)
        let palette = Theme.standard.palette
        let feedback = pressed ? palette.rowPressed : hovering ? palette.rowHover : Color.clear
        #expect(ListRowRole.item.fill(for: pointer, selected: false, in: palette) == feedback)
        #expect(ListRowRole.item.fill(for: pointer, selected: true, in: palette) == palette.selected)
        for selected in [false, true] {
            #expect(ListRowRole.button.fill(for: pointer, selected: selected, in: palette) == feedback)
            #expect(ListRowRole.static.fill(for: pointer, selected: selected, in: palette) == .clear)
        }
    }

    @Test(arguments: [ListRowRole.item, .button, .static])
    func rowIsOutsideTheKeyboardFocusLoop(role: ListRowRole) {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 80), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        defer { window.close() }
        let host = NSHostingView(rootView: ListRow(role: role, selected: true, open: {}) { Text(verbatim: "Row") })
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        window.recalculateKeyViewLoop()
        #expect(host.nextValidKeyView == nil)
    }

    @Test(arguments: Theme.Density.allCases)
    func plainRowWashExtendsEightPointsPastTheContent(density: Theme.Density) throws {
        let row = ListRow(selected: true) { Color.red.frame(height: 8) }
            .frame(width: 100)
            .padding(.horizontal, 16)
            .theme {
                $0.groups = .plain
                $0.density = density
                $0.palette.selected = .green
            }
        let image = try #require(ImageRenderer(content: row).cgImage)
        let pixels = NSBitmapImageRep(cgImage: image)
        for distance in [7, 8, 15, 16] {
            for x in [distance, image.width - 1 - distance] {
                let color = try #require(pixels.colorAt(x: x, y: image.height / 2)?.usingColorSpace(.sRGB))
                switch distance {
                case 7: #expect(color.alphaComponent == 0)
                case 16: #expect(color.redComponent > 0.9)
                default: #expect(color.greenComponent > color.redComponent && color.alphaComponent == 1)
                }
            }
        }
    }

    @Test(arguments: [false, true])
    func standardAndCustomRowsRender(selected: Bool) throws {
        let standard: ListRow<Text, EmptyView> = ListRow(title: "Row", meta: "Details", selected: selected, open: {}) { Text(verbatim: "Value") }
        let custom: ListRow<Text, EmptyView> = ListRow(selected: selected, open: {}) { Text(verbatim: "Custom") }
        let standardActions = ListRow(title: "Row", meta: "", selected: selected, open: {}, trailing: { EmptyView() }) {
            Button {
            } label: {
                Image(systemName: "ellipsis")
            }
        }
        let customActions = ListRow(selected: selected, open: {}, content: { Text(verbatim: "Custom") }) {
            Button {
            } label: {
                Image(systemName: "ellipsis")
            }
        }

        #expect(try size(standard).height == Metrics.listRowHeight)
        #expect(try size(custom).height == Metrics.listRowHeight)
        #expect(try size(standardActions).height == Metrics.listRowHeight)
        #expect(try size(customActions).height == Metrics.listRowHeight)
        _ = try size(ListRow(title: "Row", meta: "") { EmptyView() })
        _ = try size(ListRow { Text(verbatim: "Custom") })
    }

    @Test(arguments: [ColorScheme.light, .dark], [false, true])
    func selectionFillsStandardAndCustomRows(colorScheme: ColorScheme, custom: Bool) throws {
        let selected = try backgroundAlpha(selected: true, custom: custom, colorScheme: colorScheme)
        let unselected = try backgroundAlpha(selected: false, custom: custom, colorScheme: colorScheme)
        #expect(selected > unselected)
    }

    @Test func customRowsKeepCompactHeightAndHorizontalPadding() throws {
        let row = ListRow { Color.red.frame(height: 12) }
        #expect(try size(row.compactListRows()).height == Metrics.nestedRowHeight)
        #expect(try size(ListRow { Color.red.frame(height: 72) }).height == 72)
        let image = try #require(ImageRenderer(content: ListRow { Color.red.frame(width: 300, height: 12) }).nsImage)
        #expect(image.size.width == 300 + 2 * Metrics.space14)
    }

    @Test func customRowsLayOutMultipleViewsSideBySide() throws {
        let row = ListRow {
            Color.red.frame(width: 40, height: 12)
            Color.blue.frame(width: 60, height: 12)
        }
        let image = try #require(ImageRenderer(content: row).nsImage)
        #expect(image.size.width == 112 + 2 * Metrics.space14)
        #expect(image.size.height == Metrics.listRowHeight)
    }

    @Test(arguments: [CGFloat(220), 400], [ListRowRole.item, .button, .static])
    func hoverCommandsKeepTheTitleAndTrailingValueInPlace(width: CGFloat, role: ListRowRole) throws {
        func frames(hovering: Bool) throws -> [CGRect] {
            var frames: [CGRect] = []
            let row = ListRow(title: "A long title that will truncate in a narrow row", meta: "", role: role) {
                Text(verbatim: "42 MB").background(.red)
            } actions: {
                Color.blue.frame(width: 34, height: 12)
            }
            let content = row.rowContent
                .environment(\.rowInteraction, RowInteraction(hovering: hovering))
                .frame(width: width)
                .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                    GeometryReader { geometry in
                        let _ =
                            frames = layouts.flatMap { text in
                                let origin = geometry[text.origin]
                                return text.layout.map { $0.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y) }
                            }
                        Color.clear
                    }
                }
            let image = try #require(ImageRenderer(content: content).cgImage)
            let edge = try #require(NSBitmapImageRep(cgImage: image).colorAt(x: image.width - 12, y: image.height / 2)?.usingColorSpace(.sRGB))
            #expect(hovering && role == .item ? edge.blueComponent > edge.redComponent : edge.redComponent > edge.blueComponent)
            return frames.sorted { $0.minX < $1.minX }
        }

        let idle = try frames(hovering: false)
        #expect(idle.count == 2)
        #expect(try frames(hovering: true) == idle)
    }

    private func size<Content: View>(_ content: Content) throws -> CGSize {
        try #require(ImageRenderer(content: content.frame(width: 320)).nsImage).size
    }

    private func backgroundAlpha(selected: Bool, custom: Bool, colorScheme: ColorScheme) throws -> CGFloat {
        let renderer = ImageRenderer(
            content: Group {
                if custom {
                    ListRow(selected: selected) { Text(verbatim: "Row") }
                } else {
                    ListRow(title: "Row", meta: "", selected: selected) { EmptyView() }
                }
            }
            .frame(width: 320)
            .environment(\.colorScheme, colorScheme))
        let image = try #require(renderer.cgImage)
        let color = try #require(NSBitmapImageRep(cgImage: image).colorAt(x: 300, y: 20))
        return color.alphaComponent
    }
}
