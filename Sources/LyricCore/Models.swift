import Foundation

public struct Track: Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    /// Seconds, or 0 when the player does not report a length.
    public let duration: TimeInterval
    /// Empty when the player does not say, like `genre`. Neither takes part in telling songs apart.
    public let albumArtist: String
    public let genre: String

    public init(title: String, artist: String, album: String, duration: TimeInterval, albumArtist: String = "", genre: String = "") {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.albumArtist = albumArtist
        self.genre = genre
    }

    /// Music announces lengths in whole milliseconds but gives scripts finer ones, so they never match exactly.
    func isSameSong(as other: Track) -> Bool {
        title == other.title && artist == other.artist && album == other.album
            && abs(duration - other.duration) < 0.01
    }

    /// Tells albums apart. nil for a song without one.
    var albumKey: String? {
        guard !album.isEmpty else { return nil }
        return [albumArtist.isEmpty ? artist : albumArtist, album].map(LyricsMatcher.normalize).joined(separator: "|")
    }

    /// Announcements and scripts do not always know the same details.
    func updated(from other: Track) -> Track {
        Track(title: title, artist: artist, album: album, duration: duration,
              albumArtist: other.albumArtist.isEmpty ? albumArtist : other.albumArtist,
              genre: other.genre.isEmpty ? genre : other.genre)
    }
}

public enum PlayerState: Equatable, Sendable {
    case playing, paused, stopped
}

public struct PlayerSnapshot: Equatable, Sendable {
    public let track: Track?
    public let state: PlayerState
    public let position: TimeInterval
    public let takenAt: Date

    public init(track: Track?, state: PlayerState, position: TimeInterval, takenAt: Date) {
        self.track = track
        self.state = state
        self.position = position
        self.takenAt = takenAt
    }

    public func position(at now: Date) -> TimeInterval {
        state == .playing ? position + now.timeIntervalSince(takenAt) : position
    }
}

public enum PlayerReading: Equatable, Sendable {
    case notRunning
    case permissionDenied
    /// The player is running but did not answer usefully this time.
    case unavailable
    case snapshot(PlayerSnapshot)
}

public struct LyricLine: Equatable, Codable, Sendable {
    public let time: TimeInterval
    /// Empty for a timed blank line, which marks where singing stops.
    public let text: String

    public init(time: TimeInterval, text: String) {
        self.time = time
        self.text = text
    }
}

public struct LyricFrame: Equatable, Sendable {
    public let current: String?
    public let next: String?

    public init(current: String?, next: String?) {
        self.current = current
        self.next = next
    }
}
