import Foundation

/// Finds drum beats as sudden rises of the bass. Everything is relative to the last moments, so volume does not matter.
public struct BeatDetector: Sendable {
    private static let hop = 0.01
    private static let bassLimit = 150.0
    /// Samples quieter than this count as silence.
    private static let silence: Float = 1e-5
    private static let shortestGap: TimeInterval = 0.25
    /// Hops that one level covers. Shorter windows would see single waves of the bass instead of its loudness.
    private static let window = 4
    /// Hops over which a rise is measured, about as long as the attack of a drum.
    private static let attack = 3
    private static let memory = 150
    private static let warmUp = 50

    private let hopSize: Int
    private var filters: [LowPass]
    private var energy = 0.0
    private var peak: Float = 0
    private var count = 0
    private var hops = 0
    private var energies: [Double] = []
    private var levels: [Double] = []
    private var rises: [Double] = []
    private var lastBeat = -Double.infinity

    /// How long there has been no sound at all.
    public private(set) var silentFor: TimeInterval = 0

    public init(sampleRate: Double) {
        hopSize = max(Int(sampleRate * Self.hop), 1)
        filters = Array(repeating: LowPass(cutoff: Self.bassLimit, sampleRate: sampleRate), count: 2)
        self.sampleRate = sampleRate
    }

    private let sampleRate: Double

    /// Takes mono sound in pieces of any length. Returns the new beats, in seconds since the first piece.
    public mutating func process(_ samples: [Float]) -> [TimeInterval] {
        var beats: [TimeInterval] = []
        for sample in samples {
            var bass = Double(sample)
            for index in filters.indices { bass = filters[index].process(bass) }
            energy += bass * bass
            peak = max(peak, abs(sample))
            count += 1
            if count == hopSize, let beat = finishHop() { beats.append(beat) }
        }
        return beats
    }

    private mutating func finishHop() -> TimeInterval? {
        hops += 1
        silentFor = peak < Self.silence ? silentFor + Double(hopSize) / sampleRate : 0
        Self.append(energy / Double(hopSize), to: &energies, limit: Self.window)
        energy = 0
        peak = 0
        count = 0

        let level = (energies.reduce(0, +) / Double(energies.count)).squareRoot()
        let rise = max(level - (levels.count >= Self.attack ? levels[levels.count - Self.attack] : 0), 0)
        defer {
            Self.append(level, to: &levels, limit: Self.memory)
            Self.append(rise, to: &rises, limit: Self.memory)
        }
        guard rises.count >= Self.warmUp else { return nil }

        let mean = rises.reduce(0, +) / Double(rises.count)
        let deviation = (rises.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(rises.count)).squareRoot()
        let loudness = levels.reduce(0, +) / Double(levels.count)
        // The second test keeps the tiny ripples of a steady tone from counting.
        guard rise > mean + 1.5 * deviation, rise > 0.2 * loudness, rise > Double(Self.silence) else { return nil }
        // By now the window is about half filled with the drum.
        let time = Double(hops * hopSize) / sampleRate - 0.02
        guard time - lastBeat >= Self.shortestGap else { return nil }
        lastBeat = time
        return time
    }

    private static func append(_ value: Double, to values: inout [Double], limit: Int) {
        if values.count == limit { values.removeFirst() }
        values.append(value)
    }
}

/// A second-order Butterworth low-pass filter.
private struct LowPass: Sendable {
    private let b0, b1, a1, a2: Double
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    init(cutoff: Double, sampleRate: Double) {
        let angle = 2 * Double.pi * cutoff / sampleRate
        let alpha = sin(angle) / 2.squareRoot()
        let a0 = 1 + alpha
        b0 = (1 - cos(angle)) / 2 / a0
        b1 = (1 - cos(angle)) / a0
        a1 = -2 * cos(angle) / a0
        a2 = (1 - alpha) / a0
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * (x + x2) + b1 * x1 - a1 * y1 - a2 * y2
        (x2, x1, y2, y1) = (x1, x, y1, y)
        return y
    }
}
