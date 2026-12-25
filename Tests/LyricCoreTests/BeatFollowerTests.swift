import Foundation
import Testing
@testable import LyricCore

@Suite struct BeatFollowerTests {
    static let start = Date(timeIntervalSince1970: 1_000_000)

    private func at(_ seconds: TimeInterval) -> Date { Self.start.addingTimeInterval(seconds) }

    private func follower(_ beats: [TimeInterval], delay: TimeInterval = 0) -> BeatFollower {
        var follower = BeatFollower(delay: delay)
        for beat in beats { follower.add(at(beat)) }
        return follower
    }

    private func even(_ gap: TimeInterval, _ count: Int) -> [TimeInterval] { (0..<count).map { Double($0) * gap } }

    @Test func needsSeveralBeatsFirst() throws {
        #expect(follower(even(0.6, 3)).pulse(at: at(1.2)) == nil)
        let ready = follower(even(0.6, 8))
        #expect(try #require(ready.pulse(at: at(4.205))) > 0.9)
        #expect(try #require(ready.pulse(at: at(4.53))) < 0.1)
    }

    @Test func startsAgainWhenTheSongJumps() {
        var follower = BeatFollower(delay: 0.2)
        follower.song(startedAt: at(0))
        for beat in even(0.6, 40) { follower.add(at(beat)) }
        // Small corrections of the clock are no jump.
        follower.song(startedAt: at(0.05))
        #expect(follower.pulse(at: at(23.5)) != nil)
        follower.song(startedAt: at(-0.25))
        #expect(follower.pulse(at: at(23.5)) == nil)
    }

    @Test(arguments: [0.366, 0.5, 0.6, 0.857]) func expectsTheNextBeat(gap: TimeInterval) throws {
        let beats = even(gap, 20)
        let next = beats.last! + gap
        #expect(try #require(follower(beats).pulse(at: at(next + 0.02))) > 0.7)
        #expect(try #require(follower(beats).pulse(at: at(next - 0.05))) < 0.1)
    }

    @Test func ignoresDrumsBetweenTheBeats() throws {
        // Every second and third beat has another drum halfway to the next one.
        var beats: [TimeInterval] = []
        for index in 0..<24 {
            let beat = Double(index) * 0.5
            beats.append(beat)
            if index % 3 != 0 { beats.append(beat + 0.25) }
        }
        let follower = follower(beats)
        #expect(try #require(follower.pulse(at: at(12.02))) > 0.7)
        #expect(try #require(follower.pulse(at: at(12.27))) < 0.15)
    }

    @Test func irregularBeatsAreNotTrusted() {
        var beats = [0.0]
        for gap in [0.3, 1.1, 0.4, 0.9, 0.62, 0.35, 0.8, 0.47, 1.05, 0.7, 0.33, 0.95, 0.55] { beats.append(beats.last! + gap) }
        for count in 8...beats.count {
            #expect(follower(Array(beats.prefix(count))).pulse(at: at(beats[count - 1])) == nil)
        }
    }

    @Test func givesUpWhenBeatsStop() {
        let follower = follower(even(0.5, 12))
        #expect(follower.pulse(at: at(5.5 + 2.9)) != nil)
        #expect(follower.pulse(at: at(5.5 + 3.1)) == nil)
        #expect(follower.light(at: at(5.5 + 3.1)) == 0)
    }

    @Test func waitsForTheSpeaker() throws {
        let follower = follower(even(0.8, 10), delay: 2.4 - 0.4)
        // Heard at 7.2 s, so it leaves the speaker at 9.2 s.
        #expect(try #require(follower.pulse(at: at(9.205))) > 0.9)
        #expect(try #require(follower.pulse(at: at(9.6))) < 0.1)
    }

    @Test(arguments: [(100.0, 1), (122, 2), (160, 2)]) func lightsAtMostTwicePerSecond(bpm: Double, every: Int) {
        let gap = 60 / bpm
        var follower = BeatFollower(delay: 0)
        var lit: [Int] = []
        for beat in 0..<40 {
            follower.add(at(Double(beat) * gap))
            let peak = (0..<20).map { follower.light(at: at((Double(beat) + Double($0) / 20) * gap)) }.max()!
            if beat >= 20, peak > 0.8 { lit.append(beat) }
        }
        #expect(lit.count == 20 / every)
        #expect(zip(lit.dropFirst(), lit).allSatisfy { $0 - $1 == every })
    }
}
