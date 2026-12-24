import AppKit
import LyricCore
import SwiftUI

/// Draws the island in every style and state to PNG files, for `--snapshot <folder>`.
@MainActor enum Snapshots {
    private static let track = Track(title: "Example", artist: "Singer", album: "", duration: 100)
    private static let lines = [
        "夜里的风 慢慢吹过河岸", "Hold the light a little longer", "La nuit s’éveille, cœur naïf, ça brûle",
        "夜の風が ポケットに 渡る", "這一句是繁體 後來的燈火",
    ]

    static func write(to folder: URL) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for style in LyricStyle.allCases {
            var rows: [AnyView] = []
            for index in lines.indices {
                let pair = [lines[index], lines[(index + 1) % lines.count]]
                for expanded in [false, true] {
                    rows.append(await island(pair, style: style, expanded: expanded))
                }
            }
            let long = "这一句故意写得很长很长用来检查岛先变宽再缩小字号是否正常显示出来"
            rows.append(await island([long, long + long], style: style, expanded: false))
            let descenders = "Every long yellow evening I keep playing jazzy songs, young and joyfully flying away again"
            rows.append(await island([descenders, "gyj"], style: style, expanded: false))
            try save(rows, columns: 2, to: folder.appending(path: "\(style.rawValue).png"))
        }
        let states = [
            await island(nil, style: .standard, expanded: false), await island(nil, style: .standard, expanded: true),
            await island(["", "间奏后的下一句"], style: .standard, expanded: false),
            await island(["", "间奏后的下一句"], style: .standard, expanded: true),
            await island(nil, style: .standard, expanded: false, reading: .permissionDenied),
            await island(nil, style: .standard, expanded: true, reading: .permissionDenied),
        ]
        try save(states, columns: 2, to: folder.appending(path: "states.png"))
    }

    private static func island(_ pair: [String]?, style: LyricStyle, expanded: Bool,
                               reading: PlayerReading? = nil) async -> AnyView {
        let start = Date(timeIntervalSince1970: 0)
        let player = FixedPlayer(reading: reading ?? .snapshot(
            PlayerSnapshot(track: track, state: .playing, position: 0, takenAt: start)))
        let lines = pair.map { [LyricLine(time: 0, text: $0[0]), LyricLine(time: 20, text: $0[1])] }
        let model = IslandModel(player: player, lyrics: FixedLyrics(lines: lines),
                                offsets: OffsetStore(defaults: UserDefaults(suiteName: "local.lyricbar.snapshots")!))
        await model.refresh(now: start)
        try? await Task.sleep(for: .milliseconds(20))
        model.advance(now: start.addingTimeInterval(5))
        let presentation = IslandPresentation(style: style)
        presentation.isExpanded = expanded
        return AnyView(IslandView(model: model, presentation: presentation))
    }

    private static func save(_ islands: [AnyView], columns: Int, to file: URL) throws {
        let grid = Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(Array(stride(from: 0, to: islands.count, by: columns)), id: \.self) { row in
                GridRow {
                    ForEach(row..<min(row + columns, islands.count), id: \.self) { islands[$0] }
                }
            }
        }
        let renderer = ImageRenderer(content: grid.background(Color(red: 0.6, green: 0.65, blue: 0.68)))
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: file)
    }
}

@MainActor private final class FixedPlayer: PlayerSource {
    var onChange: (@MainActor () -> Void)?
    private let reading: PlayerReading

    init(reading: PlayerReading) { self.reading = reading }

    func read() async -> PlayerReading { reading }
    func send(_ command: PlayerCommand) {}
    func artwork() async -> Data? { nil }
}

private struct FixedLyrics: LyricsProviding {
    let lines: [LyricLine]?

    func lyrics(for track: Track, now: Date) async -> LyricsResult { lines.map(LyricsResult.found) ?? .notFound }
}
