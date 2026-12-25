import AppKit
import LyricCore
import Observation
import SwiftUI

enum StageSource: CaseIterable {
    case music, vinyl

    var title: String {
        switch self {
        case .music: "音乐"
        case .vinyl: "黑胶"
        }
    }
}

/// Runs the full-screen lyrics: which music they follow, what keys do, and when to draw again.
/// A record goes on while something else is shown, because the turntable does too.
@MainActor @Observable final class StageController {
    private(set) var source = StageSource.music
    /// The user looks for a record although one is playing.
    private var isBrowsing = false
    var isPicking: Bool { source == .vinyl && (isBrowsing || !vinyl.isLoaded) }
    private var showsSongs = false
    /// The songs of the album that plays, while they are shown instead of the lyrics.
    private var shownSongs: AlbumSongs.Result? {
        guard showsSongs, state.canShowSongs else { return nil }
        return source == .vinyl ? vinyl.record.map { .found($0.album) } ?? .notFound : songs.result
    }
    var isOpen: Bool { window?.isOpen ?? false }

    /// Called when Music has to be asked again, or the island may have to change.
    @ObservationIgnored var onChange: ((_ refresh: Bool) -> Void)?

    @ObservationIgnored private let model: IslandModel
    @ObservationIgnored private let vinyl: VinylModel
    @ObservationIgnored private let browser: RecordBrowser
    @ObservationIgnored private let songs: AlbumSongs
    @ObservationIgnored private let looks = AlbumLookStore(defaults: .standard)
    @ObservationIgnored private let beats = MusicBeats()
    @ObservationIgnored private var window: StageWindow?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?

    private var state: StageState { source == .vinyl ? vinyl.stage : model.stage }

    init(model: IslandModel, vinyl: VinylModel, browser: RecordBrowser, songs: AlbumSongs) {
        self.model = model
        self.vinyl = vinyl
        self.browser = browser
        self.songs = songs
        browser.onStart = { [weak self] in
            self?.isBrowsing = false
            self?.followRecord()
        }
        vinyl.onScheduleChange = { [weak self] in self?.followRecord() }
        window = makeWindow()
        Task { await vinyl.loadShelf() }
    }

    // MARK: Opening

    func toggle() {
        guard let window else { return }
        if window.isOpen { return window.close() }
        source = vinyl.isLoaded ? .vinyl : .music
        showsSongs = false
        window.open()
    }

    func openVinyl() {
        show(.vinyl)
        window?.open()
    }

    private func show(_ source: StageSource) {
        self.source = source
        isBrowsing = false
        followRecord()
        onChange?(source == .music)
    }

    private func makeWindow() -> StageWindow {
        let actions = StageActions(
            send: { [weak self] in self?.perform($0) },
            resetOffset: { [model] in model.resetOffset(now: Date()) },
            setMotion: { [weak self] motion in
                guard let self else { return }
                state.track.map { self.looks.setMotion(motion, for: $0) }
                onChange?(false)
            },
            setStrength: { [weak self] strength in
                guard let self else { return }
                state.track.map { self.looks.setStrength(strength, for: $0) }
            },
            setFont: { [weak self] font in
                guard let self else { return }
                state.track.map { self.looks.setFont(font, for: $0) }
            },
            toggleBeat: { [weak self, beats] in
                beats.isOn.toggle()
                self?.onChange?(false)
            },
            setSource: { [weak self] in self?.show($0) },
            changeRecord: { [weak self] in self?.isBrowsing = true },
            toggleSongs: { [weak self] in
                self?.showsSongs.toggle()
                self?.update()
            },
            findSongsAgain: { [songs] in songs.retry() },
            exit: { [weak self] in self?.window?.close() })
        let screen = StageScreen(
            state: { [weak self] in self?.state ?? .idle },
            look: { [weak self, looks] in looks.look(for: self?.state.track) },
            isActive: { [model] in model.isStageVisible },
            source: { [weak self] in self?.source ?? .music },
            isPicking: { [weak self] in self?.isPicking ?? false },
            suggestsRestart: { [weak self] in self.map { $0.source == .vinyl && $0.vinyl.suggestsRestart } ?? false },
            songs: { [weak self] in self?.shownSongs },
            beats: beats, browser: browser, actions: actions)
        let window = StageWindow(content: screen, isPicking: { [weak self] in self?.isPicking ?? false }) { [weak self] in self?.perform($0) }
        window.onVisibilityChange = { [weak self] isVisible in
            self?.model.isStageVisible = isVisible
            self?.onChange?(isVisible)
            self?.followRecord()
        }
        return window
    }

    // MARK: Commands

    private func perform(_ command: StageCommand) {
        switch command {
        case .close where isPicking: goBack()
        case .close where shownSongs != nil: showsSongs = false
        case .close: window?.close()
        case .player(let command):
            if source == .vinyl { vinyl.send(command, now: Date()) } else { model.send(command) }
        case .nudge(let seconds):
            if source == .vinyl { vinyl.nudge(by: seconds, now: Date()) } else { model.adjustOffset(by: seconds, now: Date()) }
        }
    }

    /// One step back: from the songs to the albums, from there to the record that plays, or out of full screen.
    private func goBack() {
        if vinyl.candidate != nil {
            vinyl.closeCandidate()
        } else if vinyl.isLoaded {
            isBrowsing = false
        } else {
            window?.close()
        }
    }

    // MARK: Updating

    /// Call after every change of `model`.
    func update() {
        let state = state
        // The album is asked for only when the user wants to see it.
        if showsSongs, source == .music, let track = state.track { songs.follow(track) }
        let start = state.clock.takenAt.addingTimeInterval(state.offset + model.globalOffset - state.clock.position)
        // Only dance lyrics move with the beat, so nothing listens for the other styles.
        beats.update(isNeeded: source == .music && model.isStageVisible && state.clock.isPlaying && looks.look(for: state.track).motion == .dance,
                     song: state.track?.key, startedAt: start, delay: max(0, -model.globalOffset))
        window?.keepDisplayOn(!isPicking && StageAwake.keepsDisplayOn(isVisible: model.isStageVisible, state: state, now: Date()))
    }

    func sleep() {
        vinyl.sleep(now: Date())
        followRecord()
    }

    private func followRecord() {
        vinyl.advance(now: Date())
        update()
        keepMacAwake(vinyl.isRunning)
        timer?.invalidate()
        timer = nil
        guard let next = vinyl.nextUpdate(after: Date()) else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.followRecord() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The display may still go dark, for example when the lyrics are not visible.
    private func keepMacAwake(_ isOn: Bool) {
        if isOn, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled, reason: "Following a record")
        } else if !isOn, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }
}
