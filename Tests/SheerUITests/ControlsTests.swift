import SwiftUI
import Testing

@testable import SheerUI

@MainActor
struct ControlsTests {
    @Test(arguments: [26, 30] as [CGFloat], [CapsuleButtonStyle.Weight.plain, .prominent, .ink])
    func capsuleHeightMatchesSize(height: CGFloat, weight: CapsuleButtonStyle.Weight) throws {
        let button = Button {
        } label: {
            Text(verbatim: "Continue")
        }
        .buttonStyle(CapsuleButtonStyle(weight: weight, size: height))
        #expect(try size(button).height == height)
    }

    @Test func capsuleConveniencesKeepTheirHeight() throws {
        let button = Button {
        } label: {
            Text(verbatim: "Continue")
        }
        #expect(try size(button.buttonStyle(.capsule)).height == Metrics.control)
        #expect(try size(button.buttonStyle(.prominentCapsule)).height == Metrics.control)
        #expect(try size(button.buttonStyle(.inkCapsule)).height == Metrics.control)
        #expect(try size(button.buttonStyle(.capsule(size: 26))).height == 26)
    }

    @Test(arguments: [false, true])
    func legacyCapsuleInitializerKeepsItsHeight(prominent: Bool) throws {
        let button = Button {
        } label: {
            Text(verbatim: "Continue")
        }
        .buttonStyle(CapsuleButtonStyle(prominent: prominent))
        #expect(try size(button).height == Metrics.control)
    }

    @Test func compactCapsuleUsesSmallerHorizontalPadding() throws {
        let button = Button {
        } label: {
            Text(verbatim: "Continue")
        }
        let compact = try size(button.buttonStyle(.capsule(size: 26)))
        let regular = try size(button.buttonStyle(.capsule))
        #expect(regular.width - compact.width == 8)
    }

    @Test(arguments: [26, 30] as [CGFloat])
    func tabsHeightMatchesSize(height: CGFloat) throws {
        let options = [(value: 0, title: Text(verbatim: "First")), (value: 1, title: Text(verbatim: "Second"))]
        let localizedOptions: [(value: Int, title: LocalizedStringKey)] = [(0, "First"), (1, "Second")]
        #expect(try size(CapsuleTabs(Text(verbatim: "View"), options: options, selection: .constant(0), size: height)).height == height)
        #expect(try size(CapsuleTabs("View", options: localizedOptions, selection: .constant(0), size: height)).height == height)
        #expect(try size(CapsuleTabs(options: options, selection: .constant(0), size: height)).height == height)
        #expect(try size(CapsuleTabs(options: localizedOptions, selection: .constant(0), size: height)).height == height)
    }

    @Test func legacyTabsInitializersKeepTheirHeight() throws {
        let options = [(value: 0, title: Text(verbatim: "First")), (value: 1, title: Text(verbatim: "Second"))]
        let localizedOptions: [(value: Int, title: LocalizedStringKey)] = [(0, "First"), (1, "Second")]
        #expect(try size(CapsuleTabs(options: options, selection: .constant(0))).height == Metrics.control)
        #expect(try size(CapsuleTabs(options: localizedOptions, selection: .constant(0))).height == Metrics.control)
    }

    @Test(arguments: [26, 30] as [CGFloat])
    func emptyTabsKeepTheirHeight(height: CGFloat) throws {
        let options: [(value: Int, title: Text)] = []
        #expect(try size(CapsuleTabs(options: options, selection: .constant(0), size: height)).height == height)
        #expect(try size(CapsuleTabs(Text(verbatim: "View"), options: options, selection: .constant(0), size: height)).height == height)
    }

    @Test func tabWidthsShareTheViewportAfterSpacing() {
        typealias Strip = TabStrip<Int, EmptyView>
        #expect(Strip.tabWidth(available: 500, count: 0, spacing: 4) == 0)
        #expect(Strip.tabWidth(available: 800, count: 1, spacing: 4) == 220)
        #expect(Strip.tabWidth(available: 508, count: 3, spacing: 5) == 166)
        #expect(Strip.tabWidth(available: 100, count: 3, spacing: 4) == 120)
    }

    @Test func capsuleTabsRenderCountsIncludingZero() throws {
        let title = Text(verbatim: "Open")
        func width(_ count: Int?) throws -> CGFloat {
            try size(CapsuleTabs(options: [(0, title, count)], selection: .constant(0))).width
        }
        let plain = try size(CapsuleTabs(options: [(0, title)], selection: .constant(0))).width
        #expect(try width(nil) == plain)
        #expect(try width(0) > plain)
        #expect(try width(12) > width(0))
        #expect(try width(12) == width(88))
    }

    @Test(arguments: Theme.Density.allCases)
    func explicitDimensionsStayFixedAcrossDensities(density: Theme.Density) throws {
        var theme = Theme.standard
        theme.density = density
        let search = CapsuleSearchField(prompt: "Find", text: .constant(""), width: Metrics.searchWidth)
        let chart = SampleChart(series: [], height: 96) { _ in "" }
        #expect(try size(search.theme(theme)).width == Metrics.searchWidth)
        #expect(try size(chart.frame(width: 240).theme(theme)).height == 96)
        let defaultSearch = CapsuleSearchField(prompt: "Find", text: .constant(""))
        let defaultChart = SampleChart(series: []) { _ in "" }
        #expect(try size(defaultSearch.theme(theme)).width == density.length(Metrics.searchWidth))
        let chartHeight: CGFloat =
            switch density {
            case .compact: 96
            case .regular: 160
            case .comfortable: 189
            }
        #expect(try size(defaultChart.frame(width: 240).theme(theme)).height == chartHeight)
    }

    @Test(arguments: Theme.Density.allCases)
    func windowHeaderReservesTheTrafficLightsAtEveryDensity(density: Theme.Density) throws {
        let header = PageHeader(title: "Page").fixedSize().theme { $0.density = density }
        let pageWidth = try size(header).width
        let windowWidth = try size(header.environment(\.detailInWindow, true)).width
        #expect(windowWidth - pageWidth == Metrics.windowHeaderInset - density.length(Metrics.pageInset))
    }

    private func size<Content: View>(_ content: Content) throws -> CGSize {
        try #require(ImageRenderer(content: content).nsImage).size
    }
}
