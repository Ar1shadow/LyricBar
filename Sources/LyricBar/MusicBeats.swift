import Foundation
import LyricCore
import Observation

/// What the full-screen picture needs to know about the beat.
struct StageBeat {
    /// See `BeatFollower`.
    var pulse: (Date) -> Double? = { _ in nil }
    var light: (Date) -> Double = { _ in 0 }
}

/// Listens to Music while that is of use, and only if the user switched it on.
@MainActor @Observable final class MusicBeats {
    private static let defaultsKey = "followsBeat"

    var isOn = UserDefaults.standard.bool(forKey: defaultsKey) {
        didSet {
            UserDefaults.standard.set(isOn, forKey: Self.defaultsKey)
            if !isOn { stop() }
        }
    }
    /// Music plays but nothing can be heard. The system does not say whether the user refused.
    private(set) var isDeaf = false

    @ObservationIgnored private(set) var follower = BeatFollower(delay: 0)
    @ObservationIgnored private var delay: TimeInterval = 0
    @ObservationIgnored private var song: String?
    @ObservationIgnored private var tap: MusicAudioTap?
    /// Tells apart what an earlier tap still sends after it was stopped.
    @ObservationIgnored private var session = 0

    /// Call whenever anything here may have changed. `startedAt` is when the first second of the song was, or would have been, played.
    /// `delay` is how much later the speaker plays than Music does.
    func update(isNeeded: Bool, song: String?, startedAt: Date, delay: TimeInterval) {
        if song != self.song || delay != self.delay {
            (self.song, self.delay) = (song, delay)
            follower = BeatFollower(delay: delay)
        }
        if isOn, isNeeded {
            start()
            follower.song(startedAt: startedAt)
        } else {
            stop()
        }
    }

    private func start() {
        guard tap == nil else { return }
        session += 1
        let session = session
        let ear = Ear { [weak self] beats, isSilent in
            Task { @MainActor in self?.hear(beats, isSilent, in: session) }
        }
        let tap = MusicAudioTap(onAudio: ear.listen)
        tap.start { [weak self] _ in
            Task { @MainActor in self?.hear([], true, in: session) }
        }
        self.tap = tap
    }

    private func stop() {
        guard let tap else { return }
        tap.stop()
        self.tap = nil
        session += 1
        follower = BeatFollower(delay: delay)
        if isDeaf { isDeaf = false }
    }

    private func hear(_ beats: [Date], _ isSilent: Bool, in session: Int) {
        guard session == self.session else { return }
        for beat in beats { follower.add(beat) }
        if isDeaf != isSilent { isDeaf = isSilent }
    }
}

/// Used only on the audio queue of the tap, which is what makes `@unchecked Sendable` sound.
private final class Ear: @unchecked Sendable {
    /// Songs have quiet moments, but no complete silence as long as this.
    private static let longestSilence: TimeInterval = 5

    private let report: @Sendable (_ beats: [Date], _ isSilent: Bool) -> Void
    private var detector = BeatDetector(sampleRate: 48_000)
    private var sampleRate = 0.0
    private var processed: TimeInterval = 0
    private var wasSilent = false

    init(report: @escaping @Sendable (_ beats: [Date], _ isSilent: Bool) -> Void) { self.report = report }

    @Sendable func listen(_ samples: [Float], _ sampleRate: Double, _ startedAt: Date) {
        if sampleRate != self.sampleRate {
            self.sampleRate = sampleRate
            detector = BeatDetector(sampleRate: sampleRate)
            processed = 0
        }
        // Dated by this piece alone, so that gaps in the sound do not add up.
        let beats = detector.process(samples).map { startedAt.addingTimeInterval($0 - processed) }
        processed += Double(samples.count) / sampleRate
        let isSilent = detector.silentFor >= Self.longestSilence
        guard !beats.isEmpty || isSilent != wasSilent else { return }
        wasSilent = isSilent
        report(beats, isSilent)
    }
}
