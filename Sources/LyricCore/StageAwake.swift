import Foundation

public enum StageAwake {
    /// A song left on pause for this long has been forgotten.
    static let longestPause: TimeInterval = 600

    public static func keepsDisplayOn(isVisible: Bool, state: StageState, now: Date) -> Bool {
        guard isVisible, state.status != .idle, state.status != .permissionNeeded else { return false }
        return state.pausedAt.map { now.timeIntervalSince($0) < longestPause } ?? true
    }
}
