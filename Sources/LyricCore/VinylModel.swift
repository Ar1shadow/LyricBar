import Foundation
import Observation

/// Turns a record that plays somewhere in the room into what the full-screen view shows.
/// Time always comes from the caller, as in `IslandModel`.
@MainActor @Observable public final class VinylModel {
    /// An album whose songs are being looked at. The record on the turntable goes on meanwhile.
    public struct Candidate {
        public let album: Album
        public fileprivate(set) var flips: Set<Int>
        /// The sides were worked out from the length of the songs.
        public fileprivate(set) var isGuessed: Bool
        public let lyrics: AlbumLyrics
    }

    private enum Interval {
        static let lyricsRetry: TimeInterval = 30
        /// Shorter than `StageClock.trust`, after which lyrics would stop.
        static let confirmation: TimeInterval = 5
    }

    private static let speedKey = "recordSpeed"

    /// Records that were played, the latest one first.
    public private(set) var records: [ShelfRecord] = []
    public private(set) var candidate: Candidate?
    /// The record on the turntable.
    public private(set) var record: ShelfRecord?
    public private(set) var currentLyrics: AlbumLyrics?
    public private(set) var stage = StageState.idle
    /// The record may have been turned over a moment ago.
    public private(set) var suggestsRestart = false
    /// A record is playing, or waits for the needle, for the other side, or to go on.
    public private(set) var isLoaded = false
    /// The Mac must not fall asleep, because the turntable does not wait.
    public private(set) var isRunning = false

    /// Called when `nextUpdate` changes between updates, so the caller can schedule again.
    @ObservationIgnored public var onScheduleChange: (@MainActor () -> Void)?

    @ObservationIgnored private let shelf: RecordShelf
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let offsets: OffsetStore
    @ObservationIgnored private let provider: (LyricsStore) -> any LyricsProviding
    @ObservationIgnored private let fetchCover: @Sendable (Album) async -> Data?

    @ObservationIgnored private var deck: RecordDeck?
    @ObservationIgnored private var timeline = LyricTimeline(lines: [])
    /// The song that `timeline` belongs to, once its lyrics were found.
    @ObservationIgnored private var timelineTrack: Int?
    @ObservationIgnored private var currentTrack: Int?
    @ObservationIgnored private var triedAt = Date.distantPast
    @ObservationIgnored private var lastNow = Date.distantPast
    @ObservationIgnored private var cover: StageCover?
    @ObservationIgnored private var coverCount = 0
    /// Files are written one after another, so that an older state never replaces a newer one.
    @ObservationIgnored private var writing: Task<Void, Never>?

    public init(shelf: RecordShelf, defaults: UserDefaults, offsets: OffsetStore,
                provider: @escaping (LyricsStore) -> any LyricsProviding, cover: @escaping @Sendable (Album) async -> Data?) {
        self.shelf = shelf
        self.defaults = defaults
        self.offsets = offsets
        self.provider = provider
        fetchCover = cover
    }

    // MARK: The shelf

    /// Call once, before anything is played.
    public func loadShelf() async {
        await shelf.removeLeftovers()
        records = await shelf.records()
    }

    /// The record on the turntable stays.
    public func remove(_ id: Int) async {
        guard id != record?.id else { return }
        if candidate?.album.id == id { closeCandidate() }
        records.removeAll { $0.id == id }
        write { [shelf] in try? await shelf.remove(id) }
        await writing?.value
    }

    /// Shows the songs of an album and begins to look for their lyrics.
    public func look(at album: Album, now: Date) {
        closeCandidate()
        if let record, record.id == album.id, let currentLyrics {
            candidate = Candidate(album: record.album, flips: record.flips, isGuessed: false, lyrics: currentLyrics)
            return
        }
        let known = records.first { $0.id == album.id }
        let guess = RecordDeck.guessedFlips(durations: album.tracks.map(\.duration), discs: album.tracks.map(\.disc))
        let lyrics = AlbumLyrics(album: album, provider: provider(shelf.lyricsStore(for: album.id)))
        candidate = Candidate(album: album, flips: known?.flips ?? guess, isGuessed: known == nil && !guess.isEmpty, lyrics: lyrics)
        lyrics.load(first: 0, now: now)
    }

    public func closeCandidate() {
        if let candidate, candidate.lyrics !== currentLyrics { candidate.lyrics.cancel() }
        candidate = nil
    }

    /// Marks a song as the first of another side, or takes the mark away.
    public func toggleFlip(at track: Int) {
        guard var candidate, track > 0, track < candidate.album.tracks.count else { return }
        candidate.flips.formSymmetricDifference([track])
        candidate.isGuessed = false
        self.candidate = candidate
        guard candidate.album.id == record?.id else { return }
        deck?.toggleFlip(at: track)
        update(now: lastNow)
        onScheduleChange?()
    }

    // MARK: Playing

    /// Puts the candidate on the turntable. It begins with `track` when the needle drops.
    public func start(at track: Int, now: Date) {
        guard let candidate else { return }
        if currentLyrics !== candidate.lyrics { currentLyrics?.cancel() }
        let album = candidate.album
        self.candidate = nil

        let stored = defaults.double(forKey: Self.speedKey)
        deck = RecordDeck(durations: album.tracks.map(\.duration), flips: candidate.flips, start: track,
                          speed: RecordDeck.speeds.contains(stored) ? stored : 1, now: now)
        let record = ShelfRecord(album: album, flips: candidate.flips, playedAt: now)
        let isSameAlbum = self.record?.id == album.id
        self.record = record
        records = [record] + records.filter { $0.id != album.id }
        write { [shelf] in try? await shelf.save(record) }

        currentTrack = nil
        currentLyrics = candidate.lyrics
        candidate.lyrics.onResult = { [weak self, weak lyrics = candidate.lyrics] _ in
            guard let self, currentLyrics === lyrics else { return }
            update(now: lastNow)
            onScheduleChange?()
        }
        if !isSameAlbum || cover == nil { loadCover(of: album) }
        update(now: now)
        onScheduleChange?()
    }

