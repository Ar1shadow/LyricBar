import Foundation
import Testing
@testable import LyricCore

@Suite struct StageStateTests {
    func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: 1000 + seconds) }

    @Test func clockRunsOnlyWhilePlaying() {
        let playing = StageClock(position: 30, takenAt: at(0), isPlaying: true, confirmedAt: at(0))
        let paused = StageClock(position: 30, takenAt: at(0), isPlaying: false, confirmedAt: at(0))
        #expect(playing.time(at: at(2)) == 32)
        #expect(paused.time(at: at(2)) == 30)
    }

    @Test func clockStopsWithoutConfirmation() {
        let clock = StageClock(position: 30, takenAt: at(0), isPlaying: true, confirmedAt: at(4))
        #expect(clock.time(at: at(14)) == 44)
        #expect(clock.time(at: at(20)) == 44)
    }

    @Test func clockFollowsTheSpeed() {
        let clock = StageClock(position: 30, takenAt: at(0), isPlaying: true, confirmedAt: at(0), rate: 1.01)
        #expect(abs(clock.time(at: at(5)) - 35.05) < 0.0001)
    }

    @Test func flowPausesAndContinues() {
        var flow = FlowClock()
        #expect(flow.elapsed(at: at(0)) == 0)
        flow.run(at: at(0))
        #expect(flow.elapsed(at: at(2)) == 2)
        flow.stop(at: at(3))
        #expect(flow.elapsed(at: at(9)) == 3)
        flow.run(at: at(10))
        flow.run(at: at(11))   // running already, so nothing changes
        #expect(flow.elapsed(at: at(12)) == 5)
    }

    @Test func coversCompareById() {
        #expect(StageCover(id: 1, data: Data([1])) == StageCover(id: 1, data: nil))
        #expect(StageCover(id: 1, data: nil) != StageCover(id: 2, data: nil))
    }
}
