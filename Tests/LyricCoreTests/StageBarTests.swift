import Foundation
import Testing
@testable import LyricCore

@Suite struct StageBarTests {
    private let start = Date(timeIntervalSince1970: 0)
    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    @Test func opensOnlyWhenAsked() {
        var bar = StageBar()
        bar.use(now: start)
        #expect(!bar.isOpen)
        #expect(bar.closesAt == nil)
        bar.toggle(now: start)
        #expect(bar.isOpen)
        #expect(bar.closesAt == at(5))
        bar.toggle(now: at(1))
        #expect(!bar.isOpen)
        #expect(bar.closesAt == nil)
    }

    @Test func staysWhileItIsUsed() {
        var bar = StageBar()
        bar.toggle(now: start)
        bar.use(now: at(3))
        #expect(bar.closesAt == at(8))
    }

    @Test func waitsForAnOpenMenu() {
        var bar = StageBar()
        bar.toggle(now: start)
        bar.menuOpened()
        #expect(bar.closesAt == nil)
        bar.use(now: at(4))
        #expect(bar.closesAt == nil)
        bar.menuClosed(now: at(20))
        #expect(bar.closesAt == at(25))
    }

    @Test func aMenuElsewhereDoesNotOpenIt() {
        var bar = StageBar()
        bar.menuOpened()
        bar.menuClosed(now: start)
        #expect(!bar.isOpen)
        #expect(bar.closesAt == nil)
    }
}
