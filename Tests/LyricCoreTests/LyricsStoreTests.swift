import Foundation
import Testing
@testable import LyricCore

@Suite struct LyricsStoreTests {
    static let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func removesCorruptCacheFile() async throws {
        let directory = temporaryDirectory()
        let store = LyricsStore(directory: directory)
        await store.save(.found([.init(time: 1, text: "词")]), key: "k", now: Self.now)
        let file = try #require(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
        try Data("乱码".utf8).write(to: file)
        #expect(await store.load("k", now: Self.now) == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path()))
    }

    @Test func removingEverythingForgetsLyricsAndKeepsWorking() async throws {
        let directory = temporaryDirectory()
        let store = LyricsStore(directory: directory)
        // Nothing has been saved yet, so there is no folder. That is not an error.
        try await store.removeAll()
        await store.save(.found([.init(time: 1, text: "词")]), key: "a", now: Self.now)
        await store.save(.notFound, key: "b", now: Self.now)
        try await store.removeAll()
        #expect(await store.load("a", now: Self.now) == nil)
        #expect(await store.load("b", now: Self.now) == nil)
        #expect(!FileManager.default.fileExists(atPath: directory.path()))

        await store.save(.found([.init(time: 1, text: "词")]), key: "a", now: Self.now)
        #expect(await store.load("a", now: Self.now) == .found([.init(time: 1, text: "词")]))
    }

    @Test func keyIgnoresSpellingVariantsButNotDuration() {
        let a = Track(title: "後來", artist: "A", album: "x", duration: 200.2)
        let b = Track(title: "后来", artist: "a", album: "y", duration: 199.8)
        let c = Track(title: "后来", artist: "a", album: "y", duration: 230)
        #expect(a.key == b.key)
        #expect(a.key != c.key)
    }

    @MainActor @Test func offsetsPersistPerKey() throws {
        let name = "LyricBarTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        OffsetStore(defaults: defaults)["a"] = 0.5
        #expect(OffsetStore(defaults: defaults)["a"] == 0.5)
        #expect(OffsetStore(defaults: defaults)["b"] == 0)
        OffsetStore(defaults: defaults)["a"] = 0
        #expect(OffsetStore(defaults: defaults)["a"] == 0)
    }
}
