import Foundation

public protocol LyricsProviding: Sendable {
    func lyrics(for track: Track, now: Date) async -> LyricsResult
}

public struct LyricsService: LyricsProviding {
    private let client: LRCLIBClient
    private let store: LyricsStore

    public init(client: LRCLIBClient, store: LyricsStore) {
        self.client = client
        self.store = store
    }

    public func lyrics(for track: Track, now: Date) async -> LyricsResult {
        // Stations report no length, and without one a match cannot be trusted.
        guard track.duration > 0 else { return .notFound }
        if let cached = await store.load(track.key, now: now) { return cached }
        do {
            let lines = try await find(track)
            let result = lines.map(LyricsResult.found) ?? .notFound
            await store.save(result, key: track.key, now: now)
            return result
        } catch {
            return .failed
        }
    }

    private func find(_ track: Track) async throws -> [LyricLine]? {
        if let lines = timedLines(try await client.get(track)) { return lines }

        let stripped = LyricsMatcher.strippedTitle(track.title)
        for title in stripped == track.title ? [track.title] : [track.title, stripped] {
            let records = try await client.search(title: title, artist: track.artist)
            if let lines = timedLines(LyricsMatcher.best(in: records, for: track)) { return lines }
        }
        return nil
    }

    private func timedLines(_ record: LRCLIBRecord?) -> [LyricLine]? {
        let lines = LRCParser.parse(record?.syncedLyrics ?? "")
        return lines.contains { !$0.text.isEmpty } ? lines : nil
    }
}
