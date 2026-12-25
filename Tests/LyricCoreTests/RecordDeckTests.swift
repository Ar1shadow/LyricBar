import Foundation
import Testing
@testable import LyricCore

@Suite struct RecordDeckTests {
    private static let songs: [TimeInterval] = [100, 200, 150]

    private func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: 1_000_000 + seconds) }

    /// Needle dropped at 0.
    private func playing(_ durations: [TimeInterval] = songs, flips: Set<Int> = [], start: Int = 0, speed: Double = 1) -> RecordDeck {
        var deck = RecordDeck(durations: durations, flips: flips, start: start, speed: speed, now: at(-5))
        deck.playPause(at: at(0))
        return deck
    }

    private func expect(_ deck: RecordDeck, at seconds: TimeInterval, _ track: Int, _ position: TimeInterval,
                        _ location: SourceLocation = #_sourceLocation) {
        let place = deck.place(at: at(seconds))
        #expect(place.track == track, sourceLocation: location)
        #expect(abs(place.position - position) < 0.001, "\(place.position)", sourceLocation: location)
    }

    // MARK: Time

    @Test func startsWithOneKeyAndRunsThroughTheSide() {
        var deck = RecordDeck(durations: Self.songs, flips: [], start: 0, speed: 1, now: at(-5))
        #expect(deck.phase == .waiting)
        #expect(deck.stoppedAt == at(-5))
        #expect(deck.nextBoundary(after: at(-1)) == nil)
        expect(deck, at: -1, 0, 0)
        deck.playPause(at: at(0))
        #expect(deck.phase == .playing)
        #expect(deck.stoppedAt == nil)
        expect(deck, at: 40, 0, 40)
        #expect(deck.nextBoundary(after: at(40)) == at(100))
        deck.advance(to: at(350))
        expect(deck, at: 350, 2, 50)
    }

    @Test func runsAtTheSpeedOfTheTurntable() {
        let deck = playing(speed: 1.01)
        expect(deck, at: 50, 0, 50.5)
        #expect(abs(deck.nextBoundary(after: at(0))!.timeIntervalSince(at(100 / 1.01))) < 0.001)
    }

    @Test func stopsAtTheFlipAndStartsTheNextSide() {
        var deck = playing(flips: [2])
        deck.advance(to: at(301))
        #expect(deck.phase == .flipping)
        #expect(deck.stoppedAt == at(300))
        expect(deck, at: 500, 2, 0)
        deck.playPause(at: at(500))
        #expect(deck.phase == .playing)
        expect(deck, at: 510, 2, 10)
    }

    @Test func catchesUpAfterALongAbsence() {
        var deck = playing()
        deck.advance(to: at(310))
        expect(deck, at: 310, 2, 10)
        var flipped = playing(flips: [1])
        flipped.advance(to: at(9999))
        #expect(flipped.phase == .flipping)
        expect(flipped, at: 9999, 1, 0)
    }

    @Test func finishesAfterTheLastSong() {
        var deck = playing()
        deck.advance(to: at(451))
        #expect(deck.phase == .finished)
        #expect(deck.nextBoundary(after: at(451)) == nil)
        deck.playPause(at: at(460))
        #expect(deck.phase == .finished)
    }

    @Test func pausesAndResumesInPlace() {
        var deck = playing()
        deck.playPause(at: at(30))
        #expect(deck.phase == .paused)
        #expect(deck.stoppedAt == at(30))
        expect(deck, at: 90, 0, 30)
        deck.playPause(at: at(90))
        expect(deck, at: 95, 0, 35)

        deck.pause(at: at(100))
        expect(deck, at: 4000, 0, 40)
        #expect(deck.phase == .paused)
        var waiting = RecordDeck(durations: Self.songs, flips: [], start: 0, speed: 1, now: at(0))
        waiting.pause(at: at(5))
        #expect(waiting.phase == .waiting)
    }

    // MARK: Moving

    @Test func nextStartsNow() {
        var deck = playing()
        deck.next(at: at(20))
        expect(deck, at: 25, 1, 5)
        deck.playPause(at: at(30))
        deck.next(at: at(40))
        #expect(deck.phase == .playing)
        expect(deck, at: 41, 2, 1)
        deck.next(at: at(50))
        expect(deck, at: 51, 2, 11)
    }

    @Test func previousStartsTheSongOrTheOneBefore() {
        var deck = playing()
        deck.advance(to: at(110))
        deck.previous(at: at(110))
        expect(deck, at: 111, 1, 1)
        deck.previous(at: at(112))
        expect(deck, at: 113, 0, 1)
        deck.previous(at: at(114))
        expect(deck, at: 115, 0, 1)
    }

    @Test func choosesASongBeforeTheNeedleDrops() {
        var deck = RecordDeck(durations: Self.songs, flips: [], start: 1, speed: 1, now: at(0))
        deck.next(at: at(1))
        #expect(deck.phase == .waiting)
        expect(deck, at: 2, 2, 0)
        deck.next(at: at(3))
        deck.previous(at: at(4))
        expect(deck, at: 5, 1, 0)
        deck.previous(at: at(6))
        deck.previous(at: at(7))
        expect(deck, at: 8, 0, 0)
        #expect(deck.phase == .waiting)
        #expect(deck.flips.isEmpty)
    }

    @Test func previousAtAFlipGoesBackToWaiting() {
        var deck = playing(flips: [2])
        deck.advance(to: at(301))
        deck.previous(at: at(310))
        #expect(deck.phase == .waiting)
        expect(deck, at: 320, 1, 0)
        #expect(deck.flips == [2])
    }

    @Test func pAfterTurningTheRecord() {
        var deck = playing()
        #expect(!deck.suggestsRestart(at: at(40)))
        deck.advance(to: at(340))
        #expect(deck.suggestsRestart(at: at(340)))
        deck.playPause(at: at(340))
        deck.previous(at: at(350))
        #expect(deck.phase == .playing)
        #expect(deck.flips == [2])
        #expect(!deck.suggestsRestart(at: at(351)))
        expect(deck, at: 352, 2, 2)

        var late = playing([100, 400])
        #expect(!late.suggestsRestart(at: at(290)))
        late.previous(at: at(290))
        #expect(late.flips.isEmpty)
        expect(late, at: 291, 1, 1)
    }

    @Test func nMeansThereIsNoFlip() {
        var deck = playing(flips: [1])
        deck.advance(to: at(103))
        deck.next(at: at(107))
        #expect(deck.phase == .playing)
        #expect(deck.flips.isEmpty)
        expect(deck, at: 107, 1, 7)
    }

    @Test func togglesFlips() {
        var deck = playing()
        deck.toggleFlip(at: 0)
        deck.toggleFlip(at: 9)
        #expect(deck.flips.isEmpty)
        deck.toggleFlip(at: 1)
        #expect(deck.flips == [1])
        deck.toggleFlip(at: 1)
        #expect(deck.flips.isEmpty)
    }

    @Test func guessesWhereToTurn() {
        func guess(_ durations: [TimeInterval], _ discs: [Int]) -> Set<Int> { RecordDeck.guessedFlips(durations: durations, discs: discs) }
        let ten = [TimeInterval](repeating: 240, count: 10)
        #expect(guess(ten, .init(repeating: 1, count: 10)) == [5])
        #expect(guess(ten + ten, .init(repeating: 1, count: 10) + .init(repeating: 2, count: 10)) == [5, 10, 15])
        #expect(guess([900, 900, 900], [1, 1, 1]) == [])
        #expect(guess([200, 200, 200, 200, 200], [1, 1, 1, 1, 1]) == [])
        #expect(guess([], []) == [])
    }

    // MARK: Nudging

    @Test func nudgesAcrossABoundary() {
        var deck = playing()
        deck.nudge(by: -0.5, at: at(100.2))
        expect(deck, at: 100.2, 0, 99.7)
        deck.nudge(by: 0.5, at: at(100.4))
        expect(deck, at: 100.4, 1, 0.4)
        #expect(deck.nudged == 0)
    }

    @Test func nudgesBeforeTheFirstSong() {
        var deck = playing(flips: [1])
        deck.nudge(by: -3, at: at(1))
        expect(deck, at: 1, 0, -2)
        expect(deck, at: 3, 0, 0)
        deck.nudge(by: -60, at: at(3))
        expect(deck, at: 3, 0, -15)
        deck.advance(to: at(200))
        deck.playPause(at: at(200))
        #expect(deck.nudged == 0)
        deck.nudge(by: -3, at: at(201))
        expect(deck, at: 201, 1, -2)
        #expect(deck.nudged == -3)
    }

    @Test func nudgesOnlyWhatRuns() {
        var deck = RecordDeck(durations: Self.songs, flips: [], start: 0, speed: 1, now: at(0))
        deck.nudge(by: 1, at: at(1))
        expect(deck, at: 1, 0, 0)
        #expect(deck.nudged == 0)
        deck.playPause(at: at(2))
        deck.playPause(at: at(12))
        deck.nudge(by: 1, at: at(20))
        expect(deck, at: 30, 0, 11)
        #expect(deck.phase == .paused)
    }

    // MARK: Learning the speed

    private static let side = [TimeInterval](repeating: 240, count: 5)

    private func speed(after nudges: [(TimeInterval, TimeInterval)]) -> Double {
        var deck = playing(Self.side)
        for (time, delta) in nudges { deck.nudge(by: delta, at: at(time)) }
        return deck.speed
    }

    @Test func fewNudgesTeachNothing() {
        #expect(speed(after: [(60, -0.5), (100, -0.5)]) == 1)
        #expect(speed(after: [(300, 1)]) == 1)
        #expect(speed(after: [(200, 0.5), (500, -0.5)]) == 1)
        #expect(speed(after: [(300, 0.5), (301, 0.5), (302, 0.5)]) == 1)
    }

    @Test func nudgesCloseTogetherTeachNothing() {
        #expect(speed(after: [(110, 0.5), (125, 0.5), (140, 0.5)]) == 1)
    }

    @Test func findingTheRightPlaceTeachesNothing() {
        let search = (0..<40).map { (130 + Double($0) * 0.1, 0.5) }
        #expect(speed(after: search + [(330, 1)]) == 1)
        #expect(speed(after: [(130, 20), (330, 1)]) == 1)
    }

    @Test func aTouchUpKeepsWhatWasLearned() {
        let learned = [(200, 1), (400, 1)] as [(TimeInterval, TimeInterval)]
        #expect(abs(speed(after: learned) - 1.005) < 0.00001)
        #expect(abs(speed(after: learned + [(415, 0.5)]) - 1.005) < 0.00001)
    }

    @Test func changingOnesMindForgetsIt() {
        #expect(abs(speed(after: [(200, 1), (400, 0.5), (401, 0.5)]) - 2 / 401 - 1) < 0.00001)
        #expect(speed(after: [(200, 1), (400, 0.5), (401, -0.5)]) == 1)
    }

    @Test func speedStaysWithinOnePercent() {
        #expect(speed(after: [(200, 2.5), (400, 2.5)]) == 1.01)
        #expect(speed(after: [(200, -2.5), (400, -2.5)]) == 0.99)
        #expect(RecordDeck(durations: Self.side, flips: [], start: 0, speed: 1.3, now: at(0)).speed == 1.01)
    }

    @Test func nudgesWhilePausedTeachNothing() {
        var deck = playing(Self.side)
        deck.nudge(by: 1, at: at(200))
        deck.playPause(at: at(390))
        deck.nudge(by: 1, at: at(400))
        #expect(deck.speed == 1)
    }

    /// Plays a side on a turntable that is `real` times as fast, for someone who presses a key when lyrics are a second off.
    private func listen(_ deck: inout RecordDeck, real: Double, needle: TimeInterval) -> (corrections: Int, worstAfterLearning: Double) {
        var corrections = 0, worst = 0.0
        let before = deck.speed
        deck.playPause(at: at(0))
        for step in 1..<2360 {
            let time = Double(step) / 2, heard = time * real + needle
            guard heard < 1200 else { break }
            let place = deck.place(at: at(time))
            let error = heard - (Double(place.track) * 240 + place.position)
            if deck.speed != before { worst = max(worst, abs(error)) }
            if abs(error) >= 0.999 {
                corrections += 1
                let direction = error > 0 ? 0.5 : -0.5
                deck.nudge(by: direction, at: at(time))
                deck.nudge(by: direction, at: at(time + 0.2))
            }
        }
        return (corrections, worst)
    }

    @Test(arguments: [(0.99, 3), (0.995, 2), (1.005, 2), (1.01, 3)]) func learnsTheSpeedOfATurntable(real: Double, most: Int) {
        var first = RecordDeck(durations: Self.side, flips: [], start: 0, speed: 1, now: at(-1))
        let heard = listen(&first, real: real, needle: 0)
        #expect(heard.corrections <= most)
        #expect(heard.worstAfterLearning < 0.5)
        #expect(abs(first.speed - real) < 0.0005, "\(first.speed)")
        var second = RecordDeck(durations: Self.side, flips: [], start: 0, speed: first.speed, now: at(-1))
        #expect(listen(&second, real: real, needle: 0).corrections == 0)
    }

    @Test(arguments: [-0.5, 0.5], [0.99, 0.995, 1.005, 1.01]) func learnsDespiteALateFinger(late: TimeInterval, real: Double) {
        var first = RecordDeck(durations: Self.side, flips: [], start: 0, speed: 1, now: at(-1))
        #expect(listen(&first, real: real, needle: late).corrections <= 4)
        #expect(abs(first.speed - real) <= 0.0021, "\(first.speed)")
        var second = RecordDeck(durations: Self.side, flips: [], start: 0, speed: first.speed, now: at(-1))
        #expect(listen(&second, real: real, needle: late).corrections <= 1)
    }
}
