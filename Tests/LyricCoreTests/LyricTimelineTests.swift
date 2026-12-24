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

    @Test func stageLinesKeepTheSameEndForTheWholeLine() {
        for time in [20.0, 23.9, 24.5, 26.9] {   // the blank at 24 is not an interlude
            #expect(Self.timeline.stageLines(at: time) == StageLines(
                previous: TimedLine(text: "甲", start: 10, end: 20), current: TimedLine(text: "乙", start: 20, end: 27), next: "丙"))
        }
    }

    @Test func stageLinesInAnInterlude() {
        #expect(Self.timeline.stageLines(at: 32) == StageLines(
            previous: TimedLine(text: "丙", start: 27, end: 30), current: nil, next: "丁"))
    }

    @Test func lastLineHasNoEnd() {
        #expect(Self.timeline.stageLines(at: 50) == StageLines(
            previous: TimedLine(text: "丙", start: 27, end: 30), current: TimedLine(text: "丁", start: 40, end: nil), next: nil))
    }

    @Test func nothingBeforeTheFirstLine() {
        #expect(Self.timeline.stageLines(at: 5) == StageLines(previous: nil, current: nil, next: "甲"))
        #expect(LyricTimeline(lines: []).stageLines(at: 5) == StageLines(previous: nil, current: nil, next: nil))
    }

    @Test func sameTimestampTranslationIsNotTheNextStart() {
        let timeline = LyricTimeline(lines: [
            .init(time: 10, text: "原文"), .init(time: 10, text: "译文"),
            .init(time: 14, text: "下一句"), .init(time: 14, text: "下一句的译文"), .init(time: 18, text: "第三句"),
        ])
        #expect(timeline.stageLines(at: 12) == StageLines(
            previous: nil, current: TimedLine(text: "原文", start: 10, end: 14), next: "下一句"))
        #expect(timeline.stageLines(at: 19).previous == TimedLine(text: "下一句", start: 14, end: 18))
    }

    @Test func stageLinesAgreeWithTheFrame() {
        for time in stride(from: 0.0, through: 50, by: 0.5) {
            let lines = Self.timeline.stageLines(at: time), frame = Self.timeline.frame(at: time)
            #expect(lines.current?.text == frame.current && lines.next == frame.next)
        }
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
