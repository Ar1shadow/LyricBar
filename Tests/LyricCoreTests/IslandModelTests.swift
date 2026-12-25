import Foundation
import Testing
@testable import LyricCore

@MainActor final class FakePlayer: PlayerSource {
    var reading: PlayerReading = .notRunning
    var onChange: (@MainActor () -> Void)?
    private(set) var commands: [PlayerCommand] = []
    private(set) var readCount = 0
    /// Makes reads wait, like Music when it is busy.
    var isStalled = false

    func read() async -> PlayerReading {
        readCount += 1
        while isStalled { try? await Task.sleep(for: .milliseconds(1)) }
        return reading
    }

    func send(_ command: PlayerCommand) { commands.append(command) }

    /// Answers for the coming artwork reads, in order. Every later read gives `Data([1])`.
    var artworkAnswers: [Data?] = []
    /// Titles of songs whose artwork is not answered yet.
    var stalledArtwork: Set<String> = []
    private(set) var artworkReads: [String] = []

    func artwork() async -> Data? {
        guard case .snapshot(let snapshot) = reading, let title = snapshot.track?.title else { return nil }
        artworkReads.append(title)
        let answer = artworkAnswers.isEmpty ? Data([1]) : artworkAnswers.removeFirst()
        while stalledArtwork.contains(title) { try? await Task.sleep(for: .milliseconds(1)) }
        return answer
    }

    func set(_ track: Track?, _ state: PlayerState = .playing, position: TimeInterval = 0, at date: Date) {
        reading = .snapshot(PlayerSnapshot(track: track, state: state, position: position, takenAt: date))
    }
}

/// Answers each lookup only when the test releases it.
actor GatedLyrics: LyricsProviding {
    private(set) var requested: [String] = []
    private var waiting: [String: [CheckedContinuation<LyricsResult, Never>]] = [:]
    private var ready: [String: LyricsResult] = [:]

    func lyrics(for track: Track, now: Date) async -> LyricsResult {
        requested.append(track.title)
        if let result = ready[track.title] { return result }
        return await withCheckedContinuation { waiting[track.title, default: []].append($0) }
    }

    func release(_ title: String, _ result: LyricsResult) {
        ready[title] = result
        waiting.removeValue(forKey: title)?.forEach { $0.resume(returning: result) }
    }
}

@MainActor @Suite struct IslandModelTests {
    let start = Date(timeIntervalSince1970: 1_000_000)
    let player = FakePlayer()
    let lyrics = GatedLyrics()
    let model: IslandModel

    static let song = Track(title: "歌一", artist: "甲", album: "", duration: 200)
    static let other = Track(title: "歌二", artist: "甲", album: "", duration: 180)
    static let lines: [LyricLine] = [
        .init(time: 10, text: "甲"), .init(time: 20, text: "乙"), .init(time: 24, text: ""),
        .init(time: 27, text: "丙"), .init(time: 30, text: ""), .init(time: 40, text: "丁"), .init(time: 45, text: ""),
    ]

    init() {
        let defaults = MemoryDefaults()
        model = IslandModel(player: player, lyrics: lyrics, offsets: OffsetStore(defaults: defaults))
    }

