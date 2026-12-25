import Foundation
import Testing
@testable import LyricCore

@MainActor @Suite struct AlbumSongsTests {
    private typealias F = CatalogFixture
    private func track(_ title: String = "One", album: String = "Paper Moons", duration: TimeInterval = 200) -> Track {
        Track(title: title, artist: "The Lanterns", album: album, duration: duration)
    }
    private func songs(_ http: FakeHTTP) -> AlbumSongs { AlbumSongs(catalog: AlbumCatalog(http: http, region: "FR")) }

    // MARK: Finding the album of a song

    @Test func findsTheAlbumOfASong() async throws {
        let http = FakeHTTP([F.answer(F.album(6, "Paper Moons Live"), F.album(7)), F.answer(F.album(7), F.song("One", 1), F.song("Two", 2))])
        let album = try await AlbumCatalog(http: http, region: "FR").album(of: track())
        #expect(album?.id == 7)
        #expect(album?.tracks.map(\.title) == ["One", "Two"])
        let queries = await http.queries()
        #expect(queries[0]["term"] == "The Lanterns Paper Moons")
        #expect(queries[1]["id"] == "7")
    }

    @Test func prefersTheEditionThatHasTheSong() async throws {
        let http = FakeHTTP([F.answer(F.album(7), F.album(8, "Paper Moons (Remastered)")),
                             F.answer(F.song("Two", 1)), F.answer(F.song("One", 1), F.song("Two", 2))])
        #expect(try await AlbumCatalog(http: http, region: "FR").album(of: track())?.id == 8)
    }

    @Test func asksTheNextRegionWhenNothingFits() async throws {
        let http = FakeHTTP([F.answer(F.album(1, "Something Else")), F.answer(F.album(7)), F.answer(F.song("One", 1))])
        #expect(try await AlbumCatalog(http: http, region: "FR").album(of: track())?.id == 7)
        #expect(await http.queries().map { $0["country"] } == ["FR", "TW", "TW"])
    }

    @Test func showsAnAlbumWithGaps() async throws {
        let http = FakeHTTP([F.answer(F.album(7)), F.answer(F.song("One", 1), F.song("Four", 4, length: nil))])
        let album = try await AlbumCatalog(http: http, region: "FR").album(of: track())
        #expect(album?.tracks.map(\.title) == ["One", "Four"])
        #expect(album?.tracks.last?.duration == 0)
    }

    @Test func findsTheSongInTheAlbum() {
        let tracks = [("Intro", 30), ("One (2019 Mix)", 200), ("Intro", 90)].map { AlbumTrack(title: $0.0, artist: "", duration: $0.1) }
        let album = Album(id: 1, title: "", artist: "", genre: "", year: nil, coverURL: nil, tracks: tracks)
        #expect(album.index(of: track("One")) == 1)
        #expect(album.index(of: track("Intro", duration: 88)) == 2)
        #expect(album.index(of: track("Two")) == nil)
    }

    // MARK: Following the music

    @Test func asksOncePerAlbum() async {
        let http = FakeHTTP([F.answer(F.album(7)), F.answer(F.song("One", 1), F.song("Two", 2))])
        let songs = songs(http)
        songs.follow(track())
        #expect(songs.result == .searching)
        await songs.finish()
        songs.follow(track("Two"))
        await songs.finish()
        guard case .found(let album) = songs.result else { Issue.record("not found"); return }
        #expect(album.id == 7)
        #expect(await http.requests.count == 2)
    }

    @Test func theLatestAlbumWins() async {
        let http = FakeHTTP([F.answer(F.album(7)), F.answer(F.song("One", 1))])
        let songs = songs(http)
        songs.follow(track(album: "Another"))
        songs.follow(track(album: ""))
        await songs.finish()
        #expect(songs.result == .notFound)
    }

    @Test func triesAgainAfterAFailure() async {
        let http = FakeHTTP([.offline, F.answer(F.album(7)), F.answer(F.song("One", 1))])
        let songs = songs(http)
        songs.follow(track())
        await songs.finish()
        #expect(songs.result == .failed(.offline))
        songs.follow(track())
        await songs.finish()
        #expect(songs.result == .failed(.offline), "the same song must not ask again and again")
        songs.retry()
        await songs.finish()
        guard case .found = songs.result else { Issue.record("not found"); return }
    }
}
