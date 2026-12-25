import CoreText
import LyricCore
import SwiftUI

extension Color {
    init(_ rgb: RGB) { self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue) }
}

/// The line being sung, the one leaving, and the one coming up.
struct StageLyrics: View {
    let state: StageState
    let look: StageLook
    let palette: CoverPalette
    let width: CGFloat
    let fontSize: CGFloat
    let isActive: Bool
    var beat = StageBeat()

    @State private var typesetter = StageTypesetter()
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var isReduced

    var body: some View {
        VStack(alignment: .leading, spacing: fontSize * 0.45) {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !isActive || !state.clock.isPlaying)) { context in
                let time = state.clock.time(at: context.date)
                let pulse = look.motion == .dance ? beat.pulse(context.date) : nil
                ZStack(alignment: .bottomLeading) {
                    Color.clear
                    if let previous = state.lines.previous { leaving(previous, at: time, pulse) }
                    if let current = state.lines.current {
                        let line = typeset(current.text)
                        let timing = LineTiming(line: current, wordCount: line.words.count, style: look.motion)
                        StageLineView(line: line, motion: motion, palette: palette, time: time, displayScale: displayScale, beat: pulse) {
                            (timing.enter($0, at: time), 0)
                        }
                        .accessibilityElement()
                        .accessibilityLabel(current.text)
                    }
                }
            }
            nextLine
        }
        .frame(width: width, alignment: .leading)
    }

    @ViewBuilder private func leaving(_ previous: TimedLine, at time: TimeInterval, _ pulse: Double?) -> some View {
        let line = typeset(previous.text)
        let timing = LineTiming(line: previous, wordCount: line.words.count, style: look.motion)
        let current = state.lines.current
        let nextLength = current.flatMap { current in current.end.map { $0 - current.start } }
        if let gone = timing.leaveEnds(nextLength: nextLength), time < gone {
            StageLineView(line: line, motion: motion, palette: palette, time: time, displayScale: displayScale, beat: pulse) {
                (1, timing.leave($0, at: time, nextLength: nextLength))
            }
            .accessibilityHidden(true)
        }
    }

    /// Keeps its height without text, so that the current line never moves.
    private var nextLine: some View {
        let text = state.lines.next ?? ""
        let size = look.font.sizes(near: fontSize * 0.42, displayScale: displayScale)[0]
        return Text(look.font.displayed(text))
            .font(Font(look.font.font(for: text, motion: look.motion, size: size)))
            .foregroundStyle(Color(palette.ink).opacity(CoverPalette.nextLineOpacity))
            .lineLimit(2)
            .frame(width: width, height: fontSize * 1.3, alignment: .topLeading)
            .id(text)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.4), value: text)
    }

    private var motion: WordMotion {
        WordMotion(style: look.motion, strength: look.strength, isReduced: isReduced, keepsPixelGrid: look.font == .pixel)
    }

    private func typeset(_ text: String) -> StageLine {
        typesetter.line(text, look: look, width: width, fontSize: fontSize, displayScale: displayScale)
    }
}

/// Draws every word of a line in the pose it has at `time`.
struct StageLineView: View {
    let line: StageLine
    let motion: WordMotion
    let palette: CoverPalette
    let time: TimeInterval
    let displayScale: CGFloat
    var beat: Double?
    /// How far a word has appeared and left.
    let progress: (Int) -> (enter: Double, leave: Double)

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(line.words.indices, id: \.self) { index in
                let (enter, leave) = progress(index)
                if enter > 0, leave < 1 {
                    word(line.words[index], motion.pose(word: index, enter: enter, leave: leave, time: time, beat: beat))
                }
            }
        }
        .frame(width: line.size.width, height: line.size.height, alignment: .topLeading)
        .rotationEffect(.degrees(motion.lineRotation(at: time)), anchor: .bottomLeading)
    }

    private func word(_ word: StageLine.Word, _ pose: WordPose) -> some View {
        let em = line.fontSize
        // Whole screen pixels keep a pixel font sharp, and nobody sees the difference for others.
        let y = (pose.y * em * displayScale).rounded() / displayScale
        return ZStack {
            if pose.misprint > 0 {
                image(word, Color(palette.blobs[0].mixed(with: .white, 0.3))).offset(x: pose.misprint * em, y: 0.04 * em)
                image(word, Color(palette.blobs[2].mixed(with: .white, 0.3))).offset(x: (0.045 - pose.misprint) * 1.2 * em, y: (0.045 - pose.misprint) * 0.26 * em)
            }
            image(word, Color(palette.ink))
        }
        // The picture has a margin wide enough for the coloured layers.
        .mask { Rectangle().scaleEffect(x: pose.reveal, anchor: .leading) }
        .blur(radius: pose.blur * em)
        .scaleEffect(pose.scale)
        .rotationEffect(.degrees(pose.rotation))
        .opacity(pose.opacity)
        .offset(x: word.origin.x + pose.x * em, y: word.origin.y + y)
    }

    private func image(_ word: StageLine.Word, _ color: Color) -> some View {
        Image(decorative: word.image, scale: displayScale)
            .renderingMode(word.isColored ? .original : .template)
            .foregroundStyle(color)
    }
}