    func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    /// Lets work started by the model finish, failing the test if it never does.
    func eventually(_ condition: () async -> Bool) async {
        for _ in 0..<2000 {
            if await condition() { return }
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("condition never became true")
    }

    /// Plays `song` with its lyrics loaded, read at second 0.
    func play(position: TimeInterval) async {
        await lyrics.release("歌一", .found(Self.lines))
        player.set(Self.song, position: position, at: at(0))
        await model.refresh(now: at(0))
        await eventually { model.hasLyrics }
    }

    @Test func showsTrackInfoThenLyrics() async {
        await play(position: 11)
        model.advance(now: at(1))
        #expect(model.content == .trackInfo(Self.song))
        model.advance(now: at(2))
        #expect(model.content == .lyrics(LyricFrame(current: "甲", next: "乙")))
    }

    @Test func followsSeekOnRefresh() async {
        await play(position: 15)
        player.set(Self.song, position: 41, at: at(3))
        await model.refresh(now: at(3))
        #expect(model.content == .lyrics(LyricFrame(current: "丁", next: nil)))
    }

    @Test func restartsOnRepeatOne() async {
        await play(position: 41)
        player.set(Self.song, position: 0, at: at(3))
        await model.refresh(now: at(3))
        #expect(model.content == .lyrics(LyricFrame(current: nil, next: "甲")))
    }

    @Test func tinyClockCorrectionDoesNotFlipTheLineBack() async {
        await play(position: 18)
        model.advance(now: at(2.02))
        #expect(model.frame.current == "乙")
        player.set(Self.song, position: 19.97, at: at(2.02))
        await model.refresh(now: at(2.02))
        #expect(model.frame.current == "乙")
    }

    @Test func ignoresLateLyricsFromPreviousTrack() async {
        player.set(Self.song, at: at(0))
        await model.refresh(now: at(0))
        await eventually { await lyrics.requested == ["歌一"] }
        player.set(Self.other, position: 11, at: at(1))
        await model.refresh(now: at(1))
        await eventually { await lyrics.requested == ["歌一", "歌二"] }
        await lyrics.release("歌一", .found(Self.lines))
        try? await Task.sleep(for: .milliseconds(20))
        model.advance(now: at(5))
        #expect(model.content == .trackInfo(Self.other))
    }

    @Test func hidesWhenMusicQuits() async {
        await play(position: 11)
        player.reading = .notRunning
        await model.refresh(now: at(3))
        #expect(model.content == .hidden)
        #expect(model.track == nil)
    }

    @Test func keepsContentThroughBriefStopOrFailure() async {
        await play(position: 11)
        model.advance(now: at(3))
        for reading in [PlayerReading.unavailable, .snapshot(.init(track: nil, state: .stopped, position: 0, takenAt: at(3)))] {
            player.set(Self.song, position: 14, at: at(3))
            await model.refresh(now: at(3))
            player.reading = reading
            await model.refresh(now: at(4))
            #expect(model.content == .lyrics(LyricFrame(current: "甲", next: "乙")))
            #expect(model.nextUpdate(after: at(4)).date == at(4.5))
            await model.refresh(now: at(5.9))
            #expect(model.content == .lyrics(LyricFrame(current: "甲", next: "乙")))
        }
        await model.refresh(now: at(6))
        #expect(model.content == .hidden)
    }

    @Test func retriesFailedLyricsAfter30Seconds() async {
        await lyrics.release("歌一", .failed)
        player.set(Self.song, at: at(0))
        await model.refresh(now: at(0))
        await eventually { await lyrics.requested.count == 1 }
        try? await Task.sleep(for: .milliseconds(20))
        model.advance(now: at(29))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(await lyrics.requested.count == 1)
        model.advance(now: at(30))
        await eventually { await lyrics.requested.count == 2 }
    }

    @Test func positiveOffsetShowsLyricsEarlierAndIsRemembered() async {
        await play(position: 6.6)
        model.advance(now: at(3))
        #expect(model.frame.current == nil)
        model.adjustOffset(by: 0.5, now: at(3))
        #expect(model.frame.current == "甲")

        await lyrics.release("歌二", .notFound)
        player.set(Self.other, at: at(4))
        await model.refresh(now: at(4))
        #expect(model.offset == 0)
        player.set(Self.song, at: at(5))
        await model.refresh(now: at(5))
        #expect(model.offset == 0.5)
        model.resetOffset(now: at(5))
        #expect(model.offset == 0)
    }

    @Test func collapsesThreeSecondsAfterPausingAndReturns() async {
        await play(position: 11)
        player.set(Self.song, .paused, position: 13, at: at(3))
        await model.refresh(now: at(3))
        #expect(model.isPlaying == false)
        #expect(model.nextUpdate(after: at(3)).date == at(6))
        model.advance(now: at(6))
        #expect(model.content == .collapsed)
        player.set(Self.song, position: 13, at: at(8))
        await model.refresh(now: at(8))
        #expect(model.content == .lyrics(LyricFrame(current: "甲", next: "乙")))
    }

    @Test func schedulesTheEarliestUpdate() async {
        await play(position: 9)
        // The first line starts at 1 s, before the track info ends and the player is read again at 2 s.
        #expect(abs(model.nextUpdate(after: at(0)).date.timeIntervalSince(at(1))) < 0.001)
        #expect(model.nextUpdate(after: at(0)).needsRefresh == false)
        #expect(model.nextUpdate(after: at(1.5)).date == at(2))
        #expect(model.nextUpdate(after: at(1.5)).needsRefresh)
        player.reading = .notRunning
        await model.refresh(now: at(3))
        #expect(model.nextUpdate(after: at(3)).date == at(13))
    }

    @Test func missedNotificationIsCorrected() async {
        await play(position: 11)
        await lyrics.release("歌二", .notFound)
        player.set(Self.other, at: at(2))
        await model.refresh(now: at(2))
        #expect(model.track == Self.other)
        #expect(model.content == .trackInfo(Self.other))
    }

    @Test func hidingByTheUserTakesEffectAtOnce() async {
        await play(position: 11)
        model.advance(now: at(3))
        model.isUserHidden = true
        #expect(model.content == .hidden)
        model.isUserHidden = false
        #expect(model.content == .lyrics(LyricFrame(current: "甲", next: "乙")))
        model.isBlocked = true
        #expect(model.content == .hidden)
    }

    @Test func slowPlayerIsAskedOnceAndItsAnswerIsUsed() async {
        await play(position: 11)
        let before = player.readCount
        player.isStalled = true
        let slow = Task { await model.refresh(now: at(3)) }
        await eventually { player.readCount == before + 1 }
        let more = [3.5, 4].map { second in Task { await model.refresh(now: at(second)) } }
        try? await Task.sleep(for: .milliseconds(20))
        #expect(player.readCount == before + 1)
        // Nothing to read until the answer arrives, so the caller must not be told to refresh at once.
        #expect(model.nextUpdate(after: at(6)).needsRefresh == false)
        #expect(model.nextUpdate(after: at(6)).date > at(6))

        player.set(Self.other, at: at(5))
        player.isStalled = false
        await slow.value
        for task in more { await task.value }
        #expect(model.track == Self.other)
        // The refreshes that came in meanwhile are answered by a single extra read.
        #expect(player.readCount == before + 2)
    }

    @Test func finishedReadDoesNotTurnTheClockBack() async {
        await play(position: 17)
        player.isStalled = true
        let slow = Task { await model.refresh(now: at(2)) }
        await Task.yield()
        model.advance(now: at(3.5))
        #expect(model.frame.current == "乙")
        player.isStalled = false
        await slow.value
        #expect(model.frame.current == "乙")
    }

    @Test func changingTheOffsetAsksForANewSchedule() async {
        await play(position: 11)
        var calls = 0
        model.onScheduleChange = { calls += 1 }
        model.adjustOffset(by: 0.5, now: at(3))
        #expect(calls == 1)
    }

    @Test func repeatedLineGetsANewStartAndEnd() async {
        await lyrics.release("歌一", .found([.init(time: 3, text: "副歌"), .init(time: 8, text: "副歌"), .init(time: 12, text: "尾")]))
        player.set(Self.song, position: 0, at: at(0))
        await model.refresh(now: at(0))
        await eventually { model.hasLyrics }
        model.advance(now: at(4))
        #expect(model.lineStart == 3)
        #expect(model.lineEndsAt == at(8))
        model.advance(now: at(9))
        #expect(model.frame.current == "副歌")
        #expect(model.lineStart == 8)
        #expect(model.lineEndsAt == at(12))
    }

    @Test func wakingKeepsTheOldLineUntilMusicAnswers() async {
        await play(position: 11)
        model.advance(now: at(3))
        // The clock ran on during an hour of sleep, but the song did not.
        model.advance(now: at(3600))
        #expect(model.frame.current == "甲")
        player.set(Self.song, position: 21, at: at(3600))
        await model.refresh(now: at(3600))
        #expect(model.frame.current == "乙")
    }

    @Test func tinyLengthDifferenceIsStillTheSameSong() async {
        await play(position: 11)
        model.advance(now: at(3))
        // Announcements give whole milliseconds, scripts give fractions of them.
        player.set(Track(title: "歌一", artist: "甲", album: "", duration: 200.0004), position: 14, at: at(3))
        await model.refresh(now: at(3))
        #expect(model.content == .lyrics(LyricFrame(current: "甲", next: "乙")))
        #expect(await lyrics.requested.count == 1)
    }

    @Test func globalOffsetAddsToEverySongAndIsRemembered() async throws {
        let defaults = MemoryDefaults()
        let model = IslandModel(player: player, lyrics: lyrics, offsets: OffsetStore(defaults: defaults))
        await lyrics.release("歌一", .found(Self.lines))
        player.set(Self.song, position: 8, at: at(0))
        await model.refresh(now: at(0))
        await eventually { model.hasLyrics }
        var calls = 0
        model.onScheduleChange = { calls += 1 }

        model.adjustOffset(by: 0.5, now: at(3))
        #expect(model.frame.current == "甲")
        model.setGlobalOffset(-2, now: at(3))
        #expect(model.frame.current == nil)
        #expect(calls == 2)
        // The song keeps its own setting.
        #expect(model.offset == 0.5)
        #expect(IslandModel(player: player, lyrics: lyrics, offsets: OffsetStore(defaults: defaults)).globalOffset == -2)
    }

    @Test func loadsArtworkForTheTrack() async {
        await play(position: 0)
        await eventually { model.artwork == Data([1]) }
    }

    @Test func forwardsCommands() {
        model.send(.next)
        #expect(player.commands == [.next])
    }

    // MARK: Full screen

    @Test func stageShowsLyricsAtOnce() async {
        await play(position: 11)
        #expect(model.content == .trackInfo(Self.song))
        #expect(model.stage.status == .lyrics)
        #expect(model.stage.track == Self.song)
    }

    @Test func stageStaysWhenPaused() async {
        await play(position: 11)
        player.set(Self.song, .paused, position: 13, at: at(3))
        await model.refresh(now: at(3))
        model.advance(now: at(8))
        #expect(model.content == .collapsed)
        #expect(model.stage.status == .lyrics)
        #expect(model.stage.clock.isPlaying == false)
        #expect(model.stage.pausedAt == at(3))
        #expect(model.stage.lines.current?.text == "甲")
    }

    @Test func stageLinesFollowTheTimeline() async {
        await play(position: 25)
        #expect(model.stage.lines.current == TimedLine(text: "乙", start: 20, end: 27))
        #expect(model.stage.lines.next == "丙")
        model.advance(now: at(3))
        #expect(model.stage.lines.current?.text == "丙")
    }

    @Test func stageClockIncludesBothOffsets() async {
        await play(position: 15)
        model.adjustOffset(by: 0.5, now: at(0))
        model.setGlobalOffset(-2, now: at(0))
        #expect(model.stage.clock.time(at: at(0)) == 13.5)
        #expect(model.stage.offset == 0.5)
    }

    @Test func visibleStageHidesTheIsland() async {
        await play(position: 11)
        model.isStageVisible = true
        #expect(model.content == .hidden)
        #expect(model.stage.status == .lyrics)
        #expect(!model.isUserHidden)
        model.isStageVisible = false
        #expect(model.content != .hidden)
    }

    @Test func stageReportsPermissionWhileIslandIsHidden() async {
        model.isBlocked = true
        player.reading = .permissionDenied
        await model.refresh(now: at(0))
        #expect(model.content == .hidden)
        #expect(model.stage.status == .permissionNeeded)
    }

    @Test func stageIsIdleWithoutMusic() async {
        await play(position: 11)
        await eventually { model.stage.cover != nil }
        player.reading = .notRunning
        await model.refresh(now: at(3))
        #expect(model.stage.status == .idle)
        #expect(model.stage.track == nil)
        #expect(model.stage.cover == nil)
        #expect(model.stage.lines == StageLines(previous: nil, current: nil, next: nil))
    }

    @Test func stageShowsTitleWithoutLyrics() async {
        player.set(Self.song, at: at(0))
        await model.refresh(now: at(0))
        #expect(model.stage.status == .titleOnly)
        await lyrics.release("歌一", .notFound)
        try? await Task.sleep(for: .milliseconds(20))
        #expect(model.stage.status == .titleOnly)
        await lyrics.release("歌二", .failed)
        player.set(Self.other, at: at(1))
        await model.refresh(now: at(1))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(model.stage.status == .titleOnly)
        #expect(model.stage.track == Self.other)
    }

    @Test func coverStaysUntilTheNextOneArrives() async throws {
        player.artworkAnswers = [Data([1]), Data([2])]
        await play(position: 11)
        await eventually { model.stage.cover != nil }
        let first = try #require(model.stage.cover)
        player.stalledArtwork = ["歌二"]
        player.set(Self.other, at: at(3))
        await model.refresh(now: at(3))
        await eventually { player.artworkReads.last == "歌二" }
        #expect(model.stage.cover == first)
        // The island never showed the cover of another song.
        #expect(model.artwork == nil)
        player.stalledArtwork = []
        await eventually { model.stage.cover != first }
        #expect(model.stage.cover?.data == Data([2]))
    }

    @Test func theSameCoverStaysForTheNextSongOfAnAlbum() async throws {
        await play(position: 11)
        await eventually { model.stage.cover != nil }
        let first = try #require(model.stage.cover)
        player.set(Self.other, at: at(3))
        await model.refresh(now: at(3))
        await eventually { model.artwork != nil }
        // A new cover would fade in although it looks the same.
        #expect(model.stage.cover == first)
    }

    @Test func coverIsGivenUpAfterAllRetries() async throws {
        let defaults = MemoryDefaults()
        let model = IslandModel(player: player, lyrics: lyrics, offsets: OffsetStore(defaults: defaults), artworkRetries: [.zero, .zero])
        player.set(Self.song, at: at(0))
        await model.refresh(now: at(0))
        await eventually { model.stage.cover != nil }
        let first = try #require(model.stage.cover)
        player.artworkAnswers = [nil, nil, nil, Data([9])]
        player.set(Self.other, at: at(1))
        await model.refresh(now: at(1))
        await eventually { model.stage.cover != first }
        #expect(model.stage.cover?.data == nil)
        #expect(player.artworkReads.filter { $0 == "歌二" }.count == 3)
    }

    @Test func lateCoverOfASkippedSongIsIgnored() async {
        player.stalledArtwork = ["歌一"]
        player.artworkAnswers = [Data([1]), Data([2])]
        await play(position: 11)
        await eventually { player.artworkReads == ["歌一"] }
        player.set(Self.other, at: at(1))
        await model.refresh(now: at(1))
        await eventually { model.stage.cover?.data == Data([2]) }
        player.stalledArtwork = []
        try? await Task.sleep(for: .milliseconds(20))
        #expect(model.stage.cover?.data == Data([2]))
        #expect(model.artwork == Data([2]))
    }

    static let songWithGenre = Track(title: "歌一", artist: "甲", album: "", duration: 200, albumArtist: "甲乙", genre: "Jazz")

    @Test func genreArrivingLaterKeepsTheSong() async {
        await play(position: 11)
        player.set(Self.songWithGenre, position: 14, at: at(3))
        await model.refresh(now: at(3))
        #expect(model.stage.track?.genre == "Jazz")
        #expect(model.stage.track?.albumArtist == "甲乙")
        #expect(await lyrics.requested.count == 1)
    }

    @Test func genreIsNotLostToAPoorerReading() async {
        await lyrics.release("歌一", .found(Self.lines))
        player.set(Self.songWithGenre, position: 11, at: at(0))
        await model.refresh(now: at(0))
        player.set(Self.song, position: 14, at: at(3))
        await model.refresh(now: at(3))
        #expect(model.stage.track?.genre == "Jazz")
        #expect(model.stage.track?.albumArtist == "甲乙")
    }
}
