import Foundation
import Observation

/// Turns player readings and lyrics into what the island shows. Time always comes from the caller.
@MainActor @Observable public final class IslandModel {
    private enum Interval {
        static let playing: TimeInterval = 2
        static let idle: TimeInterval = 10
        static let unstable: TimeInterval = 0.5
        /// How long a stop or a failed read must last before the island hides.
        static let grace: TimeInterval = 2
        static let lyricsRetry: TimeInterval = 30
        /// How long lyrics follow the clock without the player confirming it. Longer gaps mean the Mac slept.
        static let clockTrust: TimeInterval = 10
    }

    /// Smaller differences are measurement noise. Following them could flip a line back and forth.
    private static let clockTolerance: TimeInterval = 0.15

    public private(set) var content: IslandContent = .hidden
    public private(set) var track: Track?
    public private(set) var frame = LyricFrame(current: nil, next: nil)
    public private(set) var isPlaying = false
    public private(set) var artwork: Data?
    public private(set) var offset: TimeInterval = 0
    /// Added to the offset of every song.
    public private(set) var globalOffset: TimeInterval
    public private(set) var hasLyrics = false
    /// Song time at which the current line began, which tells repeated lines apart.
    public private(set) var lineStart: TimeInterval?
    /// When the next line takes over, for scrolling lines that do not fit.
    public private(set) var lineEndsAt: Date?
    /// What the full-screen view shows. It does not depend on whether the island is hidden.
    public private(set) var stage = StageState.idle

    /// Full screen, or no screen with a notch.
    public var isBlocked = false {
        didSet { if isBlocked != oldValue { update(now: lastNow) } }
    }
    public var isUserHidden = false {
        didSet { if isUserHidden != oldValue { update(now: lastNow) } }
    }

    /// The full-screen lyrics are open, so the island would only repeat them.
    public var isStageVisible = false {
        didSet { if isStageVisible != oldValue { update(now: lastNow) } }
    }

    /// Called when `nextUpdate` changes between updates, so the caller can schedule again.
    @ObservationIgnored public var onScheduleChange: (@MainActor () -> Void)?

    @ObservationIgnored private let player: any PlayerSource
    @ObservationIgnored private let lyrics: any LyricsProviding
    @ObservationIgnored private let offsets: OffsetStore
    /// Waits before each new attempt. Music often has no cover yet when a song has just begun.
    @ObservationIgnored private let artworkRetries: [Duration]

    @ObservationIgnored private var reading: PlayerReading = .notRunning
    @ObservationIgnored private var lyricsResult: LyricsResult?
    @ObservationIgnored private var timeline = LyricTimeline(lines: [])
    @ObservationIgnored private var lastNow = Date.distantPast
    @ObservationIgnored private var lastReadAt = Date.distantPast
    @ObservationIgnored private var clockConfirmedAt = Date.distantPast
    @ObservationIgnored private var trackChangedAt = Date.distantPast
    @ObservationIgnored private var lyricsRequestedAt = Date.distantPast
    @ObservationIgnored private var pausedAt: Date?
    @ObservationIgnored private var unstableSince: Date?
    @ObservationIgnored private var isReading = false
    /// A refresh that was asked for while the player was still answering the previous one.
    @ObservationIgnored private var pendingRefresh: Date?
    @ObservationIgnored private var lyricsTask: Task<Void, Never>?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var cover: StageCover?
    @ObservationIgnored private var coverCount = 0

    public init(player: any PlayerSource, lyrics: any LyricsProviding, offsets: OffsetStore,
                artworkRetries: [Duration] = [.seconds(1), .seconds(3), .seconds(10)]) {
        self.artworkRetries = artworkRetries
        self.player = player
        self.lyrics = lyrics
        self.offsets = offsets
        globalOffset = offsets.global
    }

