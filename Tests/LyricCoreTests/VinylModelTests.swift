import Foundation
import Testing
@testable import LyricCore

/// Covers that arrive only when the test releases them.
private actor GatedCovers {
    private var ready: [Int: Data?] = [:]
    private(set) var asked: [Int] = []

    func cover(_ album: Album) async -> Data? {
        asked.append(album.id)
        while ready[album.id] == nil { try? await Task.sleep(for: .milliseconds(1)) }
        return ready[album.id]!
    }

    func release(_ id: Int, _ data: Data?) { ready.updateValue(data, forKey: id) }
}

@MainActor @Suite struct VinylModelTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private let directory = temporaryDirectory()
    private let defaults = UserDefaults(suiteName: "LyricBarTests-\(UUID().uuidString)")!
    private let lyrics = GatedLyrics()
    private let covers = GatedCovers()
    private let model: VinylModel

    private static let lines: [LyricLine] = [.init(time: 10, text: "甲"), .init(time: 20, text: "乙"), .init(time: 95, text: "丙")]

    init() { model = Self.make(directory, defaults, lyrics, covers) }

    private static func make(_ directory: URL, _ defaults: UserDefaults, _ lyrics: GatedLyrics, _ covers: GatedCovers) -> VinylModel {
        VinylModel(shelf: RecordShelf(directory: directory), defaults: defaults, offsets: OffsetStore(defaults: defaults),
                   provider: { _ in lyrics }, cover: { await covers.cover($0) })
    }

    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    private func eventually(_ location: SourceLocation = #_sourceLocation, _ condition: () async -> Bool) async {
        for _ in 0..<2000 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("condition never became true", sourceLocation: location)
    }

    /// Lyrics for every song, needle dropped at 0.
    private func play(_ album: Album = .invented(1), flips: Set<Int> = []) async {
        for track in album.tracks { await lyrics.release(track.title, .found(Self.lines)) }
        await covers.release(album.id, Data([1]))
        model.look(at: album, now: at(-20))
        for track in flips { model.toggleFlip(at: track) }
        model.start(at: 0, now: at(-10))
        await eventually { model.currentLyrics?.found.count == album.tracks.count }
        model.send(.playPause, now: at(0))
    }

    @Test func waitsForTheNeedle() async {
        #expect(!model.isLoaded)
        #expect(model.stage == .idle)
        await lyrics.release("Song 1-1", .found(Self.lines))
        model.look(at: .invented(1), now: at(0))
        #expect(!model.isLoaded)
        model.start(at: 1, now: at(5))
        #expect(model.isLoaded)
        #expect(!model.isRunning)
        #expect(model.candidate == nil)
        #expect(model.stage.status == .needle)
        #expect(model.stage.track?.title == "Song 1-1")
        #expect(model.stage.pausedAt == at(5))
        #expect(model.nextUpdate(after: at(6)) == nil)
        await eventually { model.currentLyrics?.found.contains(1) == true }
        model.send(.playPause, now: at(8))
        #expect(model.isRunning)
        #expect(model.stage.status == .lyrics)
        #expect(model.stage.clock.time(at: at(17)) == 9)
        #expect(model.stage.pausedAt == nil)
        model.advance(now: at(20))
        #expect(model.stage.lines.current?.text == "甲")
    }

    @Test func showsTheNextSongRightAtTheBoundary() async {
        await play()
        model.advance(now: at(96))
        #expect(model.stage.lines.current?.text == "丙")
        #expect(model.nextUpdate(after: at(96)) == at(100))
        model.advance(now: at(100))
        #expect(model.stage.track?.title == "Song 1-1")
        #expect(model.stage.lines.current == nil)
        #expect(model.stage.lines.next == "甲")
        #expect(model.stage.lines.previous == nil)
        #expect(model.nextUpdate(after: at(100)) == at(105))
        #expect(model.nextUpdate(after: at(108)) == at(110))
        #expect(model.stage.clock.confirmedAt == at(100))
    }

    @Test func titleOnlyWithoutLyrics() async {
        await lyrics.release("Song 1-0", .notFound)
        model.look(at: .invented(1), now: at(0))
        model.start(at: 0, now: at(0))
        model.send(.playPause, now: at(0))
        #expect(model.stage.status == .titleOnly)
        await eventually { model.currentLyrics?.results[0] == .notFound }
        model.advance(now: at(1))
        #expect(model.stage.status == .titleOnly)
    }

    @Test func lyricsThatArriveLateAreShownAtOnce() async {
        model.look(at: .invented(1), now: at(0))
        model.start(at: 0, now: at(0))
        model.send(.playPause, now: at(0))
        model.advance(now: at(12))
        var changes = 0
        model.onScheduleChange = { changes += 1 }
        await lyrics.release("Song 1-0", .found(Self.lines))
        await eventually { model.stage.status == .lyrics }
        #expect(model.stage.lines.current?.text == "甲")
        #expect(changes > 0)
    }

    @Test func appliesTheOffsetOfTheSong() async {
        let key = Album.invented(1).track(0).key
        let offsets = OffsetStore(defaults: defaults)
        offsets[key] = 1
        offsets.global = -3
        await play()
        #expect(model.stage.clock.time(at: at(5)) == 6)
        #expect(model.stage.offset == 0)
        model.nudge(by: 0.5, now: at(5))
        #expect(model.stage.clock.time(at: at(5)) == 6.5)
        #expect(model.stage.offset == 0.5)
        #expect(offsets[key] == 1)
    }

    @Test func turnsTheRecordOver() async {
        await play(flips: [1])
        model.advance(now: at(130))
        #expect(model.stage.status == .flip)
        #expect(model.stage.track?.title == "Song 1-1")
        #expect(model.stage.pausedAt == at(100))
        #expect(model.isLoaded)
        #expect(!model.isRunning)
        model.send(.playPause, now: at(200))
        model.advance(now: at(210))
        #expect(model.stage.lines.current?.text == "甲")
    }

    @Test func suggestsToStartAgainAfterAnUnmarkedFlip() async {
        await play()
        #expect(!model.suggestsRestart)
        model.advance(now: at(140))
        #expect(model.suggestsRestart)
        model.send(.previous, now: at(140))
        #expect(!model.suggestsRestart)
        #expect(model.record?.flips == [1])
    }

    @Test func lookingAtAnotherAlbumKeepsTheRecord() async {
        await play()
        model.look(at: .invented(2), now: at(30))
        #expect(model.candidate?.album.id == 2)
        model.toggleFlip(at: 1)
        model.closeCandidate()
        #expect(model.candidate == nil)
        model.advance(now: at(50))
        #expect(model.record?.id == 1)
        #expect(model.record?.flips == [])
        #expect(model.stage.clock.time(at: at(50)) == 50)
        #expect(model.stage.lines.current?.text == "乙")

        // The sides of the record on the turntable can still be corrected.
        model.look(at: .invented(1), now: at(51))
        #expect(model.candidate?.lyrics === model.currentLyrics)
        model.toggleFlip(at: 1)
        model.closeCandidate()
        model.advance(now: at(101))
        #expect(model.stage.status == .flip)
    }

    @Test func anEarlierAlbumArrivesTooLate() async {
        model.look(at: .invented(1), now: at(0))
        model.start(at: 0, now: at(0))
        await eventually { await covers.asked == [1] }
        model.look(at: .invented(2), now: at(1))
        model.start(at: 0, now: at(1))
        model.send(.playPause, now: at(1))
        await covers.release(2, Data([2]))
        await eventually { model.stage.cover?.data == Data([2]) }
        await covers.release(1, Data([1]))
        await lyrics.release("Song 1-0", .found(Self.lines))
        try? await Task.sleep(for: .milliseconds(30))
        #expect(model.stage.cover?.data == Data([2]))
        #expect(model.stage.status == .titleOnly)
        #expect(await RecordShelf(directory: directory).cover(1) == Data([1]))
    }

    @Test func keepsTheOldCoverUntilTheNewOneArrives() async {
        await play()
        await eventually { model.stage.cover?.data == Data([1]) }
        model.look(at: .invented(2), now: at(1))
        model.start(at: 0, now: at(1))
        #expect(model.stage.cover?.data == Data([1]))
        await covers.release(2, nil)
        await eventually { model.stage.cover?.data == nil }
        #expect(model.stage.cover != nil)
    }

    @Test func looksUpTwoSongsAtATime() async {
        let album = Album.invented(1, lengths: [100, 100, 100, 100, 100])
        model.look(at: album, now: at(0))
        await eventually { await lyrics.requested.count == 2 }
        try? await Task.sleep(for: .milliseconds(20))
        #expect(await Set(lyrics.requested) == ["Song 1-0", "Song 1-1"])
        // The song that was chosen goes first.
        model.start(at: 4, now: at(1))
        await lyrics.release("Song 1-0", .notFound)
        await eventually { await lyrics.requested.last == "Song 1-4" }
        #expect(await lyrics.requested.count == 3)
        for track in album.tracks { await lyrics.release(track.title, .notFound) }
        await eventually { model.currentLyrics?.results.count == 5 }
        #expect(await lyrics.requested.count == 5)
    }

    @Test func triesTheCurrentSongAgain() async {
        for track in Album.invented(1).tracks { await lyrics.release(track.title, .failed) }
        model.look(at: .invented(1), now: at(0))
        model.start(at: 0, now: at(0))
        model.send(.playPause, now: at(0))
        await eventually { model.currentLyrics?.results.count == 3 }
        #expect(await lyrics.requested.count == 3)
        await lyrics.release("Song 1-0", .found(Self.lines))
        model.advance(now: at(29))
        #expect(model.nextUpdate(after: at(29)) == at(30))
        model.advance(now: at(30))
        await eventually { model.stage.status == .lyrics }
        // Another song is tried again as soon as it begins.
        await lyrics.release("Song 1-1", .found(Self.lines))
        model.advance(now: at(101))
        await eventually { model.stage.status == .lyrics }
        #expect(await lyrics.requested.count == 5)
    }

    @Test func remembersSpeedAndFlips() async {
        await play(.invented(1, lengths: [1000, 200, 150]), flips: [2])
        model.nudge(by: 1, now: at(200))
        model.nudge(by: 1, now: at(400))
        #expect(abs(model.stage.clock.rate - 1.005) < 0.00001)

        await eventually { await RecordShelf(directory: directory).records().first?.flips == [2] }
        let later = Self.make(directory, defaults, lyrics, covers)
        await later.loadShelf()
        #expect(later.records.map(\.id) == [1])
        later.look(at: later.records[0].album, now: at(0))
        #expect(later.candidate?.flips == [2])
        #expect(later.candidate?.isGuessed == false)
        later.start(at: 0, now: at(0))
        later.send(.playPause, now: at(0))
        #expect(abs(later.stage.clock.rate - 1.005) < 0.00001)
    }

    @Test func guessesFlipsOnlyForNewAlbums() async {
        let album = Album.invented(1, lengths: .init(repeating: 240, count: 10))
        model.look(at: album, now: at(0))
        #expect(model.candidate?.flips == [5])
        #expect(model.candidate?.isGuessed == true)
        model.toggleFlip(at: 5)
        #expect(model.candidate?.isGuessed == false)
        model.start(at: 0, now: at(0))
        model.look(at: album, now: at(1))
        #expect(model.candidate?.flips == [])
        #expect(model.candidate?.isGuessed == false)
    }

    @Test(arguments: [0, 3, -1]) func ignoresAStrangeSpeed(stored: Double) async {
        defaults.set(stored, forKey: "recordSpeed")
        await play()
        #expect(model.stage.clock.rate == 1)
    }

    @Test func stopsWhenTheMacSleeps() async {
        await play()
        model.sleep(now: at(15))
        model.advance(now: at(3600))
        #expect(!model.isRunning)
        #expect(model.isLoaded)
        #expect(model.stage.clock.time(at: at(3600)) == 15)
        #expect(model.stage.pausedAt == at(15))
        #expect(model.stage.lines.current?.text == "甲")
        // Nothing changes, so nothing is drawn again.
        let stage = model.stage
        model.advance(now: at(3700))
        #expect(model.stage == stage)
    }

    @Test func goesBackToTheShelfAtTheEnd() async {
        await play()
        model.advance(now: at(460))
        #expect(!model.isLoaded)
        #expect(model.stage == .idle)
        #expect(model.nextUpdate(after: at(460)) == nil)
        #expect(model.records.map(\.id) == [1])
    }

    @Test func putsTheRecordPlayedLastFirst() async {
        for id in 1...3 {
            model.look(at: .invented(id), now: at(Double(id)))
            model.start(at: 0, now: at(Double(id)))
        }
        model.look(at: .invented(1), now: at(9))
        model.start(at: 0, now: at(9))
        #expect(model.records.map(\.id) == [1, 3, 2])
        await eventually { await RecordShelf(directory: directory).records().map(\.id) == [1, 3, 2] }

        await model.remove(1)
        #expect(model.records.map(\.id) == [1, 3, 2])
        await model.remove(3)
        #expect(model.records.map(\.id) == [1, 2])
        #expect(await RecordShelf(directory: directory).records().map(\.id) == [1, 2])
    }

    @Test func savesASpeedOnlyWhenItChanges() async {
        await play()
        #expect(defaults.object(forKey: "recordSpeed") == nil)
    }
}
