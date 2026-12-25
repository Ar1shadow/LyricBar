import Foundation
import Testing
@testable import LyricCore

extension Album {
    static func invented(_ id: Int, lengths: [TimeInterval] = [100, 200, 150], genre: String = "Rock") -> Album {
        Album(id: id, title: "Album \(id)", artist: "The Lanterns", genre: genre, year: 1971, coverURL: URL(string: "https://example.test/\(id)/100x100bb.jpg"),
              tracks: lengths.enumerated().map { AlbumTrack(title: "Song \(id)-\($0.offset)", artist: "The Lanterns", duration: $0.element) })
    }
}

@Suite struct RecordShelfTests {
    private let directory = temporaryDirectory()
    private var shelf: RecordShelf { RecordShelf(directory: directory) }

    private func record(_ id: Int, playedAt: TimeInterval, flips: Set<Int> = []) -> ShelfRecord {
        ShelfRecord(album: .invented(id), flips: flips, playedAt: Date(timeIntervalSince1970: playedAt))
    }

    private func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: directory.appending(path: path).path()) }

    @Test func emptyShelf() async throws {
        #expect(await shelf.records() == [])
        await shelf.removeLeftovers()
        try await shelf.remove(1)
    }

    @Test func keepsRecordsNewestFirst() async throws {
        try await shelf.save(record(1, playedAt: 10))
        try await shelf.save(record(2, playedAt: 30, flips: [1]))
        try await shelf.save(record(3, playedAt: 20))
        #expect(await shelf.records().map(\.id) == [2, 3, 1])
        try await shelf.save(record(1, playedAt: 40, flips: [2]))
        #expect(await shelf.records() == [record(1, playedAt: 40, flips: [2]), record(2, playedAt: 30, flips: [1]), record(3, playedAt: 20)])
    }

    @Test func skipsADamagedRecord() async throws {
        try await shelf.save(record(1, playedAt: 10))
        try await shelf.save(record(2, playedAt: 20))
        try Data("{".utf8).write(to: directory.appending(path: "2/record.json"))
        try FileManager.default.createDirectory(at: directory.appending(path: "5"), withIntermediateDirectories: true)
        try Data(#"{"album":{"id":6,"title":"","artist":"","genre":"","tracks":[]},"flips":[],"playedAt":0}"#.utf8)
            .write(to: directory.appending(path: "5/record.json"))
        #expect(await shelf.records().map(\.id) == [1])
    }

    @Test func removesEverythingOfARecord() async throws {
        for id in 1...2 {
            try await shelf.save(record(id, playedAt: Double(id)))
            await shelf.saveCover(Data([1, 2]), for: id)
            await shelf.lyricsStore(for: id).save(.found([LyricLine(time: 1, text: "词")]), key: "k", now: Date())
        }
        #expect(await shelf.cover(1) == Data([1, 2]))
        #expect(exists("1/lyrics"))
        try await shelf.remove(1)
        #expect(!exists("1"))
        #expect(await shelf.cover(1) == nil)
        #expect(await shelf.cover(2) == Data([1, 2]))
        #expect(await shelf.records().map(\.id) == [2])
    }

    @Test func aLateCoverDoesNotBringARecordBack() async throws {
        try await shelf.save(record(1, playedAt: 10))
        try await shelf.remove(1)
        await shelf.saveCover(Data([1]), for: 1)
        #expect(!exists("1"))
    }

    @Test func removesLeftovers() async throws {
        try await shelf.save(record(1, playedAt: 10))
        await shelf.lyricsStore(for: 1).save(.notFound, key: "k", now: Date())
        await shelf.lyricsStore(for: 2).save(.notFound, key: "k", now: Date())
        #expect(exists("2/lyrics"))
        await shelf.removeLeftovers()
        #expect(!exists("2"))
        #expect(exists("1/lyrics"))
    }
}
