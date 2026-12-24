import Foundation

public enum IslandContent: Equatable, Sendable {
    case hidden
    /// Only as large as the notch, so nothing shows until the user points at it.
    case collapsed
    case permissionNeeded
    case trackInfo(Track)
    case lyrics(LyricFrame)
}

public struct IslandInput: Sendable {
    public var reading: PlayerReading
    /// nil while the lookup is still running.
    public var lyrics: LyricsResult?
    public var frame: LyricFrame
    public var sinceTrackChange: TimeInterval
    /// nil unless playback is paused.
    public var sincePause: TimeInterval?
    public var isSuppressed: Bool

    public init(reading: PlayerReading, lyrics: LyricsResult?, frame: LyricFrame,
                sinceTrackChange: TimeInterval, sincePause: TimeInterval?, isSuppressed: Bool) {
        self.reading = reading
        self.lyrics = lyrics
        self.frame = frame
        self.sinceTrackChange = sinceTrackChange
        self.sincePause = sincePause
        self.isSuppressed = isSuppressed
    }
}

extension IslandContent {
    static let trackInfoDuration: TimeInterval = 2
    static let pauseGrace: TimeInterval = 3

    public static func resolve(_ input: IslandInput) -> IslandContent {
        if input.isSuppressed { return .hidden }
        if input.reading == .permissionDenied { return .permissionNeeded }
        guard case .snapshot(let snapshot) = input.reading, snapshot.state != .stopped,
              let track = snapshot.track else { return .hidden }
        if let sincePause = input.sincePause, sincePause >= pauseGrace { return .collapsed }
        if input.sinceTrackChange >= trackInfoDuration, case .found = input.lyrics { return .lyrics(input.frame) }
        return .trackInfo(track)
    }
}