/// A line broken into rows, with a picture of each word.
struct StageLine {
    struct Word {
        let image: CGImage
        /// Emoji keep their own colours.
        let isColored: Bool
        /// Top left corner of the picture within the line, which includes room for swashes.
        let origin: CGPoint
        let size: CGSize
    }

    let words: [Word]
    let fontSize: CGFloat
    let size: CGSize
}

/// Lays lines out and remembers the last few, because the same ones are drawn sixty times a second.
@MainActor final class StageTypesetter {
    private struct Key: Hashable {
        let text: String, font: StageFont, motion: MotionStyle?
        let width: CGFloat, fontSize: CGFloat, displayScale: CGFloat
    }
    private static let rowHeight = 1.18
    /// Script letters and italics reach outside their own width and height.
    private static let bleed = 0.45

    private var cache: [(key: Key, line: StageLine)] = []

    func line(_ text: String, look: StageLook, width: CGFloat, fontSize: CGFloat, displayScale: CGFloat) -> StageLine {
        let key = Key(text: text, font: look.font, motion: look.font == .followStyle ? look.motion : nil,
                      width: width, fontSize: fontSize, displayScale: displayScale)
        if let known = cache.first(where: { $0.key == key }) { return known.line }
        let line = typeset(text, look: look, width: width, fontSize: fontSize, displayScale: displayScale)
        cache = [(key, line)] + cache.prefix(3)
        return line
    }

    private func typeset(_ text: String, look: StageLook, width: CGFloat, fontSize: CGFloat, displayScale: CGFloat) -> StageLine {
        // Such as a window that has no size yet.
        guard width > 0, fontSize > 0 else { return StageLine(words: [], fontSize: fontSize, size: .zero) }
        var words = WordSplitter.split(look.font.displayed(text))
        let sizes = look.font.sizes(near: fontSize, displayScale: displayScale)
        let largest = sizes[0]
        func measure(_ word: String, _ size: CGFloat) -> CGFloat {
            CTLineGetTypographicBounds(ctLine(word, look: look, size: size, in: text), nil, nil, nil)
        }
        let fit = RowFit.fit(maxWidth: width, scales: sizes.map { $0 / largest }) { scale in
            words.map { measure($0, largest * scale) }
        }
        let size = largest * fit.scale
        if fit.isTruncated, let last = fit.rows.last?.last { words[last] = words[last].trimmingCharacters(in: .whitespaces) + "…" }

        let rowHeight = snap(size * Self.rowHeight, displayScale), bleed = snap(size * Self.bleed, displayScale)
        var drawn: [StageLine.Word] = []
        for (row, range) in fit.rows.enumerated() {
            var x: CGFloat = 0
            for index in range {
                let advance = measure(words[index], size)
                let box = CGSize(width: ceil(advance) + 2 * bleed, height: rowHeight + 2 * bleed)
                let line = ctLine(words[index], look: look, size: size, in: text)
                if let image = draw(line, in: box, baseline: bleed + rowHeight / 2 + size * 0.36, x: bleed, look: look, displayScale: displayScale) {
                    let isColored = words[index].unicodeScalars.contains { $0.properties.isEmojiPresentation }
                    let origin = CGPoint(x: snap(x, displayScale) - bleed, y: CGFloat(row) * rowHeight - bleed)
                    drawn.append(.init(image: image, isColored: isColored, origin: origin, size: box))
                }
                x += advance
            }
        }
        return StageLine(words: drawn, fontSize: size, size: CGSize(width: width, height: CGFloat(fit.rows.count) * rowHeight))
    }

    private func ctLine(_ word: String, look: StageLook, size: CGFloat, in text: String) -> CTLine {
        let font = look.font.font(for: text, motion: look.motion, size: size)
        return CTLineCreateWithAttributedString(NSAttributedString(string: word, attributes: [.font: font, .foregroundColor: NSColor.white]))
    }

    private func draw(_ line: CTLine, in box: CGSize, baseline: CGFloat, x: CGFloat, look: StageLook, displayScale: CGFloat) -> CGImage? {
        guard let context = CGContext(data: nil, width: Int((box.width * displayScale).rounded()), height: Int((box.height * displayScale).rounded()),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: displayScale, y: displayScale)
        if look.font == .pixel {
            context.setShouldAntialias(false)
            context.setShouldSmoothFonts(false)
        }
        context.textPosition = CGPoint(x: snap(x, displayScale), y: snap(box.height - baseline, displayScale))
        CTLineDraw(line, context)
        return context.makeImage()
    }

    private func snap(_ value: CGFloat, _ displayScale: CGFloat) -> CGFloat {
        (value * displayScale).rounded() / displayScale
    }
}
