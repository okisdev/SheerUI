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

    @Test func alignmentTestsTheScreenOnceTheWindowIsTooSmall() {
        let room = PopUpPresenter.shadowRoom
        let size = CGSize(width: 290 + 2 * room, height: 200 + 2 * room)
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let control = CGRect(x: 60, y: 400, width: 80, height: 24)
        let small = CGRect(x: 40, y: 380, width: 300, height: 60)
        let origin = PopUpPresenter.origin(
            for: size, at: control, window: small, visible: visible, placement: PopUpPlacement(), direction: .leftToRight)
        #expect(origin.x + room == control.minX)
        let tall = CGRect(x: 40, y: 0, width: 300, height: 800)
        let inWindow = PopUpPresenter.origin(
            for: size, at: control, window: tall, visible: visible, placement: PopUpPlacement(), direction: .leftToRight)
        #expect(inWindow.x + room == visible.minX)
    }

    @Test(arguments: [HorizontalEdge?.none, .leading, .trailing])
    func alignmentFollowsTheLayoutDirection(_ alignment: HorizontalEdge?) {
        let room = PopUpPresenter.shadowRoom
        let size = CGSize(width: 200 + 2 * room, height: 100 + 2 * room)
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let window = CGRect(x: 100, y: 100, width: 800, height: 600)
        let control = CGRect(x: 500, y: 500, width: 80, height: 24)
        let placement = PopUpPlacement(alignment: alignment)
        let leftToRight = PopUpPresenter.origin(for: size, at: control, window: window, visible: visible, placement: placement, direction: .leftToRight)
        let rightToLeft = PopUpPresenter.origin(for: size, at: control, window: window, visible: visible, placement: placement, direction: .rightToLeft)
        let leading = alignment != .trailing
        #expect(leftToRight.x + room == (leading ? control.minX : control.maxX - 200))
        #expect(rightToLeft.x + room == (leading ? control.maxX - 200 : control.minX))
    }

    @Test func rightToLeftTurnsTrailingWhenTheLeadingSideHasNoRoom() {
        let room = PopUpPresenter.shadowRoom
        let size = CGSize(width: 200 + 2 * room, height: 100 + 2 * room)
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let window = CGRect(x: 100, y: 100, width: 800, height: 600)
        let control = CGRect(x: 150, y: 500, width: 80, height: 24)
        let origin = PopUpPresenter.origin(for: size, at: control, window: window, visible: visible, placement: PopUpPlacement(), direction: .rightToLeft)
        #expect(origin.x + room == control.minX)
    }

    @Test func panelExposesMenuRowsToAccessibility() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let anchor = NSView(frame: window.contentLayoutRect)
        window.contentView = anchor
        window.orderBack(nil)
        let presenter = PopUpPresenter()
        presenter.anchor = anchor
        var renamed = 0
        var environment = EnvironmentValues()
        environment.accessibilityEnabled = true
        presenter.toggle(environment: environment, menu: true) {
            MenuNote("Two items")
            MenuItem(Text("Rename"), detail: Text("F2"), selected: true) { renamed += 1 }
            Button("Delete") {}
        }
        defer { presenter.close() }
        let panel = try #require(window.childWindows?.first)
        let root = try #require(panel.contentView)
        func find(_ label: String) -> NSAccessibilityElementProtocol? {
            var queue: [Any] = [root]
            while !queue.isEmpty {
                let element = queue.removeFirst() as AnyObject
                if element.accessibilityRole?() == .button, element.accessibilityLabel?() == label { return element as? NSAccessibilityElementProtocol }
                queue += (element.accessibilityChildren?() ?? [])
            }
            return nil
        }
        let deadline = Date.now.addingTimeInterval(2)
        while find("Delete") == nil && Date.now < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date.now.addingTimeInterval(0.02))
        }
        let rename = try #require(find("Rename") as AnyObject?)
        #expect(find("Delete") != nil)
        #expect(rename.isAccessibilitySelected?() == true)
        #expect((rename.accessibilityValue?() as String?) == "F2")
        #expect(rename.accessibilityPerformPress?() == true)
        #expect(renamed == 1)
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
