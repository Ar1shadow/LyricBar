import Foundation
import Observation

/// Looks up which songs are on the album that plays. Asks only when told to follow a song, and once per album.
@MainActor @Observable public final class AlbumSongs {
    public enum Result: Equatable, Sendable {
        case searching
        case found(Album)
        case notFound
        case failed(CatalogError)
    }

    public private(set) var result = Result.searching

    @ObservationIgnored private let catalog: AlbumCatalog
    @ObservationIgnored private var track: Track?
    @ObservationIgnored private var task: Task<Void, Never>?

    public init(catalog: AlbumCatalog) { self.catalog = catalog }

    public func follow(_ track: Track) {
        defer { self.track = track }
        guard self.track == nil || self.track?.albumKey != track.albumKey else { return }
        search(track)
    }

    public func retry() {
        if let track { search(track) }
    }

    /// Waits for the answer, for tests.
    func finish() async { await task?.value }

    private func search(_ track: Track) {
        task?.cancel()
        guard track.albumKey != nil else {
            result = .notFound
            return
        }
        result = .searching
        task = Task { [catalog] in
            let result: Result
            do throws(CatalogError) {
                result = try await catalog.album(of: track).map(Result.found) ?? .notFound
            } catch {
                result = .failed(error)
            }
            if !Task.isCancelled { self.result = result }
        }
    }
}