    /// Reads the player, then updates what is shown. Never has two reads waiting on a slow player:
    /// refreshes that come in meanwhile are answered together by one more read.
    public func refresh(now: Date) async {
        guard !isReading else {
            pendingRefresh = now
            return
        }
        isReading = true
        defer { isReading = false }
        var startedAt = now
        while true {
            lastReadAt = startedAt
            apply(await player.read(), now: startedAt)
            // The clock may have moved on while the player was answering.
            update(now: max(startedAt, lastNow))
            guard let pending = pendingRefresh else { return }
            pendingRefresh = nil
            startedAt = pending
        }
    }

    /// Updates what is shown from the clock alone.
    public func advance(now: Date) {
        update(now: now)
    }

    public func nextUpdate(after now: Date) -> (date: Date, needsRefresh: Bool) {
        let interval = unstableSince != nil ? Interval.unstable : isPlaying ? Interval.playing : Interval.idle
        let refreshAt = max(lastReadAt.addingTimeInterval(interval), now)

        var changes = [trackChangedAt.addingTimeInterval(IslandContent.trackInfoDuration)]
        if let pausedAt { changes.append(pausedAt.addingTimeInterval(IslandContent.pauseGrace)) }
        if lyricsResult == .failed { changes.append(lyricsRequestedAt.addingTimeInterval(Interval.lyricsRetry)) }
        if isPlaying, let time = lyricTime(at: now), let change = timeline.nextChange(after: time) {
            changes.append(now.addingTimeInterval(change - time))
        }
        let change = changes.filter { $0 > now }.min()
        // The read under way ends with a new schedule, so asking for another one now would only spin.
        if isReading { return (change ?? now.addingTimeInterval(Interval.idle), false) }
        if let change, change < refreshAt { return (change, false) }
        return (refreshAt, true)
    }

    public func adjustOffset(by delta: TimeInterval, now: Date) {
        setOffset(offset + delta, now: now)
    }

    public func resetOffset(now: Date) {
        setOffset(0, now: now)
    }

    public func setGlobalOffset(_ value: TimeInterval, now: Date) {
        offsets.global = value
        globalOffset = value
        update(now: now)
        onScheduleChange?()
    }

    public func send(_ command: PlayerCommand) {
        player.send(command)
    }

    private func setOffset(_ value: TimeInterval, now: Date) {
        guard let track else { return }
        offsets[track.key] = value
        offset = value
        update(now: now)
        onScheduleChange?()
    }

    private func apply(_ newReading: PlayerReading, now: Date) {
        if case .snapshot(let snapshot) = newReading, snapshot.state != .stopped, let newTrack = snapshot.track {
            unstableSince = nil
            clockConfirmedAt = now
            if let track, track.isSameSong(as: newTrack) {
                let updated = track.updated(from: newTrack)
                if updated != track { self.track = updated }
            } else {
                startTrack(newTrack, now: now)
            }
            if snapshot.state == .paused { pausedAt = pausedAt ?? now } else { pausedAt = nil }
            isPlaying = snapshot.state == .playing
            if !matchesCurrentClock(snapshot) { reading = newReading }
            return
        }

        let isPassing = newReading != .notRunning && newReading != .permissionDenied
        if isPassing, track != nil {
            let since = unstableSince ?? now
            unstableSince = since
            if now.timeIntervalSince(since) < Interval.grace { return }
        }
        unstableSince = nil
        reading = newReading
        clearTrack()
        cover = nil
    }

    private func matchesCurrentClock(_ snapshot: PlayerSnapshot) -> Bool {
        guard case .snapshot(let old) = reading, old.state == snapshot.state,
              let oldTrack = old.track, let newTrack = snapshot.track, oldTrack.isSameSong(as: newTrack) else { return false }
        return abs(old.position(at: snapshot.takenAt) - snapshot.position) < Self.clockTolerance
    }

