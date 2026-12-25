import Foundation

/// Where the lyrics are, with all offsets included.
public struct StageClock: Equatable, Sendable {
    /// How long the clock runs without the player confirming it. Longer gaps mean the Mac slept.
    public static let trust: TimeInterval = 10

    public let position: TimeInterval
    public let takenAt: Date
    public let isPlaying: Bool
    public let confirmedAt: Date
    /// Seconds of the song that pass in one second. Turntables are not exact.
    public let rate: Double

    public init(position: TimeInterval, takenAt: Date, isPlaying: Bool, confirmedAt: Date, rate: Double = 1) {
        self.position = position
        self.takenAt = takenAt
        self.isPlaying = isPlaying
        self.confirmedAt = confirmedAt
        self.rate = rate
    }

    public func time(at now: Date) -> TimeInterval {
        guard isPlaying else { return position }
        return position + min(now, confirmedAt.addingTimeInterval(Self.trust)).timeIntervalSince(takenAt) * rate
    }
}

public enum StageStatus: Equatable, Sendable {
    case idle
    case permissionNeeded
    /// A song without timed lyrics, or whose lyrics are still being looked up.
    case titleOnly
    case lyrics
    /// A record waits for the needle to drop.
    case needle
    /// A record has to be turned over.
    case flip
}

public struct StageCover: Equatable, Sendable {
    public let id: Int
    /// nil when the cover could not be read.
    public let data: Data?

    public init(id: Int, data: Data?) {
        self.id = id
        self.data = data
    }

    public static func == (left: StageCover, right: StageCover) -> Bool { left.id == right.id }
}

/// Everything the full-screen view needs to know about the music, whatever plays it.
public struct StageState: Equatable, Sendable {
    public var status: StageStatus
    public var track: Track?
    /// Stays the cover of the previous song until the new one has been read.
    public var cover: StageCover?
    public var lines: StageLines
    public var clock: StageClock
    /// What the user set for this song. The clock includes it already.
    public var offset: TimeInterval
    public var pausedAt: Date?

    public init(status: StageStatus, track: Track?, cover: StageCover?, lines: StageLines, clock: StageClock,
                offset: TimeInterval, pausedAt: Date?) {
        self.status = status
        self.track = track
        self.cover = cover
        self.lines = lines
        self.clock = clock
        self.offset = offset
        self.pausedAt = pausedAt
    }

    public static let idle = StageState(
        status: .idle, track: nil, cover: nil, lines: StageLines(previous: nil, current: nil, next: nil),
        clock: StageClock(position: 0, takenAt: .distantPast, isPlaying: false, confirmedAt: .distantPast), offset: 0, pausedAt: nil)
}

public enum StageFont: String, CaseIterable, Codable, Sendable {
    case followStyle, standard, pixel, script
}

/// How a song is shown: chosen by its genre, or by the user for its album.
public struct StageLook: Equatable, Sendable {
    public var motion: MotionStyle
    public var strength: MotionStrength
    public var font: StageFont

    public init(motion: MotionStyle, strength: MotionStrength, font: StageFont) {
        self.motion = motion
        self.strength = strength
        self.font = font
    }
}
