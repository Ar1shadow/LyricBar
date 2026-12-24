import Foundation
import LyricCore

/// Invented songs for checking the interface without Music. Used by `--demo` and `--snapshot`.
@MainActor final class DemoPlayer: PlayerSource {
    var onChange: (@MainActor () -> Void)?

    private var index = 0
    private var isPlaying = true
    private var position: TimeInterval = 0
    private var since = Date()

    private var elapsed: TimeInterval { isPlaying ? position + Date().timeIntervalSince(since) : position }

    func read() async -> PlayerReading {
        if elapsed >= DemoSong.all[index].track.duration { move(by: 1) }
        return .snapshot(PlayerSnapshot(track: DemoSong.all[index].track, state: isPlaying ? .playing : .paused,
                                        position: elapsed, takenAt: Date()))
    }

    func send(_ command: PlayerCommand) {
        switch command {
        case .playPause:
            position = elapsed
            since = Date()
            isPlaying.toggle()
        case .next: move(by: 1)
        case .previous: move(by: -1)
        }
        onChange?()
    }

    func artwork() async -> Data? { nil }

    private func move(by step: Int) {
        index = (index + step + DemoSong.all.count) % DemoSong.all.count
        position = 0
        since = Date()
    }
}

struct DemoLyrics: LyricsProviding {
    func lyrics(for track: Track, now: Date) async -> LyricsResult {
        guard let song = DemoSong.all.first(where: { $0.track == track }), !song.lines.isEmpty else { return .notFound }
        return .found(LRCParser.parse(song.lines))
    }
}

private struct DemoSong {
    let track: Track
    let lines: String

    static let all = [
        DemoSong(track: Track(title: "河岸的风", artist: "示例歌手", album: "示例", duration: 42, genre: "Pop"), lines: """
            [00:04.00]夜里的风 慢慢吹过河岸
            [00:07.00]我把没说完的话 放进口袋
            [00:10.00]等灯一盏一盏 都亮起来
            [00:13.00]
            [00:20.00]谁还记得 那年夏天的海
            [00:23.00]这一句故意写得很长很长用来检查岛先变宽再缩小字号是否正常
            [00:28.00]这一句还要更长一些因为它必须长到缩小字号以后仍然放不下只能慢慢地向左边横向滚动
            [00:35.00]然后回到很短的一句
            [00:38.00]
            """),
        DemoSong(track: Track(title: "Little Longer", artist: "Example Singer", album: "Example", duration: 18, genre: "Rock"), lines: """
            [00:03.00]Hold the light a little longer
            [00:06.00]And hum along until the morning
            [00:09.00]La nuit s’éveille près du fleuve
            [00:12.00]Ça me brûle au cœur, naïf garçon
            """),
        DemoSong(track: Track(title: "夜の風", artist: "例の歌手", album: "例", duration: 15, genre: "Jazz"), lines: """
            [00:03.00]夜の風が 川辺を渡る
            [00:06.00]言えない言葉を ポケットに
            [00:09.00]後來的燈火 還亮著
            """),
        DemoSong(track: Track(title: "没有歌词的歌", artist: "示例歌手", album: "示例", duration: 8, genre: "Dance"), lines: ""),
    ]
}
