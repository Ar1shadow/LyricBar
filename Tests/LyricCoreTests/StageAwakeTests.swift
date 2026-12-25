import Foundation
import Testing
@testable import LyricCore

@Suite struct StageAwakeTests {
    static let start = Date(timeIntervalSince1970: 1_000_000)

    private func state(_ status: StageStatus, pausedAt: Date? = nil) -> StageState {
        var state = StageState.idle
        state.status = status
        state.clock = StageClock(position: 0, takenAt: Self.start, isPlaying: pausedAt == nil, confirmedAt: Self.start)
        state.pausedAt = pausedAt
        return state
    }

    private func keepsOn(_ state: StageState, isVisible: Bool = true, after seconds: TimeInterval = 0) -> Bool {
        StageAwake.keepsDisplayOn(isVisible: isVisible, state: state, now: Self.start.addingTimeInterval(seconds))
    }

    @Test func keepsDisplayOnWhilePlaying() {
        #expect(keepsOn(state(.lyrics), after: 3600))
        #expect(keepsOn(state(.titleOnly)))
        #expect(!keepsOn(state(.lyrics), isVisible: false))
    }

    @Test func letsDisplaySleepAfterALongPause() {
        #expect(keepsOn(state(.lyrics, pausedAt: Self.start), after: 599))
        #expect(!keepsOn(state(.lyrics, pausedAt: Self.start), after: 600))
    }

    @Test func letsDisplaySleepWithoutMusic() {
        #expect(!keepsOn(state(.idle)))
        #expect(!keepsOn(state(.permissionNeeded)))
    }

    @Test(arguments: [StageStatus.needle, .flip]) func aForgottenRecordLetsTheDisplaySleep(status: StageStatus) {
        #expect(keepsOn(state(status, pausedAt: Self.start), after: 540))
        #expect(!keepsOn(state(status, pausedAt: Self.start), after: 660))
    }
}
