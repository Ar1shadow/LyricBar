import AppKit
import LyricCore

let arguments = CommandLine.arguments
let app = NSApplication.shared
app.setActivationPolicy(.accessory)

if arguments.contains("--probe") {
    // Prints what Music reports, for checking permission and timing.
    setvbuf(stdout, nil, _IOLBF, 0)
    let player = MusicPlayer()
    Task {
        for _ in 0..<15 {
            print(await player.read())
            try? await Task.sleep(for: .seconds(1))
        }
        print("artwork bytes:", await player.artwork()?.count ?? 0)
        exit(0)
    }
    app.run()
} else if let flag = arguments.firstIndex(of: "--snapshot"), arguments.indices.contains(flag + 1) {
    Task {
        do {
            try await Snapshots.write(to: URL(filePath: arguments[flag + 1]))
            exit(0)
        } catch {
            print(error)
            exit(1)
        }
    }
    app.run()
} else {
    let delegate = AppDelegate(isDemo: arguments.contains("--demo"))
    app.delegate = delegate
    app.run()
}
