import AppKit
import LyricCore

/// The only place that talks to Music. It never launches Music: every event is sent only while Music runs.
@MainActor final class MusicPlayer: PlayerSource {
    var onChange: (@MainActor () -> Void)?

    private let thread = ScriptThread()
    private let scripts = MusicScripts()
    /// Track details from the latest announcement, used when Music refuses to describe the current track.
    private var announcedTrack: Track?

    init() {
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.Music.playerInfo"), object: nil, queue: .main
        ) { [weak self] note in
            let track = Self.track(from: note.userInfo)
            MainActor.assumeIsolated {
                self?.announcedTrack = track
                self?.onChange?()
            }
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == MusicScripts.bundleID else { return }
                MainActor.assumeIsolated { self?.onChange?() }
            }
        }
    }

    func read() async -> PlayerReading {
        let fallback = announcedTrack
        return await thread.run { [scripts] in scripts.read(fallback: fallback) }
    }

    func send(_ command: PlayerCommand) {
        thread.enqueue { [scripts] in scripts.send(command) }
    }

    func artwork() async -> Data? {
        await thread.run { [scripts] in scripts.artwork() }
    }

    private nonisolated static func track(from info: [AnyHashable: Any]?) -> Track? {
        guard let info, let title = info["Name"] as? String else { return nil }
        return Track(title: title, artist: info["Artist"] as? String ?? "", album: info["Album"] as? String ?? "",
                     duration: (info["Total Time"] as? Double ?? 0) / 1000,
                     albumArtist: info["Album Artist"] as? String ?? "", genre: info["Genre"] as? String ?? "")
    }
}

/// Used only on the script thread, which is what makes `@unchecked Sendable` sound.
private final class MusicScripts: @unchecked Sendable {
    static let bundleID = "com.apple.Music"
    /// A slower answer leaves too much doubt about when the position was measured.
    private static let trustedLatency: TimeInterval = 0.15

    private enum ErrorCode {
        static let permissionDenied = -1743
        static let notRunning = -600
    }

    private lazy var state = script("""
        set theState to player state as text
        try
            set theTrack to current track
            set theDetails to {theState, name of theTrack, artist of theTrack, album of theTrack, duration of theTrack}
        on error
            return {theState}
        end try
        try
            set theDetails to theDetails & {album artist of theTrack, genre of theTrack}
        end try
        return theDetails
        """)
    private lazy var position = script("return player position")
    private lazy var cover = script("return raw data of artwork 1 of current track")
    private lazy var commands: [PlayerCommand: NSAppleScript] = [
        .playPause: script("playpause"), .next: script("next track"), .previous: script("back track"),
    ]

    func read(fallback: Track?) -> PlayerReading {
        guard isRunning else { return .notRunning }
        let details: NSAppleEventDescriptor
        switch execute(state) {
        case .success(let value): details = value
        case .failure(ErrorCode.permissionDenied): return .permissionDenied
        case .failure(ErrorCode.notRunning): return .notRunning
        case .failure: return .unavailable
        }

        let playerState: PlayerState
        switch details.atIndex(1)?.stringValue {
        case "playing", "fast forwarding", "rewinding": playerState = .playing
        case "paused": playerState = .paused
        case "stopped": playerState = .stopped
        default: return .unavailable
        }
        if playerState == .stopped {
            return .snapshot(PlayerSnapshot(track: nil, state: .stopped, position: 0, takenAt: Date()))
        }

        guard let track = track(from: details) ?? fallback, let sample = samplePosition() else { return .unavailable }
        return .snapshot(PlayerSnapshot(track: track, state: playerState, position: sample.position, takenAt: sample.date))
    }

    func send(_ command: PlayerCommand) {
        guard isRunning, let script = commands[command] else { return }
        _ = execute(script)
    }

    func artwork() -> Data? {
        guard isRunning, case .success(let value) = execute(cover), !value.data.isEmpty else { return nil }
        return value.data
    }

    private var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
    }

    private func track(from details: NSAppleEventDescriptor) -> Track? {
        guard details.numberOfItems >= 5, let title = details.atIndex(2)?.stringValue, !title.isEmpty else { return nil }
        return Track(title: title, artist: details.atIndex(3)?.stringValue ?? "",
                     album: details.atIndex(4)?.stringValue ?? "", duration: details.atIndex(5)?.doubleValue ?? 0,
                     albumArtist: details.atIndex(6)?.stringValue ?? "", genre: details.atIndex(7)?.stringValue ?? "")
    }

    /// Asks up to three times for a prompt answer and dates it at the middle of the round trip.
    private func samplePosition() -> (position: TimeInterval, date: Date)? {
        var best: (position: TimeInterval, date: Date, latency: TimeInterval)?
        for _ in 0..<3 {
            let start = Date()
            guard case .success(let value) = execute(position) else { continue }
            let latency = Date().timeIntervalSince(start)
            if latency < best?.latency ?? .infinity {
                best = (value.doubleValue, start.addingTimeInterval(latency / 2), latency)
            }
            if latency <= Self.trustedLatency { break }
        }
        return best.map { ($0.position, $0.date) }
    }

    private func script(_ body: String) -> NSAppleScript {
        // The "is running" test does not launch Music, unlike any command sent to it.
        NSAppleScript(source: """
            if application id "\(Self.bundleID)" is not running then error number \(ErrorCode.notRunning)
            with timeout of 1 second
                tell application id "\(Self.bundleID)"
                    \(body)
                end tell
            end timeout
            """)!
    }

    private enum Outcome {
        case success(NSAppleEventDescriptor)
        case failure(Int)
    }

    private func execute(_ script: NSAppleScript) -> Outcome {
        var error: NSDictionary?
        let value = script.executeAndReturnError(&error)
        guard let error else { return .success(value) }
        return .failure(error[NSAppleScript.errorNumber] as? Int ?? 0)
    }
}
