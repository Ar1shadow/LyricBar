import Foundation
import Testing
@testable import LyricCore

@Suite struct LineTimingTests {
    /// A line that starts at 100 seconds.
    func timing(_ words: Int, _ length: Double?, _ style: MotionStyle) -> LineTiming {
        LineTiming(line: TimedLine(text: "", start: 100, end: length.map { 100 + $0 }), wordCount: words, style: style)
    }

    @Test func shortLineSpeedsUp() {
        let line = timing(10, 3, .jazz)
        #expect(abs(line.appears(9) - 101.62) < 0.001)
        #expect(abs(line.enterDuration - 0.63) < 0.001)
    }

    @Test func longLineKeepsItsPace() {
        let line = timing(5, 6, .jazz)
        #expect(abs(line.appears(4) - 101.8) < 0.001)
        #expect(line.enterDuration == 1.5)
    }

    @Test func lastLineTakesPointThreeSecondsPerWord() {
        let line = timing(4, nil, .folk)
        #expect(abs(line.appears(3) - 100.9) < 0.001)
        #expect(line.enterDuration == 0.9)
        #expect(line.leave(0, at: 500, nextLength: nil) == 0)
    }

    @Test(arguments: MotionStyle.allCases, [0.1, 1.5, 3, 6, 40]) func isReadableInTime(style: MotionStyle, length: Double) {
        for words in [1, 7, 30] {
            let line = timing(words, length, style)
            #expect(line.enter(words - 1, at: 100 + 0.75 * length + 0.0001) == 1)
            // The line after it lasts 2 seconds.
            let gone = 100 + length + 0.25 * 2 + 0.0001
            #expect((0..<words).allSatisfy { line.leave($0, at: gone, nextLength: 2) == 1 })
            #expect((0..<words).allSatisfy { line.leave($0, at: 100 + length, nextLength: 2) == 0 })
        }
    }

    @Test func leavingBeforeAnInterludeTakesItsTime() {
        let line = timing(2, 4, .jazz)
        #expect(line.leave(0, at: 105, nextLength: nil) < 1)
        #expect(line.leave(1, at: 104 + 1.9 + 0.045 + 0.0001, nextLength: nil) == 1)
        #expect(line.leaveEnds(nextLength: nil).map { abs($0 - 105.945) < 0.001 } == true)
    }

    @Test func rewindsWithTheSong() {
        let line = timing(5, 6, .dance)
        #expect(line.enter(4, at: 105) == 1)
        #expect(line.enter(4, at: 100.5) == 0)
    }

    @Test(arguments: MotionStyle.allCases) func survivesLinesWithoutLength(style: MotionStyle) {
        for line in [timing(5, 0, style), timing(0, 3, style), timing(0, 0, style)] {
            for time in [99.0, 100, 101] {
                #expect((0...1).contains(line.enter(0, at: time)))
                #expect((0...1).contains(line.leave(0, at: time, nextLength: 0)))
            }
        }
    }
}
