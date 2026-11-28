import AppKit
import SwiftUI
import Synchronization
import Testing

@testable import SheerUI

@MainActor
struct ReviewRegressionTests {
    @Test(arguments: ["no-store", "max-age=0"])
    func avatarsReloadWhenHTTPRequiresIt(cacheControl: String) async throws {
        let url = try #require(URL(string: "https://example.test/\(UUID())"))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AvatarResponse.self]
        let session = URLSession(configuration: configuration)
        AvatarResponse.requests.withLock { $0[url] = (cacheControl, []) }
        defer {
            session.invalidateAndCancel()
            _ = AvatarResponse.requests.withLock { $0.removeValue(forKey: url) }
        }

        let first = await AvatarPictures.image(at: url, session: session)
        let second = await AvatarPictures.image(at: url, session: session)
        #expect(first != nil && second != nil)
        #expect(AvatarResponse.requests.withLock { $0[url]?.policies } == [.useProtocolCachePolicy, .useProtocolCachePolicy])
    }

    @Test(arguments: [false, true])
    func summaryPlacesRunsWithTheirMeasurementProposal(constrained: Bool) throws {
        let run = ProposalSensitiveRun(idealWidth: constrained ? 200 : 20)
        let summary = FlowSummary {
            run { Color.red }
            Color.green.frame(width: 20, height: 10)
        }
        let renderer = ImageRenderer(content: summary.frame(width: 100))
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        let expectedHeight = constrained ? 24 : 10
        #expect(image.height == expectedHeight)
        let color = try #require(bitmap.colorAt(x: constrained ? 90 : 50, y: 5)).usingColorSpace(.deviceRGB)
        #expect(color?.alphaComponent == 0)
    }

    @Test(arguments: [false, true])
    func onlyFirstEnabledActionShowsDuplicateShortcut(firstDisabled: Bool) throws {
        let first = ActionBarButton("First", key: firstDisabled ? nil : "k") {}.disabled(firstDisabled)
        let second = ActionBarButton("Second", key: firstDisabled ? "k" : nil) {}
        let third = ActionBarButton("Third", key: "k", modifiers: .option) {}
        let expected = [try width(of: first), try width(of: second), try width(of: third)]
        var widths: [CGFloat] = [0, 0, 0]
        let host = NSHostingView(
            rootView: ActionBar {
                ActionBarButton("First", key: "k") {}.disabled(firstDisabled)
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { widths[0] = $0 }
                ActionBarButton("Second", key: "k") {}
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { widths[1] = $0 }
                third.onGeometryChange(for: CGFloat.self, of: \.size.width) { widths[2] = $0 }
            }.frame(width: 400, height: 60))
        #expect(layoutUntil(host) { widths == expected })
    }

    @Test func tagBorderFitsLargeType() throws {
        let title = Text(verbatim: "Large type")
        let defaultSize = try #require(ImageRenderer(content: Tag(title)).nsImage).size
        let tag = try #require(ImageRenderer(content: Tag(title).theme { $0.type.rowMeta.size = 40 }).nsImage).size
        let text = try #require(ImageRenderer(content: title.textRole(.rowMeta).theme { $0.type.rowMeta.size = 40 }).nsImage).size
        #expect(defaultSize.height == 22)
        #expect(tag.height > text.height)
    }

    @Test func logSourceColumnFitsProportionalFont() throws {
        var theme = Theme.standard
        theme.type.family = "Helvetica Neue"
        let source = String(repeating: "W", count: 40)
        let lines = [
            LogLine(id: 0, message: source, timestamp: "", date: .now, source: "other"),
            LogLine(id: 1, message: "message", timestamp: "", date: .now, source: source)
        ]
        let font = theme.type.fixedFont(.body, size: 12, design: .monospaced)
        let sourceImage = try #require(ImageRenderer(content: Text(verbatim: source).font(font)).nsImage)
        let minimumWidth = 2 * sourceImage.size.width + 2 * Metrics.pageInset + Metrics.space12
        var contentWidth: CGFloat = 0
        let host = NSHostingView(
            rootView: LogView(lines: lines, wrap: false, follow: .constant(false))
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentSize.width
                } action: { _, width in
                    contentWidth = width
                }
                .theme(theme)
                .frame(width: 220, height: 200))
        _ = layoutUntil(host) { contentWidth >= minimumWidth - 2 }
        #expect(contentWidth >= minimumWidth - 2)
    }

    @Test func groupedListScrollsToAnOffscreenDataRow() {
        let window = hostingWindow()
        defer { window.close() }
        let items = (0..<150).map(Item.init)
        let selection = ListSelection()
        var appeared: Set<Int> = []
        let host = NSHostingView(
            rootView: GroupedList {
                ListGroup(nil, items) { item in
                    ListRow(selected: selection.id == AnyHashable(item.id)) {
                        Text(item.id, format: .number).onAppear { appeared.insert(item.id) }
                    }
                }
            }
            .selection(Binding(get: { selection.id }, set: { selection.id = $0 }), order: items.map { AnyHashable($0.id) })
            .frame(width: 220, height: 200))
        window.contentView = host
        window.orderBack(nil)
        #expect(layoutUntil(host) { appeared.contains(0) })
        #expect(!appeared.contains(120))

        selection.id = AnyHashable(120)
        #expect(layoutUntil(host) { appeared.contains(120) })
    }

    private func width(of content: some View) throws -> CGFloat {
        try #require(ImageRenderer(content: content).nsImage).size.width
    }

    private func hostingWindow() -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 220, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        return window
    }

    private func layoutUntil(_ view: NSView, condition: () -> Bool) -> Bool {
        let deadline = Date.now.addingTimeInterval(1)
        repeat {
            view.layoutSubtreeIfNeeded()
            if condition() { return true }
            _ = RunLoop.current.run(mode: .default, before: deadline)
        } while Date.now < deadline
        return condition()
    }

    private struct Item: Identifiable {
        let id: Int
    }
}

@Observable private final class ListSelection {
    var id: AnyHashable?
}

private struct ProposalSensitiveRun: Layout {
    let idealWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width == nil ? idealWidth : proposal.width == 100 ? 80 : 100, height: 10)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

private final class AvatarResponse: URLProtocol, @unchecked Sendable {
    static let requests = Mutex<[URL: (cacheControl: String, policies: [URLRequest.CachePolicy])]>([:])

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "example.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
            let cacheControl = Self.requests.withLock({ requests in
                requests[url]?.policies.append(request.cachePolicy)
                return requests[url]?.cacheControl
            }),
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Cache-Control": cacheControl]),
            let data = Data(base64Encoded: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7")
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: cacheControl == "no-store" ? .notAllowed : .allowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
