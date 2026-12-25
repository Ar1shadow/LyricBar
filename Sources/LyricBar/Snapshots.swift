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
        try await writeSongs(to: folder)
        try writeRolling(to: folder)
        try await writePicker(to: folder)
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
        for (name, status) in [("title", StageStatus.titleOnly), ("needle", .needle), ("flip", .flip), ("idle", .idle), ("permission", .permissionNeeded)] {
            state.status = status
            if status == .idle { state.track = nil }
            try write(name, state, look(.jazz))
        }
    }

    /// Menus are AppKit controls, which only a window can draw.
    private static func writeControls(to directory: URL) async throws {
        let actions = StageActions(send: { _ in }, resetOffset: {}, setMotion: { _ in }, setStrength: { _ in }, setFont: { _ in }, toggleBeat: {},
                                   setSource: { _ in }, changeRecord: {}, toggleSongs: {}, findSongsAgain: {}, exit: {})
        let covers = MotionStyle.allCases.map { ($0, StageSamples.Cover(rawValue: $0.rawValue)!) } + [(.folk, .black), (.folk, .white), (.jazz, .white)]
        for (style, cover) in covers {
            let state = stage(style, StageSamples.lines(style)[1], after: "", at: 3.5, cover: StageSamples.cover(cover))
            let look = StageLook(motion: style, strength: .medium, font: .followStyle)
            let view = StageView(state: { state }, look: { look }, controls: { palette in
                AnyView(StageControls(state: state, look: look, palette: palette, source: style == .rock ? .vinyl : .music, followsBeat: true, isDeaf: style == .dance,
                                      showsSongs: false, isOpen: cover != .white || style == .folk, note: "+0.5 秒", toggle: {}, use: {}, actions: actions)
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(32))
            })
            try await saveWindow(view, to: directory.appending(path: "controls-\(cover)-\(style).png"))
        }
    }

    /// The ball on its way from right to left.
    private static func writeRolling(to directory: URL) throws {
        let strip = VStack(alignment: .trailing, spacing: 16) {
            ForEach([0, 0.1, 0.3, 0.55, 0.8, 0.95, 1], id: \.self) { progress in
                HStack { ForEach(0..<9) { Text("Control \($0)").padding(.horizontal, 12) } }
                    .padding(.leading, 46).frame(height: 42)
                    .modifier(Roll(progress: progress, ink: .white, ball: Ball(isOpen: progress > 0, ink: .white, toggle: {})))
            }
        }
        try save(strip.foregroundStyle(.white).padding(32).background(Color(red: 0.12, green: 0.1, blue: 0.18)), scale: 1, to: directory.appending(path: "rolling.png"))
    }

    private static func writeSongs(to directory: URL) async throws {
        let playing = StageSamples.track(.rock).title, long = "这首歌的名字特别特别长 用来检查会不会挤到时长 and then some more words"
        let tracks = (0..<18).map { (index: Int) -> AlbumTrack in
            let title = index == 9 ? playing : index == 6 ? long : "Song \(index + 1)"
            return AlbumTrack(title: title, artist: index == 8 ? "Someone Else" : "The Paper Lanterns", duration: TimeInterval(95 + index * 17))
        }
        let album = Album(id: 1, title: "Marmalade Afternoon", artist: "The Paper Lanterns", genre: "Rock", year: 1968, coverURL: nil, tracks: tracks)
        let state = stage(.rock, "", after: "", at: 0, cover: StageSamples.cover(.rock)), look = StageLook(motion: .rock, strength: .medium, font: .followStyle)
        for (name, result) in [("found", .found(album)), ("searching", .searching), ("nothing", .notFound), ("offline", .failed(.offline))] as [(String, AlbumSongs.Result)] {
            try await saveWindow(StageView(state: { state }, look: { look }, songs: result), to: directory.appending(path: "songs-\(name).png"))
        }
    }

    private static func writePicker(to directory: URL) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "LyricBar-snapshots-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let shelf = RecordShelf(directory: folder), catalog = AlbumCatalog(http: DemoRecords(), region: "US"), defaults = DemoRecords.defaults()
        let vinyl = VinylModel(shelf: shelf, defaults: defaults, offsets: OffsetStore(defaults: defaults), provider: { _ in DemoRecords() }, cover: { _ in nil })
        func write(_ name: String, _ browser: RecordBrowser, width: CGFloat = 1512, height: CGFloat = 949) async throws {
            try await saveWindow(RecordPicker(browser: browser) {}, width: width, height: height, wait: 900, to: directory.appending(path: "picker-\(name).png"))
        }
        let browser = RecordBrowser(vinyl: vinyl, catalog: catalog, shelf: shelf)
        try await write("empty", browser)
        browser.text = "a"
        browser.search()
        try await write("results", browser)
        browser.text = "zzz"
        browser.search()
        try await write("nothing", browser)

        let lengths = [262, 183, 207, 188, 285, 467, 185, 165, 243, 96, 73, 79, 118, 91, 95, 139, 26].map(TimeInterval.init)
        let long = Album(id: 9, title: "A Rather Long Album Title That Needs Several Lines (Super Deluxe Edition)", artist: "The Paper Lanterns & Friends",
                         genre: "Rock", year: 1969, coverURL: URL(string: "https://example.test/1/100x100bb.jpg"),
                         tracks: lengths.enumerated().map { AlbumTrack(title: $0.offset == 3 ? "这首歌的名字特别特别长 用来检查会不会挤到时长和翻面按钮 and then some more words" : "Song \($0.offset + 1)",
                                                                       artist: $0.offset == 5 ? "Someone Else" : "The Paper Lanterns & Friends", duration: $0.element) })
        vinyl.look(at: long, now: Date())
        for (name, width, height) in [("songs", 1512, 949), ("songs-1080", 1920, 1080), ("songs-1440", 2560, 1440)] as [(String, CGFloat, CGFloat)] {
            try await write(name, browser, width: width, height: height)
        }
        vinyl.start(at: 0, now: Date())
        for id in 1...3 {
            guard let summary = try? await catalog.search("").first(where: { $0.id == id }), let album = try? await catalog.album(summary) else { continue }
            vinyl.look(at: album, now: Date())
            vinyl.start(at: 0, now: Date())
        }
        browser.text = ""
        try await write("shelf", browser)

        let offline = RecordBrowser(vinyl: vinyl, catalog: AlbumCatalog(http: NoNetwork(), region: "US"), shelf: shelf)
        offline.text = "a"
        offline.search()
        try await write("offline", offline)
    }

    private static func saveWindow(_ content: some View, width: CGFloat = 1512, height: CGFloat = 949, wait: Int = 300, to file: URL) async throws {
        let view = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        try? await Task.sleep(for: .milliseconds(wait))
        guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CocoaError(.fileWriteUnknown) }
        view.cacheDisplay(in: view.bounds, to: image)
        try image.representation(using: .png, properties: [:])?.write(to: file)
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

private struct NoNetwork: HTTPFetching {
    func get(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) { throw URLError(.notConnectedToInternet) }
}
