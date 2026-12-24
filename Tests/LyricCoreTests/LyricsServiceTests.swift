import Foundation
import Testing
@testable import LyricCore

@Suite struct LyricsServiceTests {
    static let track = Track(title: "Song", artist: "A", album: "B", duration: 199.6)
    static let now = Date(timeIntervalSince1970: 1_000_000)
    static let found = LyricsResult.found([.init(time: 1, text: "词")])

    static func service(_ http: FakeHTTP, directory: URL = temporaryDirectory(),
                        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { _ in }) -> LyricsService {
        LyricsService(client: LRCLIBClient(http: http, sleep: sleep), store: LyricsStore(directory: directory))
    }

    @Test func sendsOnlyAllowedFields() async {
        let http = FakeHTTP([Fixture.notFound, Fixture.empty])
        _ = await Self.service(http).lyrics(for: Self.track, now: Self.now)
        let queries = await http.queries()
        #expect(queries == [
            ["track_name": "Song", "artist_name": "A", "album_name": "B", "duration": "200"],
            ["track_name": "Song", "artist_name": "A"],
        ])
        let requests = await http.requests
        #expect(requests.map { $0.url!.path() } == ["/api/get", "/api/search"])
        #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "User-Agent") == "LyricBar/1.0" })
    }

    @Test func escapesReservedCharacters() async {
        let http = FakeHTTP([.json(Fixture.record())])
        let track = Track(title: "1+1 & 2", artist: "A", album: "B", duration: 200)
        _ = await Self.service(http).lyrics(for: track, now: Self.now)
        let query = await http.requests[0].url!.query(percentEncoded: true)!
        #expect(query.contains("track_name=1%2B1%20%26%202"))
    }

    @Test func usesExactMatchWithoutSearching() async {
        let http = FakeHTTP([.json(Fixture.record())])
        #expect(await Self.service(http).lyrics(for: Self.track, now: Self.now) == Self.found)
        #expect(await http.requests.count == 1)
    }

    @Test func fallsBackToSearchWhenGetHasNoSyncedLyrics() async {
        let http = FakeHTTP([.json(Fixture.record(synced: nil)), .json("[\(Fixture.record())]")])
        #expect(await Self.service(http).lyrics(for: Self.track, now: Self.now) == Self.found)
    }

    @Test func searchesStrippedTitleLast() async {
        let http = FakeHTTP([Fixture.notFound, Fixture.empty, .json("[\(Fixture.record())]")])
        let track = Track(title: "Song (feat. C)", artist: "A", album: "B", duration: 200)
        #expect(await Self.service(http).lyrics(for: track, now: Self.now) == Self.found)
        #expect(await http.queries().map { $0["track_name"] } == ["Song (feat. C)", "Song (feat. C)", "Song"])
    }

    @Test func zeroDurationMakesNoRequests() async {
        let http = FakeHTTP([])
        let station = Track(title: "电台", artist: "", album: "", duration: 0)
        #expect(await Self.service(http).lyrics(for: station, now: Self.now) == .notFound)
        #expect(await http.requests.isEmpty)
    }

    @Test func rejectedRequestCountsAsNotFound() async {
        // LRCLIB answers 400 for tracks over an hour long, and asking again cannot help.
        let rejected = FakeHTTP.Reply.json("", status: 400)
        let http = FakeHTTP([rejected, rejected])
        #expect(await Self.service(http).lyrics(for: Self.track, now: Self.now) == .notFound)
    }

    @Test func cachesFoundForever() async {
        let http = FakeHTTP([.json(Fixture.record())]), directory = temporaryDirectory()
        _ = await Self.service(http, directory: directory).lyrics(for: Self.track, now: Self.now)
        let later = Self.now.addingTimeInterval(400 * 86400)
        #expect(await Self.service(http, directory: directory).lyrics(for: Self.track, now: later) == Self.found)
        #expect(await http.requests.count == 1)
    }

    @Test func retriesNotFoundAfterOneDay() async {
        let http = FakeHTTP([Fixture.notFound, Fixture.empty, .json(Fixture.record())])
        let service = Self.service(http)
        #expect(await service.lyrics(for: Self.track, now: Self.now) == .notFound)
        #expect(await service.lyrics(for: Self.track, now: Self.now.addingTimeInterval(23 * 3600)) == .notFound)
        #expect(await http.requests.count == 2)
        #expect(await service.lyrics(for: Self.track, now: Self.now.addingTimeInterval(25 * 3600)) == Self.found)
    }

    @Test(arguments: [FakeHTTP.Reply.offline, .json("oops", status: 503)])
    func doesNotCacheFailures(reply: FakeHTTP.Reply) async {
        let http = FakeHTTP([reply, .json(Fixture.record())])
        let service = Self.service(http)
        #expect(await service.lyrics(for: Self.track, now: Self.now) == .failed)
        #expect(await service.lyrics(for: Self.track, now: Self.now) == Self.found)
    }

    @Test(arguments: [("1", 1.0), ("600", 60.0)])
    func waitsForRetryAfter(header: String, expected: TimeInterval) async {
        let http = FakeHTTP([.json("", status: 429, headers: ["Retry-After": header]), .json(Fixture.record())])
        let waits = Recorder()
        let service = Self.service(http) { await waits.add($0) }
        #expect(await service.lyrics(for: Self.track, now: Self.now) == Self.found)
        #expect(await waits.values == [expected])
    }

    @Test func givesUpAfterSecond429() async {
        let limited = FakeHTTP.Reply.json("", status: 429, headers: ["Retry-After": "1"])
        let http = FakeHTTP([limited, limited])
        #expect(await Self.service(http).lyrics(for: Self.track, now: Self.now) == .failed)
        #expect(await http.requests.count == 2)
    }
}

actor Recorder {
    private(set) var values: [TimeInterval] = []
    func add(_ value: TimeInterval) { values.append(value) }
}
