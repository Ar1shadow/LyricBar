import CryptoKit
import Foundation

public enum LyricsResult: Equatable, Sendable {
    case found([LyricLine])
    case notFound
    /// The lookup itself failed, so nothing is known about the track.
    case failed
}

extension Track {
    /// Identifies a recording in the cache and in saved offsets.
    public var key: String {
        [LyricsMatcher.normalize(title), LyricsMatcher.normalize(artist), String(Int(duration.rounded()))]
            .joined(separator: "|")
    }
}

public actor LyricsStore {
    static let notFoundLifetime: TimeInterval = 24 * 3600

    private struct Entry: Codable {
        /// nil records that the library had no lyrics.
        let lines: [LyricLine]?
        let savedAt: Date
    }

    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func load(_ key: String, now: Date) -> LyricsResult? {
        let file = file(for: key)
        guard let data = try? Data(contentsOf: file) else { return nil }
        guard let entry = try? JSONDecoder().decode(Entry.self, from: data) else {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        if let lines = entry.lines { return .found(lines) }
        return now.timeIntervalSince(entry.savedAt) < Self.notFoundLifetime ? .notFound : nil
    }

    public func save(_ result: LyricsResult, key: String, now: Date) {
        let entry: Entry
        switch result {
        case .found(let lines): entry = Entry(lines: lines, savedAt: now)
        case .notFound: entry = Entry(lines: nil, savedAt: now)
        case .failed: return
        }
        // Losing a cache write only costs another lookup.
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(entry).write(to: file(for: key), options: .atomic)
    }

    /// Deletes all cached lyrics. Saved offsets are kept, because the user set those by hand.
    public func removeAll() throws {
        do {
            try FileManager.default.removeItem(at: directory)
        } catch CocoaError.fileNoSuchFile {
            // Nothing has been cached yet.
        }
    }

    private func file(for key: String) -> URL {
        let name = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appending(path: "\(name).json")
    }
}

/// How many seconds earlier (positive) or later (negative) each track's lyrics are shown.
@MainActor public final class OffsetStore {
    private static let defaultsKey = "lyricOffsets"
    private static let globalKey = "globalLyricOffset"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Added for every song, because sound sent over AirPlay or Bluetooth arrives late.
    public var global: TimeInterval {
        get { defaults.double(forKey: Self.globalKey) }
        set { defaults.set(newValue, forKey: Self.globalKey) }
    }

    public subscript(key: String) -> TimeInterval {
        get { (defaults.dictionary(forKey: Self.defaultsKey)?[key] as? TimeInterval) ?? 0 }
        set {
            var all = defaults.dictionary(forKey: Self.defaultsKey) ?? [:]
            all[key] = newValue == 0 ? nil : newValue
            defaults.set(all, forKey: Self.defaultsKey)
        }
    }
}
