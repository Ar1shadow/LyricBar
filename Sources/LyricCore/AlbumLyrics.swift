import Foundation
import Observation

/// Looks up the lyrics of all songs of an album, the most urgent one first.
@MainActor @Observable public final class AlbumLyrics {
    /// LRCLIB is run by volunteers, so it is not asked for a whole album at once.
    private static let mostAtOnce = 2

    public private(set) var results: [Int: LyricsResult] = [:]
    /// Songs that have lyrics.
    public var found: Set<Int> {
        Set(results.filter { if case .found = $0.value { true } else { false } }.keys)
    }

    @ObservationIgnored var onResult: ((Int) -> Void)?
    @ObservationIgnored private let album: Album
    @ObservationIgnored private let provider: any LyricsProviding
    @ObservationIgnored private var queue: [Int] = []
    @ObservationIgnored private var running: [Int: Task<Void, Never>] = [:]

    init(album: Album, provider: any LyricsProviding) {
        self.album = album
        self.provider = provider
    }

    /// Looks up everything that is not known yet, beginning with `first`.
    func load(first: Int, now: Date) {
        let songs = Array(first..<album.tracks.count) + Array(0..<first)
        queue = songs.filter { results[$0] == nil && running[$0] == nil }
        fill(now)
    }

    /// Asks again after a lookup that failed.
    func retry(_ track: Int, now: Date) {
        guard results[track] == .failed else { return }
        results[track] = nil
        queue.insert(track, at: 0)
        fill(now)
    }

    func cancel() {
        queue = []
        running.values.forEach { $0.cancel() }
        running = [:]
    }

    private func fill(_ now: Date) {
        while running.count < Self.mostAtOnce, !queue.isEmpty {
            let index = queue.removeFirst(), track = album.track(index)
            running[index] = Task { [weak self, provider] in
                let result = await provider.lyrics(for: track, now: now)
                guard !Task.isCancelled, let self else { return }
                running[index] = nil
                results[index] = result
                onResult?(index)
                fill(now)
            }
        }
    }
}
