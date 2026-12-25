import Foundation

/// A record that was played, with the sides as the user marked them.
public struct ShelfRecord: Equatable, Codable, Identifiable, Sendable {
    public let album: Album
    public var flips: Set<Int>
    public var playedAt: Date

    public var id: Int { album.id }

    public init(album: Album, flips: Set<Int>, playedAt: Date) {
        self.album = album
        self.flips = flips
        self.playedAt = playedAt
    }
}

/// Keeps the records that were played, so that they can be played again without a network.
/// Each has a folder with its songs, its cover and its lyrics.
public actor RecordShelf {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// The one played last comes first. Damaged ones are left out.
    public func records() -> [ShelfRecord] {
        folders().compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: Self.recordName)),
                  let record = try? JSONDecoder().decode(ShelfRecord.self, from: data), !record.album.tracks.isEmpty else { return nil }
            return record
        }
        .sorted { $0.playedAt > $1.playedAt }
    }

    public func save(_ record: ShelfRecord) throws {
        let folder = folder(for: record.id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(record).write(to: folder.appending(path: Self.recordName), options: .atomic)
    }

    public func cover(_ id: Int) -> Data? {
        try? Data(contentsOf: folder(for: id).appending(path: Self.coverName))
    }

    /// Does nothing for a record that is not on the shelf, which may have been removed in the meantime.
    public func saveCover(_ data: Data, for id: Int) {
        guard isComplete(folder(for: id)) else { return }
        // Losing a cover only costs another download.
        try? data.write(to: folder(for: id).appending(path: Self.coverName), options: .atomic)
    }

    /// Deletes a record with its cover and its lyrics.
    public func remove(_ id: Int) throws {
        do {
            try FileManager.default.removeItem(at: folder(for: id))
        } catch CocoaError.fileNoSuchFile {
            // It is gone already.
        }
    }

    /// Deletes lyrics of albums that were looked at but never played.
    public func removeLeftovers() {
        for folder in folders() where !isComplete(folder) { try? FileManager.default.removeItem(at: folder) }
    }

    public nonisolated func lyricsStore(for id: Int) -> LyricsStore {
        LyricsStore(directory: directory.appending(path: "\(id)/lyrics"))
    }

    private static let recordName = "record.json"
    private static let coverName = "cover"

    private func folder(for id: Int) -> URL { directory.appending(path: String(id)) }

    private func isComplete(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: Self.recordName).path(percentEncoded: false))
    }

    /// Only folders that this shelf could have made.
    private func folders() -> [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return all.filter { Int($0.lastPathComponent) != nil }
    }
}