    private func startTrack(_ newTrack: Track, now: Date) {
        clearTrack()
        track = newTrack
        trackChangedAt = now
        offset = offsets[newTrack.key]
        requestLyrics(for: newTrack, now: now)
        artworkTask = Task { [weak self, player, artworkRetries] in
            var data = await player.artwork()
            for wait in artworkRetries where data == nil {
                try? await Task.sleep(for: wait)
                if Task.isCancelled { return }
                data = await player.artwork()
            }
            guard !Task.isCancelled, let self else { return }
            artwork = data
            // Songs of one album share a cover, which should not fade into itself.
            if cover == nil || cover?.data != data {
                coverCount += 1
                cover = StageCover(id: coverCount, data: data)
            }
            update(now: lastNow)
            onScheduleChange?()
        }
    }

    private func clearTrack() {
        lyricsTask?.cancel()
        artworkTask?.cancel()
        track = nil
        artwork = nil
        isPlaying = false
        pausedAt = nil
        offset = 0
        lyricsResult = nil
        hasLyrics = false
        timeline = LyricTimeline(lines: [])
    }

    private func requestLyrics(for track: Track, now: Date) {
        lyricsRequestedAt = now
        lyricsResult = nil
        lyricsTask = Task { [weak self, lyrics] in
            let result = await lyrics.lyrics(for: track, now: now)
            guard !Task.isCancelled, let self else { return }
            lyricsResult = result
            if case .found(let lines) = result {
                timeline = LyricTimeline(lines: lines)
                hasLyrics = true
            }
            update(now: lastNow)
            onScheduleChange?()
        }
    }

    private func updateLineTiming(at time: TimeInterval?, now: Date) {
        let start = time.flatMap(timeline.currentStart(at:))
        let end = time.flatMap { time in
            timeline.nextChange(after: time).map { now.addingTimeInterval($0 - time) }
        }
        let isSameEnd = switch (end, lineEndsAt) {
        case (nil, nil): true
        case let (end?, old?): abs(end.timeIntervalSince(old)) < Self.clockTolerance
        default: false
        }
        if start != lineStart { lineStart = start }
        if !isSameEnd { lineEndsAt = end }
    }

    private func lyricTime(at now: Date) -> TimeInterval? {
        guard hasLyrics, case .snapshot(let snapshot) = reading else { return nil }
        return snapshot.position(at: now) + offset + globalOffset
    }

    private func currentStage(at now: Date) -> StageState {
        guard let track, case .snapshot(let snapshot) = reading else {
            var stage = StageState.idle
            if reading == .permissionDenied { stage.status = .permissionNeeded }
            return stage
        }
        let clock = StageClock(position: snapshot.position + offset + globalOffset, takenAt: snapshot.takenAt,
                               isPlaying: isPlaying, confirmedAt: clockConfirmedAt)
        return StageState(status: hasLyrics ? .lyrics : .titleOnly, track: track, cover: cover,
                          lines: timeline.stageLines(at: clock.time(at: now)), clock: clock, offset: offset, pausedAt: pausedAt)
    }

    private func update(now: Date) {
        lastNow = now
        if let track, lyricsResult == .failed, now.timeIntervalSince(lyricsRequestedAt) >= Interval.lyricsRetry {
            requestLyrics(for: track, now: now)
        }

        if !isPlaying || now.timeIntervalSince(clockConfirmedAt) <= Interval.clockTrust {
            let time = lyricTime(at: now)
            let newFrame = time.map(timeline.frame(at:)) ?? LyricFrame(current: nil, next: nil)
            if newFrame != frame { frame = newFrame }
            updateLineTiming(at: time, now: now)
        }
        let newContent = IslandContent.resolve(IslandInput(
            reading: reading, lyrics: lyricsResult, frame: frame,
            sinceTrackChange: now.timeIntervalSince(trackChangedAt),
            sincePause: pausedAt.map(now.timeIntervalSince), isSuppressed: isBlocked || isUserHidden || isStageVisible
        ))
        if newContent != content { content = newContent }
        let newStage = currentStage(at: now)
        if newStage != stage { stage = newStage }
    }
}
