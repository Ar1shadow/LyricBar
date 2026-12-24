import AppKit
import LyricCore

setvbuf(stdout, nil, _IOLBF, 0)

if CommandLine.arguments.contains("--probe") {
    let player = MusicPlayer()
    Task {
        for _ in 0..<15 {
            print(await player.read())
            try? await Task.sleep(for: .seconds(1))
        }
        print("artwork bytes:", await player.artwork()?.count ?? 0)
        exit(0)
    }
    RunLoop.main.run()
}
