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
        try writeStages(to: folder)
        try await writeControls(to: folder)
    }

    // MARK: Full screen

    private static func writeStages(to folder: URL) throws {
        func write(_ name: String, _ state: StageState, _ look: StageLook) throws {
            let view = StageView(state: { state }, look: { look }).frame(width: 1512, height: 949)
            try save(view, scale: 2, to: folder.appending(path: "stage-\(name).png"))
        }
        func look(_ motion: MotionStyle, _ font: StageFont = .followStyle) -> StageLook {
            StageLook(motion: motion, strength: .medium, font: font)
        }
        for style in MotionStyle.allCases {
            let texts = StageSamples.lines(style), cover = StageSamples.cover(.init(rawValue: style.rawValue)!)
            try write("\(style)-appearing", stage(style, texts[0], after: texts[4], at: 1.3, cover: cover), look(style))
            try write("\(style)-changing", stage(style, texts[1], after: texts[0], at: 0.2, cover: cover), look(style))
            try write("\(style)-complete", stage(style, texts[1], after: texts[0], at: 3.5, cover: cover), look(style))
            try write("\(style)-long", stage(style, StageSamples.longLine, after: texts[0], at: 3.9, cover: cover), look(style))
        }
        let rock = StageSamples.cover(.rock)
        for font in StageFont.allCases where font != .followStyle {
            try write("font-\(font)", stage(.rock, "La nuit s’éveille, 夜の風 渡る", after: "", at: 3.5, cover: rock), look(.rock, font))
            try write("font-\(font)-long", stage(.rock, StageSamples.longLine, after: "", at: 3.9, cover: rock), look(.rock, font))
        }
        for cover in [StageSamples.Cover.white, .black, .blackAndWhite] {
            for style in [MotionStyle.jazz, .folk] {
                let texts = StageSamples.lines(style)
                try write("cover-\(cover)-\(style)", stage(style, texts[1], after: "", at: 3.5, cover: StageSamples.cover(cover)), look(style))
            }
        }
        var state = stage(.jazz, "", after: "", at: 0, cover: nil)
        for (name, status) in [("title", StageStatus.titleOnly), ("idle", .idle), ("permission", .permissionNeeded)] {
            state.status = status
            if status != .titleOnly { state.track = nil }
            try write(name, state, look(.jazz))
        }
    }

    /// Menus are AppKit controls, which only a window can draw.
    private static func writeControls(to directory: URL) async throws {
        let actions = StageActions(send: { _ in }, resetOffset: {}, setMotion: { _ in }, setStrength: { _ in }, setFont: { _ in }, toggleBeat: {})
        let covers = MotionStyle.allCases.map { ($0, StageSamples.Cover(rawValue: $0.rawValue)!) } + [(.folk, .black), (.folk, .white), (.jazz, .white)]
        for (style, cover) in covers {
            let state = stage(style, StageSamples.lines(style)[1], after: "", at: 3.5, cover: StageSamples.cover(cover))
            let look = StageLook(motion: style, strength: .medium, font: .followStyle)
            let view = NSHostingView(rootView: StageView(state: { state }, look: { look }, controls: { palette in
                AnyView(StageControls(state: state, look: look, palette: palette, followsBeat: true, isDeaf: style == .dance, actions: actions).padding(.bottom, 32))
            }))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1512, height: 949), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            try? await Task.sleep(for: .milliseconds(300))
            guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CocoaError(.fileWriteUnknown) }
            view.cacheDisplay(in: view.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: directory.appending(path: "controls-\(cover)-\(style).png"))
        }
    }

    /// A song stopped `time` seconds into a line of four seconds.
    private static func stage(_ style: MotionStyle, _ text: String, after previous: String, at time: TimeInterval, cover: Data?) -> StageState {
        let lines = StageLines(previous: previous.isEmpty ? nil : TimedLine(text: previous, start: 6, end: 10),
                               current: TimedLine(text: text, start: 10, end: 14), next: StageSamples.lines(style)[3])
        return StageState(status: .lyrics, track: StageSamples.track(style), cover: StageCover(id: 1, data: cover), lines: lines,
                          clock: StageClock(position: 10 + time, takenAt: Date(), isPlaying: false, confirmedAt: Date()), offset: 0, pausedAt: nil)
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
        try save(grid.background(Color(red: 0.6, green: 0.65, blue: 0.68)), scale: 2, to: file)
    }

    private static func save(_ view: some View, scale: CGFloat, to file: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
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
