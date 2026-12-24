import Foundation
import Testing
@testable import LyricCore

@Suite struct LineScrollTests {
    static let start = Date(timeIntervalSince1970: 1_000_000)

    static func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    @Test func restsBrieflyThenEndsBeforeTheNextLine() {
        var scroll = LineScroll()
        #expect(scroll.fraction(at: Self.at(0)) == 0)
        scroll.run(at: Self.at(0), until: Self.at(5))
        #expect(scroll.delay == 0.5)
        #expect(scroll.duration == 4)
        #expect(scroll.fraction(at: Self.at(0.4)) == 0)
        #expect(scroll.fraction(at: Self.at(2.5)) == 0.5)
        #expect(scroll.fraction(at: Self.at(9)) == 1)
    }

    @Test func pausingHoldsThePlaceAndResumingContinuesFromIt() {
        var scroll = LineScroll()
        scroll.run(at: Self.at(0), until: Self.at(5))
        scroll.stop(at: Self.at(2.5))
        #expect(scroll.fraction(at: Self.at(60)) == 0.5)
        // 2.5 s of the line are left, so it takes 2 s and keeps its half second at the end.
        scroll.run(at: Self.at(60), until: Self.at(62.5))
        #expect(scroll.delay == 0)
        #expect(scroll.duration == 2)
        #expect(scroll.fraction(at: Self.at(60)) == 0.5)
        #expect(scroll.fraction(at: Self.at(61)) == 0.75)
        #expect(scroll.fraction(at: Self.at(62)) == 1)
    }

    @Test func lineAlmostOverStillMovesForHalfASecond() {
        var scroll = LineScroll()
        scroll.run(at: Self.at(0), until: Self.at(0.2))
        #expect(scroll.duration == 0.5)
    }

    @Test func lastLineHasNoEnd() {
        var scroll = LineScroll()
        scroll.run(at: Self.at(0), until: nil)
        #expect(scroll.duration == 4)
    }
}
