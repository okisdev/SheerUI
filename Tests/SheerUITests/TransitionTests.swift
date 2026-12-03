import SwiftUI
import Testing

@testable import SheerUI

@MainActor
struct TransitionTests {
    @Test func fadesAndSlidesRespectMotionSettings() {
        var motion = Theme.Motion()
        #expect(motion.fast(reduceMotion: false) == .easeOut(duration: 0.15))
        #expect(motion.fast(reduceMotion: true) == nil)
        #expect(motion.tabSlide(reduceMotion: false) == .easeOut(duration: 0.2))
        #expect(motion.tabSlide(reduceMotion: true) == nil)
        motion.fast = 0.07
        #expect(motion.fast(reduceMotion: false) == .easeOut(duration: 0.07))
        motion.fold = 0.8
        #expect(motion.tabSlide(reduceMotion: false) == .easeOut(duration: 0.3))
        motion.fold = 0
        #expect(motion.tabSlide(reduceMotion: false) == nil)
    }

    @Test func visitsSurviveReselectionAndReorderingUntilTheTabCloses() {
        var visited: Set<Int> = []
        func mounted(_ ids: [Int], selecting selection: Int) -> [Int] {
            let tabs = ids.map { (value: $0, title: Text($0, format: .number)) }
            let mounted = TabbedPage<Int, EmptyView>.mountedTabs(in: tabs, selection: selection, visited: visited).map(\.value)
            visited = Set(mounted)
            return mounted
        }

        #expect(mounted([1, 2, 3], selecting: 2) == [2])
        #expect(mounted([1, 2, 3], selecting: 1) == [1, 2])
        #expect(mounted([3, 2, 1], selecting: 2) == [2, 1])
        #expect(mounted([3, 1], selecting: 1) == [1])
        #expect(mounted([3, 2, 1], selecting: 1) == [1])
        #expect(mounted([], selecting: 1).isEmpty)
    }

    @Test(arguments: [false, true])
    func switchingPreservesSizeAndDimsTheDisplayedResult(isSwitching: Bool) throws {
        let result = Color.red.frame(width: 23, height: 37).switching(isSwitching)
        let image = try #require(ImageRenderer(content: result).cgImage)
        #expect(image.width == 23 && image.height == 37)
        let pixel = try #require(NSBitmapImageRep(cgImage: image).colorAt(x: 11, y: 18))
        #expect(abs(pixel.alphaComponent - (isSwitching ? 0.5 : 1)) < 0.01)
    }
}
