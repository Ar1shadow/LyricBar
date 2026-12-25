import Foundation
import Testing
@testable import LyricCore

/// Answers in the format of the iTunes Search API, with invented albums.
enum CatalogFixture {
    static func album(_ id: Int, _ title: String = "Paper Moons", year: Int = 1971) -> String {
        #"{"wrapperType":"collection","collectionType":"Album","collectionId":\#(id),"collectionName":"\#(title)","artistName":"The Lanterns","#
            + #""trackCount":3,"releaseDate":"\#(year)-05-01T07:00:00Z","primaryGenreName":"Rock","artworkUrl100":"https://example.test/\#(id)/a.jpg/100x100bb.jpg"}"#
    }

    static func song(_ title: String, _ number: Int, disc: Int = 1, length: Int? = 200_000, kind: String = "song") -> String {
        let length = length.map { #","trackTimeMillis":\#($0)"# } ?? ""
        return #"{"wrapperType":"track","kind":"\#(kind)","trackName":"\#(title)","artistName":"The Lanterns","discNumber":\#(disc),"trackNumber":\#(number)\#(length)}"#
    }

    static func answer(_ results: String...) -> FakeHTTP.Reply {
        .json(#"{"resultCount":\#(results.count),"results":[\#(results.joined(separator: ","))]}"#)
    }
}

@Suite struct AlbumCatalogTests {
    private typealias F = CatalogFixture
    private static let summary = AlbumSummary(id: 7, title: "Paper Moons", artist: "The Lanterns", year: 1971, trackCount: 3, genre: "Rock",
                                              coverURL: URL(string: "https://example.test/7/a.jpg/100x100bb.jpg"), country: "TW")

    private func album(_ results: String...) async throws -> Album {
        let results = results.joined(separator: ",")
        let http = FakeHTTP([.json(#"{"resultCount":9,"results":[\#(F.album(7)),\#(results)]}"#)])
        return try await AlbumCatalog(http: http, region: "FR").album(Self.summary)
    }

    @Test func searchesOneRegionAfterAnother() async throws {
        let http = FakeHTTP([F.answer(), F.answer(F.album(7), F.album(8, year: 2009))])
        let found = try await AlbumCatalog(http: http, region: "FR").search("paper moons")
        #expect(found.map(\.id) == [7, 8])
        #expect(found[0] == Self.summary)
        #expect(await http.queries().map { $0["country"] } == ["FR", "TW"])
    }

    @Test func asksAnotherRegionOnlyOnce() async throws {
        let http = FakeHTTP([F.answer(), F.answer()])
        #expect(try await AlbumCatalog(http: http, region: "tw").search("nothing") == [])
        #expect(await http.queries().map { $0["country"] } == ["TW", "US"])
    }

    @Test func aRegionWithoutAStoreHasNoResults() async throws {
        let http = FakeHTTP([.json("{}", status: 400), F.answer(F.album(7))])
        #expect(try await AlbumCatalog(http: http, region: "XX").search("paper").count == 1)
    }

    @Test func searchesElsewhereOnRequest() async throws {
        let http = FakeHTTP([F.answer(F.album(7), F.album(8)), F.answer(F.album(8), F.album(9))])
        let found = try await AlbumCatalog(http: http, region: "FR").searchElsewhere("paper")
        #expect(found.map(\.id) == [7, 8, 9])
        #expect(found.map(\.country) == ["TW", "TW", "US"])
        #expect(await http.queries().map { $0["country"] } == ["TW", "US"])
    }

    @Test func sendsNothingButTheSearch() async throws {
        let http = FakeHTTP([F.answer(F.album(7)), F.answer(F.album(7), F.song("One", 1))])
        let catalog = AlbumCatalog(http: http, region: "FR")
        let found = try await catalog.search("a+b & c")
        _ = try await catalog.album(found[0])
        let requests = await http.requests
        #expect(requests.map { $0.url!.host() } == ["itunes.apple.com", "itunes.apple.com"])
        #expect(requests.map { $0.url!.path() } == ["/search", "/lookup"])
        #expect(requests.allSatisfy { $0.allHTTPHeaderFields == ["User-Agent": "LyricBar/1.0"] })
        #expect(requests[0].url!.query()!.contains("term=a%2Bb%20%26%20c"))
        let queries = await http.queries()
        #expect(queries[0].filter { $0.key != "term" } == ["country": "FR", "media": "music", "entity": "album", "limit": "50", "lang": "en_us"])
        #expect(queries[1] == ["id": "7", "country": "FR", "entity": "song", "limit": "200", "lang": "en_us"])
    }

    @Test func readsSongsInOrder() async throws {
        let album = try await album(F.song("Four", 1, disc: 2), F.song("Two", 2), F.song("Film", 3, kind: "music-video"), F.song("One", 1, length: 61_500))
        #expect(album.tracks.map(\.title) == ["One", "Two", "Four"])
        #expect(album.tracks.map(\.disc) == [1, 1, 2])
        #expect(album.tracks[0].duration == 61.5)
        #expect(album.track(0) == Track(title: "One", artist: "The Lanterns", album: "Paper Moons", duration: 61.5, albumArtist: "The Lanterns", genre: "Rock"))
        #expect(album.track(0).genre == "Rock")
        #expect(album.year == 1971)
    }

    @Test func refusesAnAlbumWithGaps() async {
        await #expect(throws: CatalogError.incomplete) { try await album(F.song("One", 1), F.song("Two", 2, length: nil)) }
        await #expect(throws: CatalogError.incomplete) { try await album(F.song("One", 1), F.song("Two", 2), F.song("Four", 4)) }
        await #expect(throws: CatalogError.incomplete) { try await album(F.song("Two", 2)) }
        await #expect(throws: CatalogError.incomplete) { try await album(F.song("Film", 1, kind: "music-video")) }
        await #expect(throws: Never.self) { try await album(F.song("One", 1), F.song("Film", 2, kind: "music-video"), F.song("Three", 3)) }
    }

    @Test func tellsErrorsApart() async {
        let cases: [(FakeHTTP.Reply, CatalogError)] = [
            (.offline, .offline), (.json("", status: 429), .busy), (.json("", status: 403), .busy), (.json("", status: 500), .offline),
            (.json("<html>"), .offline),
        ]
        for (reply, error) in cases {
            await #expect(throws: error) { try await AlbumCatalog(http: FakeHTTP([reply]), region: "FR").search("x") }
            await #expect(throws: error) { try await AlbumCatalog(http: FakeHTTP([reply]), region: "FR").album(Self.summary) }
        }
    }

    @Test func asksForALargerCover() async {
        let http = FakeHTTP([.json("picture"), .json("", status: 404)])
        let catalog = AlbumCatalog(http: http, region: "FR")
        #expect(await catalog.cover(Self.summary.coverURL!, side: 600) == Data("picture".utf8))
        #expect(await http.requests[0].url!.absoluteString == "https://example.test/7/a.jpg/600x600bb.jpg")
        #expect(await catalog.cover(Self.summary.coverURL!, side: 600) == nil)
        #expect(await catalog.cover(URL(string: "http://example.test/100x100bb.jpg")!, side: 600) == nil)
        #expect(await http.requests.count == 2)
    }
}
