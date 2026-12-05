import SwiftUI
import Testing

@testable import SheerUI

@MainActor
struct DrillTests {
    @Test func matchingIsLocalAndOptIn() {
        let environment = EnvironmentValues()
        #expect(environment.drillID == nil)
        #expect(environment.drillNamespace == nil)
        let page = DrillPage(title: Text("Collection"), path: .constant([1]), subject: { Text($0, format: .number) }) {
            ListRow(title: "One", meta: "") { EmptyView() }
        } detail: { _ in
            Color.clear
        }
        #expect(page.artwork(1) == nil)
        #expect(DrillTarget(id: nil, artwork: .computer) == nil)
        for shown in [false, true] {
            #expect(DrillSide.root(showsDetail: shown).isSource != DrillSide.detail(shown: shown).isSource)
        }
        #expect(DrillSide.detail(shown: false).isSource == false)
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft], [CGFloat(66), 192])
    func matchedTitleKeepsItsGlyphsAndTruncation(direction: LayoutDirection, width: CGFloat) throws {
        let title = Text(verbatim: direction == .leftToRight ? "North meadow garden" : "حديقة المرج الشمالي")
            .font(.title2.weight(.semibold))
            .lineLimit(1)
            .truncationMode(.tail)
        func pixels(matched: Bool) throws -> Data {
            let view = MatchFixture { namespace in
                ZStack(alignment: .leading) {
                    Color.clear.frame(width: 36, height: 32)
                        .matchedLabel(id: 1, in: namespace)
                    if matched {
                        title.matchedLabel(id: 1, in: namespace, isSource: false)
                            .frame(width: width, alignment: .leading)
                            .padding(.leading, 20)
                    } else {
                        title.frame(width: width, alignment: .leading)
                    }
                }
                .frame(width: 240, height: 40, alignment: .leading)
            }
            .environment(\.layoutDirection, direction)
            let image = try #require(ImageRenderer(content: view).cgImage)
            return try #require(image.dataProvider?.data as Data?)
        }
        #expect(try pixels(matched: true) == pixels(matched: false))
    }

    @Test(arguments: [Metrics.nestedRowArtwork, Metrics.rowArtwork], [LayoutDirection.leftToRight, .rightToLeft])
    func matchedArtworkScalesTheWholePicture(rowSize: CGFloat, direction: LayoutDirection) throws {
        func edges(from original: CGFloat, to matched: CGFloat) throws -> (CGRect, CGRect) {
            let view = MatchFixture { namespace in
                ZStack(alignment: .leading) {
                    Color.clear.frame(width: matched, height: matched)
                        .matchedLabel(id: 1, in: namespace)
                    HStack(spacing: 0) {
                        Color.red
                        Color.clear
                        Color.blue
                    }
                    .frame(width: original, height: original)
                    .modifier(MatchedLabel(id: 1, namespace: namespace, isSource: false, scalesArtwork: true))
                    .padding(.leading, 16)
                }
                .frame(width: 64, height: 40, alignment: .leading)
            }
            .environment(\.layoutDirection, direction)
            let image = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: view).cgImage))
            return (inkBounds(in: image) { $0.redComponent > 0.9 }, inkBounds(in: image) { $0.blueComponent > 0.9 })
        }
        for (from, to) in [(rowSize, Metrics.headerArtwork), (Metrics.headerArtwork, rowSize)] {
            let (red, blue) = try edges(from: from, to: to)
            #expect(red.height == to && blue.height == to)
            #expect(abs(red.width - to / 3) <= 1 && abs(blue.width - to / 3) <= 1)
            #expect(direction == .leftToRight ? red.minX == 0 && blue.maxX == to : red.maxX == 64 && blue.minX == 64 - to)
        }
    }

    @Test func drillMotionFollowsThemeAndReduceMotion() {
        var environment = EnvironmentValues()
        var theme = Theme.standard
        for fold in [0.2, 0.4] {
            theme.motion.fold = fold
            environment.theme = theme
            let motion = environment.drillMotion
            #expect(motion.push == .spring(response: fold * 1.6, dampingFraction: 1))
            #expect(motion.fade == .easeOut(duration: fold * 0.8))
            #expect(motion.rowOffset < 0 && motion.detailOffset > 0 && motion.tabOffset < 0)
            let reduced = DrillMotion(fold: fold, density: .regular, reduced: true)
            #expect(!reduced.matchesGeometry)
            #expect(reduced.push == motion.fade)
            #expect(reduced.rowOffset == 0 && reduced.detailOffset == 0 && reduced.tabOffset == 0)
        }
        theme.motion.fold = 0
        environment.theme = theme
        #expect(environment.drillMotion.push == nil && environment.drillMotion.fade == nil)
        #expect(!environment.drillMotion.matchesGeometry)
    }

    @Test func headerlessDetailCoversTheListAndReturnsToTheSameRoot() throws {
        var lifetime: UUID?
        func page(opened: Bool) -> some View {
            ListPage(showsDetail: opened) {
                StatefulRows()
            } detail: {
                Color.clear
            }
            .frame(width: 240, height: 160)
            .overlayPreferenceValue(RowLifetime.self) { value in
                let _ = lifetime = value
                Color.clear
            }
        }
        let renderer = ImageRenderer(content: page(opened: false))
        func centerAlpha() throws -> CGFloat {
            let image = try #require(renderer.cgImage)
            return try #require(NSBitmapImageRep(cgImage: image).colorAt(x: 120, y: 100)).alphaComponent
        }
        #expect(try centerAlpha() == 1)
        let original = try #require(lifetime)
        renderer.content = page(opened: true)
        #expect(try centerAlpha() == 0)
        renderer.content = page(opened: false)
        #expect(try centerAlpha() == 1)
        #expect(lifetime == original)
    }

    @Test func repeatedDrillsSettleInAWindow() throws {
        func page(opened: Bool) -> some View {
            ListPage(showsDetail: opened) {
                ListRow(artwork: .computer, title: "Studio display", meta: "") { EmptyView() }.drillID(1)
            } detail: {
                VStack(spacing: 0) {
                    PageHeader(title: "Devices", subject: Text("Studio display"), artwork: .computer) { EmptyView() }.drillID(1)
                    Spacer()
                }
            }
            .environment(\.pageTitle, Text("Devices"))
            .frame(width: 400, height: 250)
        }
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 250), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView: AnyView(page(opened: false)))
        window.contentView = host
        window.orderBack(nil)
        // Thread CPU time, not wall time, so a starved machine cannot fail a test meant to catch runaway layout work.
        func cpuTime() -> Duration { .nanoseconds(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) }
        for opened in [true, false, true, false, true, false] {
            host.rootView = AnyView(page(opened: opened))
            let start = cpuTime()
            for _ in 0..<20 {
                host.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            #expect(cpuTime() - start < .seconds(3))
        }
    }

    @Test func listAndDetailUseOneHeaderBaseline() throws {
        func commandFrame(opened: Bool) throws -> CGRect {
            var frame = CGRect.null
            let command = Color.red.frame(width: 12, height: 12)
                .anchorPreference(key: CommandBounds.self, value: .bounds) { $0 }
            let page = ListPage(showsDetail: opened, commands: { command }) {
                ListRow(artwork: .computer, title: "One", meta: "") { EmptyView() }.drillID(1)
            } detail: {
                VStack(spacing: 0) {
                    PageHeader(title: "Collection", subject: Text("One"), artwork: .computer) { command }.drillID(1)
                    Spacer()
                }
            }
            .environment(\.pageTitle, Text("Collection"))
            .frame(width: 400, height: 250)
            .overlayPreferenceValue(CommandBounds.self) { anchor in
                GeometryReader { geometry in
                    let _ = anchor.map { frame = geometry[$0] }
                    Color.clear
                }
            }
            _ = try #require(ImageRenderer(content: page).cgImage)
            return frame
        }
        let root = try commandFrame(opened: false)
        #expect(root.width == 12 && root.height == 12)
        #expect(try commandFrame(opened: true) == root)
    }

    @Test(arguments: Theme.Density.allCases)
    func pageTitleFramesMatch(density: Theme.Density) throws {
        let title = Text(verbatim: "Collection")
        let list = ListPage(commands: { EmptyView() }) { Color.clear }
        func titleFrame(_ page: some View) throws -> CGRect {
            let renderer = ImageRenderer(content: header(page.environment(\.pageTitle, title), density: density))
            let image = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            let frame = inkBounds(in: image) { _ in true }
            try #require(!frame.isNull)
            return frame
        }
        let reference = try titleFrame(PageHeader(title: title))
        #expect(try titleFrame(list) == reference)
        #expect(try titleFrame(Page(title: title) { Color.clear }) == reference)
        let drill = DrillPage(title: title, path: .constant([Int]()), subject: { Text($0, format: .number) }) {
            Color.clear
        } detail: { _ in
            Color.clear
        }
        #expect(try titleFrame(drill) == reference)
        #expect(try titleFrame(TabbedPage(tabs: [(0, title)], selection: .constant(0)) { _ in list }) == reference)
    }

    @Test(arguments: Theme.Density.allCases)
    func tabCapsuleCentersMetaAndCommandsAcrossDrill(density: Theme.Density) throws {
        let label = Text(verbatim: "Items")
        let command = Color.green.frame(width: 12, height: 12)
        func page(opened: Bool) -> some View {
            TabbedPage(tabs: [(0, label.foregroundStyle(.blue)), (1, Text("More").foregroundStyle(.blue))], selection: .constant(0)) { _ in
                ListPage(meta: label.foregroundStyle(.red), showsDetail: opened) {
                    command
                } rows: {
                    Color.clear
                } detail: {
                    PageHeader(title: "Collection", subject: Text("Detail")) { command }
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
        }
        func capsuleBounds(_ image: NSBitmapImageRep) -> CGRect {
            inkBounds(in: image) { $0.redComponent > 0.8 && $0.blueComponent > 0.8 && $0.greenComponent < 0.4 }
        }
        let fallback = TabbedPage(tabs: [(0, label), (1, Text("More"))], selection: .constant(0)) { _ in Color.clear }
        let fallbackImage = try #require(ImageRenderer(content: header(fallback, density: density)).cgImage)
        let fallbackCapsule = capsuleBounds(NSBitmapImageRep(cgImage: fallbackImage))
        let renderer = ImageRenderer(content: header(page(opened: false), density: density))
        for opened in [false, true, false] {
            renderer.content = header(page(opened: opened), density: density)
            let image = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            let tab = inkBounds(in: image) { $0.blueComponent > 0.8 && $0.redComponent < 0.2 }
            let capsule = capsuleBounds(image)
            let meta = inkBounds(in: image) { $0.redComponent > 0.8 && $0.greenComponent < 0.4 && $0.blueComponent < 0.4 }
            let button = inkBounds(in: image) { $0.greenComponent > 0.5 && $0.redComponent < 0.3 }
            try #require(!button.isNull)
            #expect(abs(button.midY - (density.length(Metrics.pageTop) + density.length(Metrics.headerHeight) / 2)) <= 1)
            if opened {
                #expect(tab.isNull && capsule.isNull)
            } else {
                try #require(!tab.isNull && !meta.isNull && !capsule.isNull)
                #expect(abs(meta.midY - tab.midY) <= 1)
                #expect(abs(capsule.midY - button.midY) <= 1)
                #expect(abs(capsule.midY - fallbackCapsule.midY) <= 1)
            }
        }
    }

    private func header(_ page: some View, density: Theme.Density) -> some View {
        page.theme {
            $0.density = density
            $0.palette.control = Color(red: 1, green: 0, blue: 1)
        }.frame(width: 400, height: 100, alignment: .top)
    }

    private func inkBounds(in image: NSBitmapImageRep, matching matches: (NSColor) -> Bool) -> CGRect {
        var bounds = CGRect.null
        for y in 0..<image.pixelsHigh {
            for x in 0..<image.pixelsWide {
                if let pixel = image.colorAt(x: x, y: y), pixel.alphaComponent > 0.5, let color = pixel.usingColorSpace(.sRGB), matches(color) {
                    bounds = bounds.union(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        return bounds
    }
}

private struct MatchFixture<Content: View>: View {
    @Namespace private var namespace
    @ViewBuilder var content: (Namespace.ID) -> Content

    var body: some View { content(namespace) }
}

private struct CommandBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

private struct StatefulRows: View {
    @State private var lifetime = UUID()

    var body: some View {
        Color.red.preference(key: RowLifetime.self, value: lifetime)
    }
}

private struct RowLifetime: PreferenceKey {
    static let defaultValue: UUID? = nil
    static func reduce(value: inout UUID?, nextValue: () -> UUID?) { value = value ?? nextValue() }
}
