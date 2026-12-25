import Foundation

/// Where a record is, worked out from the moment the needle dropped. Nothing listens to the turntable.
/// Time always comes from the caller, and a deck that was left alone catches up on the next call.
public struct RecordDeck: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        /// The needle has not dropped yet.
        case waiting
        case playing
        case paused
        /// The side is over. The current song is the first of the next side.
        case flipping
        case finished
    }

    public static let speeds = 0.99...1.01

    private enum Rule {
        /// How far lyrics may be moved back before the first song, for someone who pressed the key too early.
        static let earliest: TimeInterval = -15
        /// Going back this soon means the song before.
        static let restart: TimeInterval = 3
        /// A record that was turned over without telling is this far into the next song at most.
        static let turning: TimeInterval = 180
        /// Until then a correction only makes up for a needle that dropped a little earlier or later than the key.
        static let settling: TimeInterval = 120
        /// Presses closer together than this are one correction.
        static let hurry: TimeInterval = 10
        /// Over a shorter time, half a second would look like a wrong speed.
        static let shortestMeasurement: TimeInterval = 180
        /// No turntable is this far off, so the user is looking for the right place.
        static let largestDeviation = 0.015
    }

    private struct Correction: Equatable {
        var total: TimeInterval
        var lastPress: Date
    }

    /// What was corrected since `start`, while the deck ran at `speed`.
    private struct Measurement: Equatable {
        var start: Date
        var speed: Double
        var corrections: [Correction] = []
        var learnedAt: Date?
    }

    public private(set) var phase = Phase.waiting
    /// Songs that begin another side.
    public private(set) var flips: Set<Int>
    /// 1.005 for a turntable that is 0.5% too fast.
    public private(set) var speed: Double
    /// All corrections since the needle dropped.
    public private(set) var nudged: TimeInterval = 0
    /// Since when nothing moves.
    public private(set) var stoppedAt: Date?

    private let durations: [TimeInterval]
    private var track: Int
    private var position: TimeInterval = 0
    private var date: Date
    /// The song this side began with.
    private var first: Int
    /// The deck went on to this song by itself.
    private var hasArrived = false
    private var startedAt: Date
    private var measurement: Measurement

    /// `durations` must not be empty.
    public init(durations: [TimeInterval], flips: Set<Int>, start: Int, speed: Double, now: Date) {
        self.durations = durations
        self.flips = flips.filter { $0 > 0 && $0 < durations.count }
        self.speed = min(max(speed, Self.speeds.lowerBound), Self.speeds.upperBound)
        track = min(max(start, 0), durations.count - 1)
        first = track
        date = now
        stoppedAt = now
        startedAt = now
        measurement = Measurement(start: now, speed: self.speed)
    }

    // MARK: Reading

    /// The position is negative before the first song begins.
    public func place(at now: Date) -> (track: Int, position: TimeInterval) {
        var deck = self
        deck.advance(to: now)
        return (deck.track, deck.position)
    }

    public func nextBoundary(after now: Date) -> Date? {
        var deck = self
        deck.advance(to: now)
        guard deck.phase == .playing else { return nil }
        return now.addingTimeInterval((durations[deck.track] - deck.position) / speed)
    }

    /// The deck went on by itself and may have done so while the record was being turned over.
    public func suggestsRestart(at now: Date) -> Bool {
        var deck = self
        deck.advance(to: now)
        return deck.hasArrived && deck.position < Rule.turning && (deck.phase == .playing || deck.phase == .paused)
    }

    // MARK: Moving

    public mutating func advance(to now: Date) {
        guard phase == .playing else { return }
        position += now.timeIntervalSince(date) * speed
        date = now
        while position >= durations[track] {
            position -= durations[track]
            let boundary = now.addingTimeInterval(-position / speed)
            guard track + 1 < durations.count else {
                position = durations[track]
                return stop(.finished, at: boundary)
            }
            track += 1
            hasArrived = true
            if flips.contains(track) {
                position = 0
                return stop(.flipping, at: boundary)
            }
        }
    }

    public mutating func playPause(at now: Date) {
        advance(to: now)
        switch phase {
        case .waiting, .flipping: start(track, at: now)
        case .playing: stop(.paused, at: now)
        case .paused: resume(at: now)
        case .finished: break
        }
    }

    /// For a Mac that goes to sleep.
    public mutating func pause(at now: Date) {
        advance(to: now)
        if phase == .playing { stop(.paused, at: now) }
    }

    /// The next song starts now. At the end of a side: the side goes on, so the mark was wrong.
    public mutating func next(at now: Date) {
        advance(to: now)
        switch phase {
        case .waiting: select(min(track + 1, durations.count - 1))
        case .playing, .paused:
            if track + 1 < durations.count { start(track + 1, at: now) }
        case .flipping:
            flips.remove(track)
            phase = .playing
            date = stoppedAt ?? now
            stoppedAt = nil
            advance(to: now)
        case .finished: break
        }
    }

    /// This song starts now, or the one before when this one has only just begun.
    public mutating func previous(at now: Date) {
        advance(to: now)
        switch phase {
        case .waiting: select(max(track - 1, 0))
        case .flipping:
            phase = .waiting
            select(max(track - 1, 0))
        case .playing, .paused:
            if position <= Rule.restart { return start(max(track - 1, 0), at: now) }
            if suggestsRestart(at: now) { flips.insert(track) }
            start(track, at: now)
        case .finished: break
        }
    }

    public mutating func toggleFlip(at track: Int) {
        guard track > 0, track < durations.count else { return }
        flips.formSymmetricDifference([track])
    }

    /// Shows the lyrics this much earlier from now on.
    public mutating func nudge(by delta: TimeInterval, at now: Date) {
        advance(to: now)
        guard phase == .playing || phase == .paused else { return }
        position += delta
        nudged += delta
        while position < 0, track > first {
            track -= 1
            position += durations[track]
        }
        position = max(position, Rule.earliest)
        guard phase == .playing else { return }
        learn(from: delta, at: now)
        advance(to: now)
    }

    private mutating func select(_ track: Int) {
        self.track = track
        first = track
        position = 0
        hasArrived = false
    }

    private mutating func start(_ track: Int, at now: Date) {
        if phase == .waiting || phase == .flipping { nudged = 0 }
        select(track)
        resume(at: now)
    }

    private mutating func resume(at now: Date) {
        phase = .playing
        date = now
        stoppedAt = nil
        startedAt = now
        measurement = Measurement(start: now, speed: speed)
    }

    private mutating func stop(_ phase: Phase, at now: Date) {
        self.phase = phase
        date = now
        stoppedAt = now
    }

    // MARK: Learning the speed of the turntable

    /// A correction says how far the turntable ran ahead since the measurement began.
    /// One alone proves nothing, because the lyrics of a single song may be off.
    private mutating func learn(from delta: TimeInterval, at now: Date) {
        guard now.timeIntervalSince(startedAt) > Rule.settling else {
            measurement = Measurement(start: now, speed: speed)
            return
        }
        if let last = measurement.corrections.last, now.timeIntervalSince(last.lastPress) < Rule.hurry {
            measurement.corrections[measurement.corrections.count - 1] = Correction(total: last.total + delta, lastPress: now)
        } else {
            if let learnedAt = measurement.learnedAt { measurement = Measurement(start: learnedAt, speed: speed) }
            measurement.corrections.append(Correction(total: delta, lastPress: now))
        }

        let elapsed = now.timeIntervalSince(measurement.start)
        let total = measurement.corrections.reduce(0) { $0 + $1.total }
        guard abs(total) <= Rule.largestDeviation * elapsed else {
            speed = measurement.speed
            measurement = Measurement(start: now, speed: speed)
            return
        }
        let latest = measurement.corrections.suffix(2)
        if latest.count == 2, latest.allSatisfy({ $0.total > 0 }) || latest.allSatisfy({ $0.total < 0 }),
           elapsed >= Rule.shortestMeasurement {
            speed = min(max(measurement.speed + total / elapsed, Self.speeds.lowerBound), Self.speeds.upperBound)
            measurement.learnedAt = now
        } else {
            // The user took back what had taught the speed.
            speed = measurement.speed
            measurement.learnedAt = nil
        }
    }

    // MARK: Guessing the sides

    /// Records say nowhere where a side ends, but sides are about equally long.
    public static func guessedFlips(durations: [TimeInterval], discs: [Int]) -> Set<Int> {
        var flips: Set<Int> = []
        var begin = 0
        while begin < durations.count {
            let end = (begin..<durations.count).first { discs[$0] != discs[begin] } ?? durations.count
            if begin > 0 { flips.insert(begin) }
            let total = durations[begin..<end].reduce(0, +)
            if end - begin >= 4, total >= 25 * 60 {
                var elapsed = 0.0, best = (distance: total, song: begin)
                for song in begin..<end {
                    if abs(elapsed - total / 2) < best.distance { best = (abs(elapsed - total / 2), song) }
                    elapsed += durations[song]
                }
                flips.insert(best.song)
            }
            begin = end
        }
        return flips
    }
}
