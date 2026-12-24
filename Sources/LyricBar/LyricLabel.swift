import CoreText
import LyricCore
import SwiftUI

/// One line of lyrics. Drawn with Core Text because pixel fonts need antialiasing off and whole-pixel positions.
struct LyricLabel: View {
    let text: String
    let style: LyricStyle
    let role: LineRole
    let width: CGFloat
    var fit = LineFit.normal
    /// When a scrolling line has to have reached its end.
    var scrollEnd: Date?
    var isPlaying = true

    var body: some View {
        if fit == .scrolling {
            ScrollingLine(text: text, style: style, role: role, width: width, end: scrollEnd, isPlaying: isPlaying)
        } else {
            LineCanvas(text: text, style: style, role: role, width: width, scale: scale)
        }
    }

    private var scale: CGFloat {
        if case .shrunk(let scale) = fit { scale } else { 1 }
    }
}

private struct ScrollingLine: View {
    let text: String
    let style: LyricStyle
    let role: LineRole
    let width: CGFloat
    let end: Date?
    let isPlaying: Bool

    @State private var scroll = LineScroll()
    @State private var fraction = 0.0

    var body: some View {
        // Room for glyphs that lean past their own width.
        let textWidth = style.width(of: text, role: role) + 8
        LineCanvas(text: text, style: style, role: role, width: textWidth, scale: 1)
            .offset(x: (width - textWidth) * fraction)
            .frame(width: width, alignment: .leading)
            // Cuts the sides only, because script descenders reach below the line box.
            .mask { Rectangle().padding(.vertical, -LineCanvas.bleed) }
            .onAppear { if isPlaying { run() } }
            .onChange(of: isPlaying) { isPlaying ? run() : stop() }
            .accessibilityElement()
            .accessibilityLabel(text)
    }

    private func run() {
        scroll.run(at: Date(), until: end)
        withAnimation(.linear(duration: scroll.duration).delay(scroll.delay)) { fraction = 1 }
    }

    private func stop() {
        let now = Date()
        scroll.stop(at: now)
        // An animation of no length replaces the one under way, which would otherwise run on.
        withAnimation(.linear(duration: 0)) { fraction = scroll.fraction(at: now) }
    }
}

private struct LineCanvas: View {
    let text: String
    let style: LyricStyle
    let role: LineRole
    let width: CGFloat
    let scale: CGFloat

    /// Ascenders and descenders of script fonts reach outside the line box.
    static let bleed: CGFloat = 6

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Canvas { context, size in
            context.withCGContext { draw(in: $0, size: size) }
        }
        .frame(width: width, height: role.lineHeight + 2 * Self.bleed)
        .padding(.vertical, -Self.bleed)
        .accessibilityElement()
        .accessibilityLabel(text)
    }

    private func draw(in context: CGContext, size: CGSize) {
        let font = style.font(role, for: text, scale: scale)
        let color = role.isCurrent ? NSColor.white : NSColor(srgbRed: 0x98 / 255, green: 0x98 / 255, blue: 0x9E / 255, alpha: 1)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        var line = CTLineCreateWithAttributedString(NSAttributedString(string: style.displayed(text), attributes: attributes))
        if CTLineGetTypographicBounds(line, nil, nil, nil) > size.width + 0.5 {
            let ellipsis = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attributes))
            line = CTLineCreateTruncatedLine(line, size.width, .end, ellipsis) ?? line
        }

        let snap = { (value: CGFloat) in (value * displayScale).rounded() / displayScale }
        let x = snap((size.width - CTLineGetTypographicBounds(line, nil, nil, nil)) / 2)
        // Centres Chinese characters, which reach about 0.36 em above and below their middle.
        let baseline = snap(size.height / 2 + font.pointSize * 0.36)

        if style == .pixel {
            context.setShouldAntialias(false)
            context.setShouldSmoothFonts(false)
        }
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: x, y: baseline)
        CTLineDraw(line, context)
    }
}
