import AppKit
import SwiftUI
import Testing

@testable import SheerUI

@MainActor
struct PopUpTests {
    @Test func noteUsesRowInsetsAndWrapsAtTheAvailableWidth() throws {
        let text = Text(verbatim: "These settings apply to the current list.")
        let caption = text.textRole(.rowMeta)
        let natural = try #require(ImageRenderer(content: caption).nsImage).size
        let note = try #require(ImageRenderer(content: MenuNote(text).fixedSize()).nsImage).size
        #expect(note.width == natural.width + 2 * PopUpPresenter.rowPadding)
        let width: CGFloat = 100
        let wrapped = try #require(ImageRenderer(content: MenuNote(text).frame(width: width)).nsImage).size
        let expected = try #require(ImageRenderer(content: caption.frame(width: width - 2 * PopUpPresenter.rowPadding)).nsImage).size
        #expect(wrapped.height == expected.height)
        #expect(wrapped.height > natural.height)
    }

    @Test func dismissKeepsTheWindowUntilCompletionAndAllowsReopening() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let anchor = NSView(frame: window.contentLayoutRect)
        window.contentView = anchor
        window.orderBack(nil)
        let presenter = PopUpPresenter()
        presenter.anchor = anchor
        func open() {
            presenter.toggle(environment: EnvironmentValues(), menu: true) {
                MenuNote("Caption")
            }
        }
        open()
        let first = try #require(window.childWindows?.first)
        presenter.close()
        #expect(first.parent === window)
        presenter.close()
        open()
        let second = try #require(window.childWindows?.first { $0 !== first })
        let deadline = Date.now.addingTimeInterval(2)
        while first.parent != nil && Date.now < deadline {
            _ = RunLoop.current.run(mode: .default, before: deadline)
        }
        #expect(first.parent == nil)
        #expect(!first.isVisible)
        #expect(second.parent === window)
        presenter.close()
    }
}