    public func send(_ command: PlayerCommand, now: Date) {
        switch command {
        case .playPause: deck?.playPause(at: now)
        case .next: deck?.next(at: now)
        case .previous: deck?.previous(at: now)
        }
        update(now: now)
        onScheduleChange?()
    }

    /// Moves the lyrics of this and all following songs. What was saved for single songs stays as it is.
    public func nudge(by delta: TimeInterval, now: Date) {
        deck?.nudge(by: delta, at: now)
        update(now: now)
        onScheduleChange?()
    }

    /// The Mac goes to sleep. By the time it wakes up, the record may be over.
    public func sleep(now: Date) {
        deck?.pause(at: now)
        update(now: now)
    }

    /// Updates what is shown from the clock alone.
    public func advance(now: Date) {
        update(now: now)
    }

    /// nil while nothing moves by itself.
    public func nextUpdate(after now: Date) -> Date? {
        guard let deck, let boundary = deck.nextBoundary(after: now) else { return nil }
        var dates = [boundary, now.addingTimeInterval(Interval.confirmation)]
        if let change = timeline.nextChange(after: stage.clock.time(at: now)) {
            dates.append(now.addingTimeInterval((change - stage.clock.time(at: now)) / deck.speed))
        }
        if let currentTrack, currentLyrics?.results[currentTrack] == .failed { dates.append(triedAt.addingTimeInterval(Interval.lyricsRetry)) }
        return dates.filter { $0 > now }.min()
    }

    // MARK: Updating

    private func update(now: Date) {
        lastNow = now
        deck?.advance(to: now)
        guard var record, let deck, deck.phase != .finished else { return unload() }
        if deck.flips != record.flips {
            record.flips = deck.flips
            self.record = record
            records = records.map { $0.id == record.id ? record : $0 }
            write { [shelf, record] in try? await shelf.save(record) }
        }
        // Without a correction there is nothing to remember, not even an ordinary speed.
        if deck.speed != 1 || defaults.object(forKey: Self.speedKey) != nil, defaults.double(forKey: Self.speedKey) != deck.speed {
            defaults.set(deck.speed, forKey: Self.speedKey)
        }

        let place = deck.place(at: now)
        followLyrics(of: place.track, now: now)
        let newStage = stage(of: deck, track: record.album.track(place.track), position: place.position, now: now)
        if newStage != stage { stage = newStage }
        let suggestsRestart = deck.suggestsRestart(at: now)
        if suggestsRestart != self.suggestsRestart { self.suggestsRestart = suggestsRestart }
        if !isLoaded { isLoaded = true }
        if isRunning != (deck.phase == .playing) { isRunning.toggle() }
    }

    private func followLyrics(of track: Int, now: Date) {
        if track != currentTrack {
            currentTrack = track
            timeline = LyricTimeline(lines: [])
            timelineTrack = nil
            triedAt = now
            currentLyrics?.retry(track, now: now)
            currentLyrics?.load(first: track, now: now)
        } else if currentLyrics?.results[track] == .failed, now.timeIntervalSince(triedAt) >= Interval.lyricsRetry {
            triedAt = now
            currentLyrics?.retry(track, now: now)
        }
        if timelineTrack == nil, case .found(let lines) = currentLyrics?.results[track] {
            timeline = LyricTimeline(lines: lines)
            timelineTrack = track
        }
    }

    private func stage(of deck: RecordDeck, track: Track, position: TimeInterval, now: Date) -> StageState {
        let status: StageStatus = switch deck.phase {
        case .waiting: .needle
        case .flipping: .flip
        default: timelineTrack == nil ? .titleOnly : .lyrics
        }
        let time = deck.stoppedAt ?? now
        let clock = StageClock(position: position + offsets[track.key], takenAt: time, isPlaying: deck.phase == .playing, confirmedAt: time, rate: deck.speed)
        return StageState(status: status, track: track, cover: cover, lines: timeline.stageLines(at: clock.position), clock: clock,
                          offset: deck.nudged, pausedAt: deck.stoppedAt)
    }

    private func unload() {
        guard isLoaded else { return }
        currentLyrics?.cancel()
        currentLyrics = nil
        deck = nil
        record = nil
        cover = nil
        currentTrack = nil
        timelineTrack = nil
        timeline = LyricTimeline(lines: [])
        stage = .idle
        suggestsRestart = false
        isLoaded = false
        isRunning = false
    }

    private func loadCover(of album: Album) {
        coverCount += 1
        let id = coverCount
        let saved = writing
        Task { [weak self, shelf, fetchCover] in
            var data = await shelf.cover(album.id)
            if data == nil {
                data = await fetchCover(album)
                // Covers are kept only for records that are on the shelf already.
                await saved?.value
                if let data { await shelf.saveCover(data, for: album.id) }
            }
            guard let self, id == coverCount, record?.id == album.id else { return }
            cover = StageCover(id: id, data: data)
            update(now: lastNow)
            onScheduleChange?()
        }
    }

    private func write(_ work: @escaping @Sendable () async -> Void) {
        writing = Task { [writing] in
            await writing?.value
            await work()
        }
    }
}
