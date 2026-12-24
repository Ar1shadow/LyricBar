import Foundation
import Testing
@testable import LyricCore

@Suite struct BeatDetectorTests {
    static let rate = 48_000.0

    /// Kick drums over a quiet chord and noise. The first kick comes after 0.3 s.
    private static func song(bpm: Double, seconds: Double, volume: Float = 1) -> (samples: [Float], kicks: [TimeInterval]) {
        let kicks = Array(stride(from: 0.3, to: seconds - 0.2, by: 60 / bpm))
        var random = SystemRandomNumberGenerator()
        var samples = (0..<Int(seconds * rate)).map { index in
            let time = Double(index) / rate
            let chord = [220, 277.18, 329.63].map { sin(2 * .pi * $0 * time) }.reduce(0, +) * 0.05
            return Float(chord + Double.random(in: -0.02...0.02, using: &random))
        }
        for kick in kicks {
            let start = Int(kick * rate)
            for index in 0..<Int(0.12 * rate) {
                let time = Double(index) / rate
                samples[start + index] += Float(0.6 * exp(-time / 0.04) * sin(2 * .pi * 60 * time))
            }
        }
        return (samples.map { $0 * volume }, kicks)
    }

    private static func beats(in samples: [Float], chunk: Int = 512) -> [TimeInterval] {
        var detector = BeatDetector(sampleRate: rate)
        return stride(from: 0, to: samples.count, by: chunk).flatMap {
            detector.process(Array(samples[$0..<min($0 + chunk, samples.count)]))
        }
    }

    private func expectKicksFound(bpm: Double, volume: Float) {
        let song = Self.song(bpm: bpm, seconds: 30, volume: volume)
        let kicks = song.kicks.filter { $0 > 3 }
        let beats = Self.beats(in: song.samples).filter { $0 > 2.9 }
        let found = kicks.filter { kick in beats.contains { abs($0 - kick) < 0.05 } }
        let extra = beats.filter { beat in !kicks.contains { abs($0 - beat) < 0.05 } }
        #expect(Double(found.count) >= 0.9 * Double(kicks.count))
        #expect(Double(extra.count) < 0.05 * Double(kicks.count))
    }

    @Test(arguments: [70.0, 100, 122, 160]) func findsKicks(bpm: Double) {
        expectKicksFound(bpm: bpm, volume: 1)
    }

    @Test func quietSongsStillCount() {
        expectKicksFound(bpm: 100, volume: 0.05)
    }

    @Test func chunkSizeDoesNotMatter() {
        let samples = Self.song(bpm: 122, seconds: 10).samples
        let whole = Self.beats(in: samples, chunk: samples.count)
        #expect(whole.count > 10)
        for chunk in [37, 512, 4800] {
            let beats = Self.beats(in: samples, chunk: chunk)
            #expect(beats.count == whole.count)
            #expect(zip(beats, whole).allSatisfy { abs($0 - $1) < 0.02 })
        }
    }

    @Test func silenceHasNoBeats() {
        var detector = BeatDetector(sampleRate: Self.rate)
        #expect(detector.process([Float](repeating: 0, count: 480_000)).isEmpty)
        #expect(abs(detector.silentFor - 10) < 0.1)
    }

    @Test func steadyBassHasNoBeats() {
        var detector = BeatDetector(sampleRate: Self.rate)
        let beats = detector.process((0..<480_000).map { Float(0.5 * sin(2 * .pi * 60 * Double($0) / Self.rate)) })
        #expect(beats.allSatisfy { $0 < 1 })
        #expect(detector.silentFor == 0)
    }
}
