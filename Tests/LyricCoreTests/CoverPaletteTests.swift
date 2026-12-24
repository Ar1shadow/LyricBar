import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import LyricCore

@Suite struct CoverPaletteTests {
    static let white = RGB.white, black = RGB.black
    static let orange = RGB(red: 0.9, green: 0.45, blue: 0.1), teal = RGB(red: 0.1, green: 0.55, blue: 0.55)
    static let cream = RGB(red: 0.94, green: 0.86, blue: 0.68)

    static func cover(_ parts: (RGB, Int)...) -> [RGB] {
        parts.flatMap { Array(repeating: $0.0, count: $0.1) }
    }

    static let covers: [[RGB]] = [
        cover((white, 1000)), cover((black, 1000)), cover((white, 500), (black, 500)),
        cover((RGB(red: 0.5, green: 0.5, blue: 0.5), 1000)),
        cover((cream, 500), (orange, 300), (teal, 200)),
        cover((RGB(red: 1, green: 0.95, blue: 0.1), 500), (RGB(red: 1, green: 0, blue: 0.8), 500)),
        cover((RGB(red: 1, green: 0.8, blue: 0.85), 500), (RGB(red: 0.8, green: 1, blue: 0.8), 500)),
        cover((RGB(red: 1, green: 1, blue: 0), 400), (RGB(red: 0, green: 0, blue: 1), 400), (RGB(red: 0, green: 1, blue: 1), 200)),
        [teal], [],
    ]

    @Test(arguments: covers, MotionStyle.allCases) func textIsAlwaysReadable(cover: [RGB], style: MotionStyle) {
        let palette = CoverPalette.make(pixels: cover, style: style)
        #expect(palette.blobs.count == 3)
        let colors = [palette.base] + palette.blobs
        let mixes = colors.flatMap { color in colors.map { color.mixed(with: $0, 0.5) } }
        for color in colors + mixes {
            let peak = palette.isLight ? color : color.mixed(with: Self.white, CoverPalette.peakBrightening)
            #expect(palette.ink.contrast(with: peak) >= 4.5)
            #expect(peak.mixed(with: palette.ink, CoverPalette.nextLineOpacity).contrast(with: peak) >= 3)
        }
    }

    @Test(arguments: covers) func onlyFolkIsLight(cover: [RGB]) {
        for style in MotionStyle.allCases {
            let palette = CoverPalette.make(pixels: cover, style: style)
            #expect(palette.isLight == (style == .folk && !cover.isEmpty))
            if style != .folk { #expect(palette.ink == Self.white) }
        }
    }

    @Test func picksDifferentColors() {
        let palette = CoverPalette.make(pixels: Self.cover((Self.orange, 500), (Self.teal, 300), (Self.cream, 200)), style: .dance)
        let hues = palette.blobs.map { ($0.red > $0.blue * 2, $0.blue > $0.red) }
        #expect(hues[0].0 && !hues[0].1)
        #expect(palette.blobs.contains { $0.blue > $0.red })
        #expect(palette.blobs[0] != palette.blobs[1] && palette.blobs[1] != palette.blobs[2])
    }

    @Test func fillsUpWithShadesOfOneColor() {
        let palette = CoverPalette.make(pixels: Self.cover((RGB(red: 0.1, green: 0.2, blue: 0.8), 100)), style: .dance)
        #expect(palette.blobs.allSatisfy { $0.blue > $0.red && $0.blue > $0.green })
        #expect(palette.blobs[0] != palette.blobs[1] && palette.blobs[1] != palette.blobs[2] && palette.blobs[0] != palette.blobs[2])
    }

    @Test func contrastMatchesTheStandard() {
        #expect(abs(Self.black.contrast(with: Self.white) - 21) < 0.001)
        #expect(abs(Self.white.contrast(with: Self.black) - 21) < 0.001)
        #expect(Self.teal.contrast(with: Self.teal) == 1)
    }

    static func png(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, alpha: CGFloat) -> Data {
        let context = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha))
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    @Test(arguments: MotionStyle.allCases) func badImagesFallBackToGray(style: MotionStyle) {
        let fallback = CoverPalette.make(pixels: [], style: style)
        #expect(abs(fallback.base.red - fallback.base.blue) < 0.05)
        // Dark for every style, because the picture shown instead of the cover is dark too.
        #expect(!fallback.isLight)
        #expect(fallback.base.red < 0.3)
        for data in [nil, Data(), Data("not an image".utf8), Self.png(0, 0, 0, alpha: 0)] {
            #expect(CoverPalette.make(imageData: data, style: style) == fallback)
        }
        let whole = Self.png(1, 0, 0, alpha: 1)
        _ = CoverPalette.make(imageData: whole.prefix(whole.count / 2), style: style)
    }

    @Test func readsARealImage() {
        let palette = CoverPalette.make(imageData: Self.png(0.9, 0.1, 0.1, alpha: 1), style: .rock)
        #expect(palette.blobs.allSatisfy { $0.red > $0.green * 1.5 && $0.red > $0.blue * 1.5 })
    }
}
