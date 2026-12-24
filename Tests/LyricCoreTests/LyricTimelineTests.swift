import Foundation
import Testing
@testable import LyricCore

@Suite struct LyricTimelineTests {
    static let timeline = LyricTimeline(lines: [
        .init(time: 10, text: "甲"), .init(time: 20, text: "乙"), .init(time: 24, text: ""),
        .init(time: 27, text: "丙"), .init(time: 30, text: ""), .init(time: 40, text: "丁"), .init(time: 45, text: ""),
    ])

    @Test(arguments: [
        (0.0, nil, "甲"),     // intro
        (19.0, "甲", "乙"),   // a slow line is not an interlude
        (25.0, "乙", "丙"),   // blank, but only 3 s until the next line
        (31.0, nil, "丁"),    // blank with a 10 s gap
        (41.0, "丁", nil),
        (50.0, "丁", nil),    // a trailing blank keeps the last line
    ] as [(Double, String?, String?)])
    func frames(at time: Double, current: String?, next: String?) {
        #expect(Self.timeline.frame(at: time) == LyricFrame(current: current, next: next))
    }

    @Test func nextChangeIsStrictlyLater() {
        #expect(Self.timeline.nextChange(after: 10) == 20)
        #expect(Self.timeline.nextChange(after: 45) == nil)
    }

    @Test func exactlyFiveSecondsIsNotInterlude() {
        let timeline = LyricTimeline(lines: [
            .init(time: 1, text: "甲"), .init(time: 5, text: ""), .init(time: 10, text: "乙"),
        ])
        #expect(timeline.frame(at: 6) == LyricFrame(current: "甲", next: "乙"))
    }

    @Test func consecutiveBlanksCountFromTheFirst() {
        let timeline = LyricTimeline(lines: [
            .init(time: 1, text: "甲"), .init(time: 5, text: ""), .init(time: 9, text: ""), .init(time: 12, text: "乙"),
        ])
        #expect(timeline.frame(at: 10) == LyricFrame(current: nil, next: "乙"))
    }

    @Test func translationWithTheSameTimestampDoesNotReplaceTheOriginal() {
        let timeline = LyricTimeline(lines: [
            .init(time: 1, text: "原文"), .init(time: 1, text: "译文"), .init(time: 5, text: "下一句"),
        ])
        #expect(timeline.frame(at: 0) == LyricFrame(current: nil, next: "原文"))
        #expect(timeline.frame(at: 2) == LyricFrame(current: "原文", next: "下一句"))
    }

    @Test func emptyTimelineHasNoLines() {
        #expect(LyricTimeline(lines: []).frame(at: 3) == LyricFrame(current: nil, next: nil))
    }

    @Test func positionAdvancesOnlyWhilePlaying() {
        let start = Date(timeIntervalSince1970: 1000)
        let later = start.addingTimeInterval(5)
        let playing = PlayerSnapshot(track: nil, state: .playing, position: 12, takenAt: start)
        let paused = PlayerSnapshot(track: nil, state: .paused, position: 12, takenAt: start)
        #expect(playing.position(at: later) == 17)
        #expect(paused.position(at: later) == 12)
    }
}
