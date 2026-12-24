import Foundation
import Testing
@testable import LyricCore

@Suite struct IslandContentTests {
    static let track = Track(title: "歌", artist: "甲", album: "", duration: 200)
    static let frame = LyricFrame(current: "一", next: "二")

    static func reading(_ state: PlayerState, track: Track? = track) -> PlayerReading {
        .snapshot(PlayerSnapshot(track: track, state: state, position: 0, takenAt: .distantPast))
    }

    static func input(
        _ reading: PlayerReading = reading(.playing), lyrics: LyricsResult? = .found([]),
        sinceTrackChange: TimeInterval = 60, sincePause: TimeInterval? = nil, suppressed: Bool = false
    ) -> IslandInput {
        IslandInput(reading: reading, lyrics: lyrics, frame: frame, sinceTrackChange: sinceTrackChange,
                    sincePause: sincePause, isSuppressed: suppressed)
    }

    @Test func hidesWhenSuppressedEvenIfPlaying() {
        #expect(IslandContent.resolve(Self.input(suppressed: true)) == .hidden)
        #expect(IslandContent.resolve(Self.input(.permissionDenied, suppressed: true)) == .hidden)
    }

    @Test(arguments: [.notRunning, .unavailable, reading(.stopped), reading(.playing, track: nil)] as [PlayerReading])
    func hidesWithNothingToShow(reading: PlayerReading) {
        #expect(IslandContent.resolve(Self.input(reading)) == .hidden)
    }

    @Test func asksForPermission() {
        #expect(IslandContent.resolve(Self.input(.permissionDenied)) == .permissionNeeded)
    }

    @Test func collapsesAfterThreeSecondsPaused() {
        let paused = Self.reading(.paused)
        #expect(IslandContent.resolve(Self.input(paused, sincePause: 2.9)) == .lyrics(Self.frame))
        #expect(IslandContent.resolve(Self.input(paused, sincePause: 3)) == .collapsed)
        #expect(IslandContent.resolve(Self.input(paused, sinceTrackChange: 0, sincePause: 3)) == .collapsed)
    }

    @Test func showsTrackInfoForTheFirstTwoSeconds() {
        #expect(IslandContent.resolve(Self.input(sinceTrackChange: 1.9)) == .trackInfo(Self.track))
        #expect(IslandContent.resolve(Self.input(sinceTrackChange: 2)) == .lyrics(Self.frame))
    }

    @Test(arguments: [nil, .notFound, .failed] as [LyricsResult?])
    func fallsBackToTrackInfoWithoutLyrics(lyrics: LyricsResult?) {
        #expect(IslandContent.resolve(Self.input(lyrics: lyrics)) == .trackInfo(Self.track))
    }
}
