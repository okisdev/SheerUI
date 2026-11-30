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

    @Test(arguments: [false, true])
    func confirmationRunsTheCancelActionAndDismisses(useEscape: Bool) throws {
        let window = hostingWindow(styleMask: [.titled, .closable])
        defer { window.close() }
        var presented = true
        var answers = 0
        let host = NSHostingView(
            rootView: Color.clear.frame(width: 400, height: 240)
                .confirmCard(isPresented: Binding(get: { presented }, set: { presented = $0 }), title: Text("Continue?")) {
                    Button("Cancel", role: .cancel) { answers += 1 }.keyboardShortcut(.cancelAction)
                    Button("Continue") { Issue.record("Activated the other answer") }
                }
                .environment(\.accessibilityEnabled, true))
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { accessibilityButton("Cancel", in: host) != nil })
        if useEscape {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                    characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
            #expect(window.performKeyEquivalent(with: event))
        } else {
            let cancel = try #require(accessibilityButton("Cancel", in: host))
            #expect(cancel.accessibilityPerformPress?() == true)
        }
        #expect(answers == 1)
        #expect(!presented)
    }

    @Test(arguments: [false, true])
    func tabsAndAccessoryFollowVisibleConfirmation(hosted: Bool) throws {
        let window = hostingWindow()
        defer { window.close() }
        let state = ConfirmationTabs()
        var accessoryEnabled: Bool?
        let tabs = TabbedPage(tabs: [(0, Text("First")), (1, Text("Second"))], selection: Bindable(state).selection) { tab in
            Color.clear
                .confirmCard(isPresented: tab == 0 ? Bindable(state).presented : .constant(false), title: Text("Continue?")) {
                    Button("Answer") {}
                }
                .tabAccessory("commands") { EnabledAccessory { accessoryEnabled = $0 } }
        }
        let host = NSHostingView(
            rootView: tabs.environment(\.hostsTabAccessory, hosted)
                .overlayPreferenceValue(TabAccessoryKey.self) { $0?.view }
                .environment(\.accessibilityEnabled, true)
                .frame(width: 480, height: 320))
        window.contentView = host
        window.orderBack(nil)
        func controlsEnabled(_ expected: Bool) -> Bool {
            accessoryEnabled == expected && (accessibilityButton("Second", in: host)?.isAccessibilityEnabled?() ?? false) == expected
        }
        try #require(layoutUntil(host) { controlsEnabled(true) })
        state.presented = true
        try #require(layoutUntil(host) { controlsEnabled(false) })
        state.selection = 1
        #expect(layoutUntil(host) { controlsEnabled(true) })
        state.selection = 0
        try #require(layoutUntil(host) { controlsEnabled(false) })
        let answer = try #require(accessibilityButton("Answer", in: host))
        #expect(answer.accessibilityPerformPress?() == true)
        #expect(layoutUntil(host) { controlsEnabled(true) })
    }

    @Test(arguments: ToastPlacement.allCases, [LayoutDirection.leftToRight, .rightToLeft])
    func toastPlacementInsetsTheRenderedToast(_ placement: ToastPlacement, direction: LayoutDirection) throws {
        let window = hostingWindow()
        defer { window.close() }
        window.setContentSize(CGSize(width: 400, height: 240))
        let host = NSHostingView(
            rootView: Color.clear.toastHost(placement: placement)
                .environment(\.controlActiveState, .key)
                .environment(\.layoutDirection, direction)
                .environment(\.accessibilityEnabled, true))
        window.contentView = host
        window.orderBack(nil)
        Toasts.shared.show("Saved")
        func toastFrame() -> CGRect? {
            accessibilityElement(in: host) { $0.accessibilityRole?() == .staticText }?.accessibilityFrame?()
        }
        try #require(layoutUntil(host) { toastFrame() != nil })
        let screen = try #require(toastFrame())
        let frame = host.convert(window.convertFromScreen(screen), from: nil)
        let leading = direction == .leftToRight ? frame.minX : host.bounds.width - frame.maxX
        let trailing = direction == .leftToRight ? host.bounds.width - frame.maxX : frame.minX
        switch placement {
        case .top, .topLeading, .topTrailing: #expect(frame.minY == Metrics.titlebarHeight + Metrics.space28)
        case .bottom, .bottomLeading, .bottomTrailing: #expect(host.bounds.height - frame.maxY == Metrics.space28)
        }
        switch placement {
        case .topLeading, .bottomLeading: #expect(leading == Metrics.space28)
        case .topTrailing, .bottomTrailing: #expect(trailing == Metrics.space28)
        case .top, .bottom: #expect(abs(frame.midX - host.bounds.midX) <= 0.5)
        }
    }

    @Test(arguments: Theme.Density.allCases)
    func cardFormRowKeepsItsHeightAcrossControlChanges(density: Theme.Density) throws {
        func height(_ value: some View) throws -> CGFloat {
            let form = Form {
                LabeledContent {
                    value
                } label: {
                    Text("Status")
                }
            }
            .formStyle(.cards)
            .environment(\.cardsFormEmbedded, true)
            .theme { $0.density = density }
            .frame(width: 400)
            return try #require(ImageRenderer(content: form).nsImage).size.height
        }
        let text = try height(Text("Checking"))
        #expect(try height(Button("Check") {}.buttonStyle(.capsule)) == text)
        #expect(try height(Button("Check") {}.buttonStyle(.capsule(size: Metrics.rowControl))) == text)
        #expect(try height(Color.clear.frame(height: 80)) > text)
    }

    @Test func codeFieldGrowsByLinesAndScrollsLongDocuments() throws {
        let window = hostingWindow()
        defer { window.close() }
        let host = NSHostingView(rootView: CodeField(text: .constant("")).frame(width: 240))
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        let editor = try #require(textView(in: host))
        let scroll = try #require(editor.enclosingScrollView)
        func show(_ text: String) {
            host.rootView = CodeField(text: .constant(text)).frame(width: 240)
            host.layoutSubtreeIfNeeded()
        }
        let minimum = host.fittingSize.height
        show("a\nb\nc")
        #expect(host.fittingSize.height == minimum)
        show("a\nb\nc\n")
        #expect(host.fittingSize.height > minimum)
        let wide = String(repeating: "x", count: 200)
        show(wide)
        #expect(host.fittingSize.height == minimum)
        show(Array(repeating: wide, count: 50).joined(separator: "\n"))
        #expect(host.fittingSize.height == Metrics.editorHeight)
        editor.scrollRangeToVisible(NSRange(location: editor.string.utf16.count, length: 0))
        #expect(scroll.contentView.bounds.minX > 0)
        #expect(scroll.contentView.bounds.minY > 0)
        show("")
        #expect(host.fittingSize.height == minimum)
    }

    @Test func codeFieldShowsPlaceholderOnlyWhileEmpty() throws {
        let window = hostingWindow()
        defer { window.close() }
        var value = ""
        let host = NSHostingView(rootView: CodeField(text: Binding(get: { value }, set: { value = $0 }), placeholder: "key = value").frame(width: 240))
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        let editor = try #require(textView(in: host))
        func pixels() throws -> Data? {
            let rect = NSRect(x: 0, y: 0, width: 160, height: 45)
            let image = try #require(editor.bitmapImageRepForCachingDisplay(in: rect))
            editor.cacheDisplay(in: rect, to: image)
            return image.tiffRepresentation
        }
        let empty = try pixels()
        editor.insertTab(nil)
        #expect(value == "    ")
        #expect(try pixels() != empty)
        editor.selectAll(nil)
        editor.deleteBackward(nil)
        #expect(value.isEmpty)
        #expect(try pixels() == empty)
    }

    @Test func codeFieldRendersAnInlineErrorAlongsideItsHint() throws {
        let window = hostingWindow()
        defer { window.close() }
        func field(error: String?) -> some View {
            CodeField(text: .constant("value"), hint: Text("YAML"), error: error)
                .environment(\.accessibilityEnabled, true)
                .frame(width: 240)
        }
        let host = NSHostingView(rootView: field(error: nil))
        window.contentView = host
        window.orderBack(nil)
        let normal = host.fittingSize.height
        host.rootView = field(error: "Missing key")
        func shows(_ message: String) -> Bool {
            accessibilityElement(in: host) {
                let value: String? = $0.accessibilityValue?()
                return $0.accessibilityRole?() == .staticText && value == message
            } != nil
        }
        #expect(layoutUntil(host) { shows("YAML") && shows("Missing key") })
        #expect(host.fittingSize.height > normal)
        host.rootView = field(error: nil)
        #expect(layoutUntil(host) { shows("YAML") && !shows("Missing key") })
        #expect(host.fittingSize.height == normal)
    }

    @Test func codeFieldRowValidatesAppliesRetriesAndCancels() async throws {
        let window = hostingWindow(styleMask: [.titled, .closable])
        defer { window.close() }
        var value = "initial"
        var attempts = 0
        let (completion, pending) = AsyncStream<Void>.makeStream()
        defer { pending.finish() }
        let controller = NSHostingController(
            rootView: Form {
                CodeFieldRow(
                    "Configuration", text: Binding(get: { value }, set: { value = $0 }), placeholder: "key = 1", summary: { Text(verbatim: $0) },
                    validate: { $0.isEmpty ? "Missing key" : nil },
                    apply: { _ in
                        attempts += 1
                        guard attempts == 1 else { return nil }
                        for await _ in completion { break }
                        return "Try again"
                    })
            }
            .formStyle(.cards)
            .environment(\.cardsFormEmbedded, true)
            .environment(\.accessibilityEnabled, true)
            .frame(width: 400, height: 180))
        window.contentViewController = controller
        let host = controller.view
        window.makeKeyAndOrderFront(nil)
        func open() async throws -> (NSWindow, NSView, NSTextView) {
            let edit = try #require(accessibilityButton("Edit…", in: host))
            #expect(edit.accessibilityPerformPress?() == true)
            func presentedSheet() -> NSWindow? {
                NSApp.windows.first { candidate in
                    guard candidate.isVisible, let content = candidate.contentView else { return false }
                    content.layoutSubtreeIfNeeded()
                    return textView(in: content)?.accessibilityPlaceholderValue() == "key = 1"
                }
            }
            try await waitForSheet { presentedSheet() != nil }
            let sheet = try #require(presentedSheet())
            let content = try #require(sheet.contentView)
            return (sheet, content, try #require(textView(in: content)))
        }
        host.layoutSubtreeIfNeeded()
        try await waitForSheet { accessibilityButton("Edit…", in: host) != nil }
        let (sheet, content, editor) = try await open()
        func canApply() -> Bool { accessibilityButton("Apply", in: content)?.isAccessibilityEnabled?() == true }
        func key(_ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [], to window: NSWindow) throws -> Bool {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil,
                    characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
            return window.performKeyEquivalent(with: event)
        }
        #expect(editor.string == value)
        #expect(!canApply())
        sheet.makeFirstResponder(editor)
        editor.selectAll(nil)
        editor.deleteBackward(nil)
        try await waitForSheet { editor.accessibilityHelp() == "Missing key" && !canApply() }
        editor.insertText("initial", replacementRange: editor.selectedRange())
        try await waitForSheet { editor.accessibilityHelp() == nil }
        #expect(!canApply())
        editor.insertNewline(nil)
        try await waitForSheet { canApply() }
        #expect(try key("\r", code: 36, modifiers: .command, to: sheet))
        try await waitForSheet { attempts == 1 && !canApply() && !editor.isEditable }
        #expect(accessibilityButton("Cancel", in: content)?.isAccessibilityEnabled?() == false)
        pending.yield(())
        try await waitForSheet { editor.accessibilityHelp() == "Try again" && canApply() }
        #expect(value == "initial")
        editor.insertTab(nil)
        try await waitForSheet { editor.accessibilityHelp() == nil }
        #expect(try key("\r", code: 36, modifiers: .command, to: sheet))
        try await waitForSheet { !sheet.isVisible }
        #expect(attempts == 2)
        #expect(value == "initial\n    ")
        let (reopened, _, draft) = try await open()
        #expect(draft.string == value)
        draft.selectAll(nil)
        draft.insertText("discard", replacementRange: draft.selectedRange())
        #expect(try key("\u{1b}", code: 53, to: reopened))
        try await waitForSheet { !reopened.isVisible }
        #expect(value == "initial\n    ")
        #expect(attempts == 2)
    }

    private func textView(in view: NSView) -> NSTextView? {
        if let editor = view as? NSTextView { return editor }
        return view.subviews.lazy.compactMap { textView(in: $0) }.first
    }

    private func waitForSheet(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition() && .now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition(), sourceLocation: sourceLocation)
    }

    @Test func changingPagesAndWindowTitlesKeepsWindowButtonsInPlace() throws {
        let window = hostingWindow(styleMask: [.titled, .closable, .resizable, .miniaturizable])
        defer { window.close() }
        func page(_ index: Int) -> some View {
            Group {
                switch index % 3 {
                case 0:
                    Page(title: Text("First")) { Text("First page") }
                case 1:
                    ListPage(commands: { EmptyView() }) { Text("Second page") }
                default:
                    DrillPage(title: Text("Third"), path: .constant([1]), subject: { Text(String($0)) }, root: { Text("Root") }) { _ in Text("Detail") }
                }
            }
            .id(index)
            .frame(width: 600, height: 400)
            .windowChromeBackground()
            .windowChrome()
        }
        let host = NSHostingView(rootView: page(0))
        window.contentView = host
        window.orderBack(nil)
        func offsets() -> [CGPoint] {
            [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap {
                window.standardWindowButton($0).map {
                    let frame = $0.convert($0.bounds, to: nil)
                    return CGPoint(x: frame.minX, y: window.frame.height - frame.maxY)
                }
            }
        }
        try #require(layoutUntil(host) { offsets().first?.y == (Metrics.titlebarHeight - 14) / 2 })
        let original = offsets()
        #expect(original.count == 3)
        for index in 1...3 {
            host.rootView = page(index)
            window.title = "Page \(index)"
            window.displayIfNeeded()
            #expect(offsets() == original)
        }
    }

    @Test(arguments: Theme.Density.allCases, [false, true])
    func firstSidebarRowCentersOnPageHeaderBelowTheWindowControls(density: Theme.Density, hasTitleBar: Bool) throws {
        var rowFrame: CGRect?
        var commandCenter: CGFloat?
        let sidebar = SidebarList(selection: .constant(0), order: [0]) {
            SidebarRow(title: "First", systemImage: "circle", selected: true) {}
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("window"))
                } action: {
                    rowFrame = $0
                }
        }
        .theme { $0.density = .comfortable }
        let page = Page(title: Text("Collection")) {
            Color.clear.frame(width: 12, height: 12)
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .named("window")).midY
                } action: {
                    commandCenter = $0
                }
        } content: {
            Color.clear
        }
        let host = NSHostingView(
            rootView: Group {
                if hasTitleBar {
                    SidebarWindow {
                        sidebar
                    } titleBar: {
                        Color.clear
                    } content: {
                        page
                    }
                } else {
                    SidebarWindow {
                        sidebar
                    } content: {
                        page
                    }
                }
            }
            .coordinateSpace(.named("window"))
            .theme { $0.density = density })
        let window = hostingWindow()
        defer { window.close() }
        window.contentView = host
        window.orderBack(nil)
        try #require(layoutUntil(host) { rowFrame != nil && commandCenter != nil })
        let row = try #require(rowFrame)
        let header = try #require(commandCenter)
        #expect(row.minY >= Metrics.sidebarTop - 1)
        if hasTitleBar || header - row.height / 2 >= Metrics.sidebarTop {
            #expect(abs(row.midY - header) <= 1)
        }
    }

    @Test func floatingHeadersReserveRoomForScrollingContent() throws {
        var firstRowTop: CGFloat?
        var proxy: ScrollViewProxy?
        let rows = ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    Color.red.frame(height: 160)
                        .onGeometryChange(for: CGFloat.self) {
                            $0.frame(in: .global).minY
                        } action: {
                            firstRowTop = $0
                        }
                    Color.clear.frame(height: 400).id(1)
                }
            }
            .onAppear { proxy = reader }
        }
        func check(_ page: some View) throws {
            firstRowTop = nil
            proxy = nil
            let window = hostingWindow()
            defer { window.close() }
            let host = NSHostingView(rootView: page.frame(width: 220, height: 200))
            window.contentView = host
            window.orderBack(nil)
            try #require(layoutUntil(host) { firstRowTop != nil && proxy != nil })
            #expect(firstRowTop == Metrics.pageTop + Metrics.headerHeight + Metrics.barPadding)
            proxy?.scrollTo(1, anchor: .top)
            #expect(layoutUntil(host) { (firstRowTop ?? 0) < 0 })
        }
        try check(Page(title: Text("Collection")) { rows })
        try check(ListPage(commands: { EmptyView() }) { rows })
        try check(
            DrillPage(title: Text("Collection"), path: .constant([Int]()), subject: { Text($0, format: .number) }) {
                rows
            } detail: { _ in
                Color.clear
            })
    }

    private func accessibilityButton(_ label: String, in view: AnyObject) -> AnyObject? {
        accessibilityElement(in: view) { $0.accessibilityRole?() == .button && $0.accessibilityLabel?() == label }
    }

    private func accessibilityElement(in view: AnyObject, matching matches: (AnyObject) -> Bool) -> AnyObject? {
        if matches(view) { return view }
        let children = view.accessibilityChildrenInNavigationOrder?() ?? view.accessibilityChildren?() ?? []
        for child in children {
            if let match = accessibilityElement(in: child as AnyObject, matching: matches) { return match }
        }
        return nil
    }

    private func width(of content: some View) throws -> CGFloat {
        try #require(ImageRenderer(content: content).nsImage).size.width
    }

    private func hostingWindow(styleMask: NSWindow.StyleMask = .borderless) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 220, height: 200), styleMask: styleMask, backing: .buffered, defer: false)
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

private struct EnabledAccessory: View {
    @Environment(\.isEnabled) var enabled
    let changed: (Bool) -> Void

    var body: some View {
        Button("Accessory") {}
            .onChange(of: enabled, initial: true) { _, value in changed(value) }
    }
}

@Observable private final class ConfirmationTabs {
    var selection = 0
    var presented = false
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
