import Foundation

/// Turns the drums that were heard into a steady pulse, and stays silent when there is none to be sure of.
/// Moving with every single drum would look like trembling, because many fall between the beats.
public struct BeatFollower: Equatable, Sendable {
    private struct Pulse: Equatable {
        let period: TimeInterval
        /// The time of one pulse close to the latest beat, in seconds since `origin`.
        let time: TimeInterval
        /// Pulses an even number of periods away from this one may light up when the song is fast.
        let litTime: TimeInterval
    }

    private static let memory: TimeInterval = 8
    private static let fewest = 8
    private static let patience: TimeInterval = 3
    private static let periods = stride(from: 0.36, through: 1, by: 0.002)
    /// At most two flashes of light per second.
    private static let shortestLight = 0.5

    private let delay: TimeInterval
    private var songStart: Date?
    private var origin: Date?
    private var beats: [TimeInterval] = []
    private var period: TimeInterval?
    private var pulse: Pulse?

    /// `delay` is how much later the speaker plays what was heard, for example over AirPlay.
    public init(delay: TimeInterval) {
        self.delay = delay
    }

    /// Call whenever the player was read. After a jump within the song, earlier beats say nothing about the coming ones,
    /// and moving next to the beat would look worse than not moving with it.
    public mutating func song(startedAt start: Date) {
        if let songStart, abs(start.timeIntervalSince(songStart)) > 0.2 { self = BeatFollower(delay: delay) }
        songStart = start
    }

    public mutating func add(_ beat: Date) {
        let origin = origin ?? beat
        self.origin = origin
        let time = beat.timeIntervalSince(origin)
        if let last = beats.last, time <= last || time - last > Self.patience {
            (beats, period, pulse) = ([], nil, nil)
        }
        beats.append(time)
        beats.removeAll { $0 <= time - Self.memory }
        findPulse(latest: time)
    }

    /// 1 on the beat, falling quickly after it. nil when no beat can be trusted.
    public func pulse(at now: Date) -> Double? {
        guard let pulse, let since = sinceBeat(at: now, every: 1) else { return nil }
        // Starts to rise just before the beat, which is known in advance, so that nothing jumps within one frame.
        let rise = 0.045
        return max(exp(-since / 0.1), 1 - (pulse.period - since) / rise)
    }

    /// How bright the background is, from 0 to 1. Rises and falls softly, and skips every other beat of a fast song.
    public func light(at now: Date) -> Double {
        guard let pulse, let since = sinceBeat(at: now, every: pulse.period < Self.shortestLight ? 2 : 1) else { return 0 }
        let rise = 0.08
        return since < rise ? since / rise : exp(-(since - rise) / 0.18)
    }

    private func sinceBeat(at now: Date, every step: Double) -> TimeInterval? {
        guard let pulse, let origin, let last = beats.last else { return nil }
        let time = now.timeIntervalSince(origin) - delay
        guard time - last <= Self.patience else { return nil }
        let length = pulse.period * step
        let since = (time - (step == 1 ? pulse.time : pulse.litTime)).truncatingRemainder(dividingBy: length)
        return since < 0 ? since + length : since
    }

    // MARK: Finding the pulse

    private mutating func findPulse(latest: TimeInterval) {
        guard beats.count >= Self.fewest else { return pulse = nil }
        let ages = beats.map { $0 - latest }
        var best = (score: 0.0, period: 0.0, phase: 0.0, hits: 0.0, order: 0.0)
        for candidate in Self.periods {
            let (strength, phase) = Self.alignment(of: ages, to: candidate)
            // Drums between the beats still fall on halves and quarters of a beat.
            let order = strength + 0.6 * Self.alignment(of: ages, to: candidate / 2).strength
                + 0.4 * Self.alignment(of: ages, to: candidate / 4).strength
            let hits = Self.share(ofPulsesHitBy: ages, period: candidate, phase: phase)
            // Holds on to the speed found so far when another one fits about as well.
            let isSame = period.map { abs(candidate - $0) < 0.03 * $0 } ?? false
            let score = order * hits * (isSame ? 1.1 : 1)
            if score > best.score { best = (score, candidate, phase, hits, order) }
        }
        period = best.period
        // Easier to keep than to win, so that lyrics do not switch back and forth between two ways of moving.
        let isTrusted = pulse == nil ? best.hits >= 0.75 && best.order >= 1.2 : best.hits >= 0.6 && best.order >= 1.05
        guard isTrusted else { return pulse = nil }

        let time = latest + best.phase
        var litTime = time
        if let pulse {
            let steps = ((time - pulse.litTime) / best.period).rounded()
            if !steps.truncatingRemainder(dividingBy: 2).isZero { litTime -= best.period }
        }
        pulse = Pulse(period: best.period, time: time, litTime: litTime)
    }

    /// How well beats fit an even pulse, from 0 to 1, and when that pulse comes closest to time 0.
    private static func alignment(of beats: [TimeInterval], to period: TimeInterval) -> (strength: Double, phase: TimeInterval) {
        var x = 0.0, y = 0.0
        for beat in beats {
            let angle = 2 * .pi * beat / period
            x += cos(angle)
            y += sin(angle)
        }
        return ((x * x + y * y).squareRoot() / Double(beats.count), atan2(y, x) / (2 * .pi) * period)
    }

    private static func share(ofPulsesHitBy beats: [TimeInterval], period: TimeInterval, phase: TimeInterval) -> Double {
        let tolerance = 0.07
        let first = Int(((beats[0] - phase - tolerance) / period).rounded(.up)), last = Int(((tolerance - phase) / period).rounded(.down))
        guard first <= last else { return 0 }
        let hits = (first...last).count { index in
            let time = phase + Double(index) * period
            return beats.contains { abs($0 - time) < tolerance }
        }
        return Double(hits) / Double(last - first + 1)
    }
}
