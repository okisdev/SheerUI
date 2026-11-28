import SwiftUI
import Testing

@testable import SheerUI

struct PrimitivesTests {
    @Test(arguments: [
        ("  ada  byron\tlovelace ", "AL"), ("Grace", "G"), ("李", "李"), ("👩🏽‍🚀", "👩🏽‍🚀"), ("éva 李", "É李"), ("", ""), (" \n", "")
    ])
    func initialsKeepWholeCharacters(name: String, expected: String) {
        #expect(Avatar.initials(for: name) == expected)
    }

    @Test func huesStayWithTheNameAcrossLaunches() {
        #expect(Avatar.hueIndex(for: "Ada Lovelace", count: 8) == 6)
        #expect(Avatar.hueIndex(for: "Grace Hopper", count: 8) == 3)
        #expect(Avatar.hueIndex(for: "王", count: 5) == 0)
        #expect(Avatar.hueIndex(for: "Éva", count: 19) == Avatar.hueIndex(for: "E\u{301}va", count: 19))
        #expect(Avatar.hueIndex(for: "", count: 1) == 0)
        #expect(Avatar.hueIndex(for: "Ada", count: 0) == nil)
    }

    @Test(arguments: [(0, 3, 0), (2, 3, 0), (3, 3, 0), (4, 3, 1), (9, 0, 9), (2, -1, 2)])
    func countIncludesOnlyHiddenAvatars(count: Int, limit: Int, expected: Int) {
        #expect(avatarOverflow(count: count, limit: limit) == expected)
    }

    @Test(
        arguments: [
            (KeyEquivalent("k"), EventModifiers.command, "⌘K"), ("s", [.shift, .command], "⇧⌘S"),
            (.leftArrow, [.command, .shift, .option, .control], "⌃⌥⇧⌘←"), (.escape, [], "⎋"), (.return, [], "↩"),
            (.tab, [.option], "⌥⇥"), (.space, [], "␣"), (.delete, [], "⌫"), (.deleteForward, [], "⌦"), (.pageDown, [], "⇟"),
            ("\u{f70f}", [.option], "⌥F12"), ("\u{3}", [], "⌤")
        ] as [(KeyEquivalent, EventModifiers, String)])
    func shortcutUsesMenuGlyphs(key: KeyEquivalent, modifiers: EventModifiers, expected: String) {
        #expect(KeyHint.glyphs(for: key, modifiers: modifiers) == expected)
    }

    @Test func summaryWrapsAtRunBoundariesAndSharesEachLinesBaseline() {
        let runs: [SummaryLines.Run] = [
            .init(size: CGSize(width: 20, height: 16), baseline: 12),
            .init(size: CGSize(width: 24, height: 24), baseline: 24),
            .init(size: CGSize(width: 16, height: 12), baseline: 8)
        ]
        let lines = SummaryLines(runs: runs, width: 48, spacing: 4)
        #expect(lines.frames.map(\.origin) == [CGPoint(x: 0, y: 12), CGPoint(x: 24, y: 0), CGPoint(x: 0, y: 32)])
        #expect(lines.size == CGSize(width: 48, height: 44))
        #expect(SummaryLines(runs: runs, width: .infinity, spacing: 4).size == CGSize(width: 68, height: 28))
        #expect(SummaryLines(runs: runs, width: 47, spacing: 4).frames[1].origin == CGPoint(x: 0, y: 20))
    }

    @Test func emptyAndOversizeRunsHaveNoExtraLine() {
        #expect(SummaryLines(runs: [], width: 0, spacing: 4).size == .zero)
        let run = SummaryLines.Run(size: CGSize(width: 50, height: 24), baseline: 20)
        let layout = SummaryLines(runs: [run, run], width: 0, spacing: 4)
        #expect(layout.frames.map(\.origin) == [.zero, CGPoint(x: 0, y: 28)])
        #expect(layout.size == CGSize(width: 50, height: 52))
    }
}

struct TabDividerTests {
    @Test func dividersPartOnlyUnselectedNeighbours() {
        let ids = ["a", "b", "c", "d"]
        let shown = ids.indices.map { TabStrip<String, EmptyView>.showsDivider(before: $0, in: ids, selection: "b") }
        #expect(shown == [false, false, false, true])
    }
}

struct KeyCapsTests {
    @Test func splitsModifiersIntoCapsInMenuOrder() {
        #expect(KeyHint.parts(for: "u", modifiers: [.command, .shift]) == ["⇧", "⌘", "U"])
        #expect(KeyHint.parts(for: .return, modifiers: []) == ["↩"])
        #expect(KeyHint.glyphs(for: "u", modifiers: [.command, .shift]) == "⇧⌘U")
    }
}

@MainActor
struct MenuNavigatorTests {
    @Test func arrowsFollowScreenOrderAndWrap() {
        let navigator = MenuNavigator()
        let (top, middle, bottom) = (UUID(), UUID(), UUID())
        var chosen: UUID?
        navigator.enter(bottom, .init(top: 80, activate: { chosen = bottom }))
        navigator.enter(top, .init(top: 10, activate: { chosen = top }))
        navigator.enter(middle, .init(top: 40, activate: { chosen = middle }))
        navigator.move(1)
        #expect(navigator.highlighted == top)
        navigator.move(-1)
        #expect(navigator.highlighted == bottom)
        navigator.move(1)
        navigator.move(1)
        #expect(navigator.activate())
        #expect(chosen == middle)
        navigator.leave(middle)
        #expect(navigator.highlighted == nil)
        #expect(!navigator.activate())
    }

    @Test func arrowsPassThroughWithoutRows() {
        let navigator = MenuNavigator()
        #expect(!navigator.move(1))
        #expect(!navigator.byKeyboard)
    }
}
