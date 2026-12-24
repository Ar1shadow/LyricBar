import Foundation

/// Counts only the time during which it runs, so a paused background goes on from where it stopped.
public struct FlowClock: Equatable, Sendable {
    private var counted: TimeInterval = 0
    private var startedAt: Date?

    public init() {}

    public mutating func run(at now: Date) {
        if startedAt == nil { startedAt = now }
    }

    public mutating func stop(at now: Date) {
        counted = elapsed(at: now)
        startedAt = nil
    }

    public func elapsed(at now: Date) -> TimeInterval {
        counted + (startedAt.map { max(now.timeIntervalSince($0), 0) } ?? 0)
    }
}
