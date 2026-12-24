import AppKit
import LyricCore
import SwiftUI

/// Shows invented songs in full screen, for `--stage-check [style] [seconds]`.
/// Keys: 1 to 4 choose a style, 5 to 7 a white, black, or black and white cover, Esc quits.
@MainActor final class StageCheck: NSObject, NSApplicationDelegate, NSWindowDelegate {
    @MainActor @Observable final class Song {
        var state = StageState.idle
        var look: StageLook
        init(look: StageLook) { self.look = look }
    }

    private static let songLength: TimeInterval = 60

    private let song: Song
    private let seconds: TimeInterval?
    private var window: NSWindow?
    private var timeline = LyricTimeline(lines: [])
    private var startedAt = Date()
    private var coverID = 0
    private var timer: Timer?

    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval?
    private var frames = 0, lateFrames = 0, longest: CFTimeInterval = 0
    private var processorAtStart = 0.0

    init(style: MotionStyle, seconds: TimeInterval?) {
        song = Song(look: StageLook(motion: style, strength: .medium, font: .followStyle))
        self.seconds = seconds
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        play(song.look.motion, cover: .init(rawValue: song.look.motion.rawValue)!)
        open()
        timer = .scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.follow() }
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.press(event) }
            return nil
        }
        guard let seconds else { return }
        // Entering full screen is animated by the system and would count as late frames.
        Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.startMeasuring() }
        }
        Timer.scheduledTimer(withTimeInterval: 3 + seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.report(after: seconds) }
        }
    }

    private func open() {
        let window = NSWindow(contentRect: NSScreen.main!.visibleFrame, styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.collectionBehavior = [.fullScreenPrimary]
        let hint = seconds == nil ? "1 Dance pop   2 爵士   3 摇滚   4 民谣   |   5 白   6 黑   7 黑白封面   |   Esc 退出" : ""
        window.contentView = NSHostingView(rootView: StageView(state: { [song] in song.state }, look: { [song] in song.look })
            .overlay(alignment: .bottom) {
                Text(hint).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(.black.opacity(hint.isEmpty ? 0 : 0.5), in: .capsule).padding(.bottom, 24)
            })
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Asked for while the app is still launching, full screen is refused.
        Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
            MainActor.assumeIsolated { window.toggleFullScreen(nil) }
        }
        self.window = window
    }

    private func play(_ style: MotionStyle, cover: StageSamples.Cover) {
        song.look.motion = style
        timeline = StageSamples.timeline(style, length: Self.songLength)
        startedAt = Date()
        coverID += 1
        song.state = StageState(
            status: .lyrics, track: StageSamples.track(style), cover: StageCover(id: coverID, data: StageSamples.cover(cover)),
            lines: timeline.stageLines(at: 0), clock: clock, offset: 0, pausedAt: nil)
    }

    private var clock: StageClock {
        // These songs need no player to confirm where they are.
        StageClock(position: 0, takenAt: startedAt, isPlaying: true, confirmedAt: .distantFuture)
    }

    private func follow() {
        let time = Date().timeIntervalSince(startedAt)
        if time > Self.songLength + 6 {
            startedAt = Date()
            song.state.clock = clock
        }
        let lines = timeline.stageLines(at: max(time, 0))
        if lines != song.state.lines { song.state.lines = lines }
    }

    private func press(_ event: NSEvent) {
        if event.keyCode == 53 { NSApp.terminate(nil) }
        guard let number = Int(event.charactersIgnoringModifiers ?? "") else { return }
        switch number {
        case 1...4:
            let style = MotionStyle.allCases[number - 1]
            play(style, cover: .init(rawValue: style.rawValue)!)
        case 5...7: play(song.look.motion, cover: [.white, .black, .blackAndWhite][number - 5])
        default: break
        }
    }

    // MARK: Measuring

    private func startMeasuring() {
        processorAtStart = Self.processorTime
        link = window?.contentView?.displayLink(target: self, selector: #selector(frame))
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        link?.add(to: .main, forMode: .common)
    }

    @objc private func frame(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        if let lastFrame {
            frames += 1
            longest = max(longest, now - lastFrame)
            if now - lastFrame > 0.025 { lateFrames += 1 }
        }
        lastFrame = now
    }

    private func report(after seconds: TimeInterval) {
        let processor = (Self.processorTime - processorAtStart) / seconds * 100
        print(String(format: "%@: %d frames, late %.2f%%, longest %.0f ms, CPU %.1f%%, full screen %@", song.look.motion.rawValue, frames,
                     Double(lateFrames) / Double(max(frames, 1)) * 100, longest * 1000, processor,
                     window?.styleMask.contains(.fullScreen) == true ? "yes" : "no"))
        exit(0)
    }

    /// Seconds of processor time used so far, by all threads.
    private static var processorTime: Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ time: timeval) -> Double { Double(time.tv_sec) + Double(time.tv_usec) / 1_000_000 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }
}
