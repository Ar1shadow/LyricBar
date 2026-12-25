import Foundation
import Testing
@testable import LyricCore

@Suite struct LyricsMatcherTests {
    static let target = Track(title: "歌", artist: "甲", album: "专辑", duration: 200)

    static func record(
        id album: String? = "别的", title: String = "歌", artist: String = "甲",
        duration: Double = 200, synced: String? = "[00:01.00]词"
    ) -> LRCLIBRecord {
        LRCLIBRecord(trackName: title, artistName: artist, albumName: album,
                     duration: duration, instrumental: false, syncedLyrics: synced)
    }

    @Test(arguments: [("Ｄernière  Danse!", "dernieredanse"), ("後來", "后来"), ("Don’t Stop", "dontstop")])
    func normalizes(input: String, expected: String) {
        #expect(LyricsMatcher.normalize(input) == expected)
    }

    @Test func symbolOnlyNamesStayDistinct() {
        #expect(LyricsMatcher.normalize("???") != LyricsMatcher.normalize("!!!"))
    }

    @Test(arguments: [
        ("Song (feat. A)", "Song"), ("Song [ft. A]", "Song"), ("Song feat. A", "Song"),
        ("Song - Remastered 2011", "Song"), ("Song - 2011 Remaster", "Song"), ("Song (2011 Remaster)", "Song"),
        ("Song (2019 Mix)", "Song"), ("Song - 2019 Mix", "Song"), ("Song (Club Mix)", "Song (Club Mix)"), ("Song (2019 Club Mix)", "Song (2019 Club Mix)"),
        ("Song (Live)", "Song (Live)"), ("Song - Acoustic", "Song - Acoustic"), ("Song (Remix)", "Song (Remix)"),
        ("Song - Live / Remastered 2011", "Song - Live / Remastered 2011"), ("Defeat", "Defeat"),
    ])
    func stripsOnlyFeatAndRemaster(input: String, expected: String) {
        #expect(LyricsMatcher.strippedTitle(input) == expected)
    }

    @Test func rejectsDurationOver2Seconds() {
        #expect(LyricsMatcher.best(in: [Self.record(duration: 202.5)], for: Self.target) == nil)
        #expect(LyricsMatcher.best(in: [Self.record(duration: 202)], for: Self.target)?.duration == 202)
    }

    @Test(arguments: [("另一首", "甲"), ("歌 (Live)", "甲"), ("歌", "乙")])
    func rejectsWrongTitleOrArtist(title: String, artist: String) {
        #expect(LyricsMatcher.best(in: [Self.record(title: title, artist: artist)], for: Self.target) == nil)
    }

    @Test(arguments: [nil, ""] as [String?])
    func rejectsWithoutSyncedLyrics(synced: String?) {
        #expect(LyricsMatcher.best(in: [Self.record(synced: synced)], for: Self.target) == nil)
    }

    @Test func prefersSameAlbumThenClosestDuration() {
        let sameAlbum = Self.record(id: "专辑", duration: 201.5)
        let exact = Self.record(duration: 200), near = Self.record(duration: 201)
        #expect(LyricsMatcher.best(in: [exact, sameAlbum], for: Self.target) == sameAlbum)
        #expect(LyricsMatcher.best(in: [near, exact], for: Self.target) == exact)
    }

    @Test(arguments: [
        ("甲 & 乙", "甲"), ("甲 & 乙", "甲, 乙"), ("甲 feat. 乙", "乙"), ("甲、乙", "乙"),
        ("周杰倫 Jay Chou", "周杰伦"),
    ])
    func matchesJointArtists(player: String, library: String) {
        let track = Track(title: "歌", artist: player, album: "", duration: 200)
        #expect(LyricsMatcher.best(in: [Self.record(artist: library)], for: track) != nil)
    }
}
