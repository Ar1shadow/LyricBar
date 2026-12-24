import Foundation

/// How far a line that is too long has scrolled, from 0 at its beginning to 1 at its end.
public struct LineScroll: Sendable {
    private static let rest: TimeInterval = 0.5
    /// Used when nothing follows the line, so nothing says how long it lasts.
    private static let defaultLength: TimeInterval = 5

    /// How long the running scroll waits before it moves.
    public private(set) var delay: TimeInterval = 0
    /// How long the running scroll takes to reach the end once it moves.
    public private(set) var duration: TimeInterval = 0

    private var origin = 0.0
    /// nil while the scroll holds its place.
    private var movesAt: Date?

    public init() {}

    /// Scrolls on from the current place, arriving shortly before `end`.
    public mutating func run(at now: Date, until end: Date?) {
        origin = fraction(at: now)
        delay = origin == 0 ? Self.rest : 0
        let remaining = end?.timeIntervalSince(now) ?? Self.defaultLength
        duration = max(remaining - delay - Self.rest, 0.5)
        movesAt = now.addingTimeInterval(delay)
    }

    public mutating func stop(at now: Date) {
        origin = fraction(at: now)
        movesAt = nil
    }

    public func fraction(at now: Date) -> Double {
        guard let movesAt else { return origin }
        let progress = min(max(now.timeIntervalSince(movesAt) / duration, 0), 1)
        return origin + (1 - origin) * progress
    }
}
