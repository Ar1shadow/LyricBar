import CoreGraphics
import Foundation
import ImageIO

/// An sRGB colour with components from 0 to 1.
public struct RGB: Equatable, Sendable {
    public var red, green, blue: Double

    public static let white = RGB(red: 1, green: 1, blue: 1)
    public static let black = RGB(red: 0, green: 0, blue: 0)

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public func mixed(with other: RGB, _ amount: Double) -> RGB {
        RGB(red: red + (other.red - red) * amount, green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount)
    }

    /// The WCAG contrast ratio, from 1 to 21.
    public func contrast(with other: RGB) -> Double {
        let (darker, lighter) = (min(luminance, other.luminance), max(luminance, other.luminance))
        return (lighter + 0.05) / (darker + 0.05)
    }

    private var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func distance(to other: RGB) -> Double {
        let (r, g, b) = (red - other.red, green - other.green, blue - other.blue)
        return (r * r + g * g + b * b).squareRoot()
    }
}

/// Colours for the full-screen background taken from a cover, adjusted until text on them is readable.
public struct CoverPalette: Equatable, Sendable {
    public static let nextLineOpacity = 0.6
    /// How far the background goes towards white on a beat.
    public static let peakBrightening = 0.1

    private static let textContrast = 4.5
    private static let nextLineContrast = 3.0
    private static let fallback = RGB(red: 0.2, green: 0.2, blue: 0.2)

    public let base: RGB
    /// Always three.
    public let blobs: [RGB]
    public let ink: RGB
    /// Dark text on a light background.
    public let isLight: Bool

    public static func make(pixels: [RGB], style: MotionStyle) -> CoverPalette {
        let found = prominentColors(in: pixels)
        let first = found.first ?? fallback
        let isLight = style == .folk && !found.isEmpty
        let target = isLight ? RGB.white : .black
        let ink = isLight ? darkInk(from: found + [first]) : .white
        let amounts = switch style {
        case .dance: (blob: 0.22, base: 0.72)
        case .jazz: (blob: 0.22, base: 0.4)
        case .rock: (blob: 0.3, base: 0.5)
        case .folk: (blob: 0.5, base: 0.62)
        }

        func adjusted(_ color: RGB, _ amount: Double) -> RGB {
            var amount = amount
            while amount < 1, !isReadable(ink, on: color.mixed(with: target, amount), isLight: isLight) { amount += 0.02 }
            return color.mixed(with: target, min(amount, 1))
        }
        var colors = [adjusted(first, amounts.base)] + found.map { adjusted($0, amounts.blob) }
        if found.isEmpty { colors.append(adjusted(first, amounts.blob)) }
        // Shades of the first colour stand in for missing ones. Black and white have shades on one side only.
        let main = colors[1]
        let hasRoom = main.distance(to: target) > 0.2
        for depth in [0.3, 0.55] where colors.count < 4 {
            colors.append(hasRoom ? main.mixed(with: target, depth) : main.mixed(with: isLight ? .black : .white, depth * 0.3))
        }
        // Two light colours can mix to something darker than either, so mixtures are checked too.
        while !areReadable(colors, ink: ink, isLight: isLight), colors.contains(where: { $0.distance(to: target) > 0.001 }) {
            colors = colors.map { $0.mixed(with: target, 0.05) }
        }
        return CoverPalette(base: colors[0], blobs: Array(colors[1...3]), ink: ink, isLight: isLight)
    }

    public static func make(imageData: Data?, style: MotionStyle) -> CoverPalette {
        make(pixels: imageData.map(pixels(of:)) ?? [], style: style)
    }

    // MARK: Readability

    private static func isReadable(_ ink: RGB, on color: RGB, isLight: Bool) -> Bool {
        let peak = isLight ? color : color.mixed(with: .white, peakBrightening)
        return ink.contrast(with: peak) >= textContrast
            && peak.mixed(with: ink, nextLineOpacity).contrast(with: peak) >= nextLineContrast
    }

    private static func areReadable(_ colors: [RGB], ink: RGB, isLight: Bool) -> Bool {
        colors.allSatisfy { color in
            colors.allSatisfy { isReadable(ink, on: color.mixed(with: $0, 0.5), isLight: isLight) }
        }
    }

    /// The darkest colour of the cover, dark enough to leave room for a tinted background.
    private static func darkInk(from colors: [RGB]) -> RGB {
        let darkest = colors.max { $0.contrast(with: .white) < $1.contrast(with: .white) } ?? .black
        var amount = 0.72
        while amount < 1, darkest.mixed(with: .black, amount).contrast(with: .white) < 14 { amount += 0.02 }
        return darkest.mixed(with: .black, min(amount, 1))
    }

    // MARK: Picking colours

    /// Up to three colours that cover much of the picture, or are vivid, and do not look alike.
    private static func prominentColors(in pixels: [RGB]) -> [RGB] {
        struct Bin {
            var count = 0.0, red = 0.0, green = 0.0, blue = 0.0
        }
        func level(_ value: Double) -> Int { min(Int(value * 8), 7) }
        var bins: [Int: Bin] = [:]
        for pixel in pixels {
            let key = level(pixel.red) * 64 + level(pixel.green) * 8 + level(pixel.blue)
            var bin = bins[key] ?? Bin()
            bin.count += 1
            bin.red += pixel.red
            bin.green += pixel.green
            bin.blue += pixel.blue
            bins[key] = bin
        }
        // Sorting by key first keeps the choice the same every time.
        let candidates = bins.sorted { $0.key < $1.key }.map { _, bin in
            let color = RGB(red: bin.red / bin.count, green: bin.green / bin.count, blue: bin.blue / bin.count)
            let high = max(color.red, color.green, color.blue), low = min(color.red, color.green, color.blue)
            return (color: color, score: bin.count * (0.04 + (high - low) / (high + 0.004)))
        }.sorted { $0.score > $1.score }

        var chosen: [RGB] = []
        for (color, _) in candidates where chosen.count < 3 {
            if chosen.allSatisfy({ $0.distance(to: color) > 0.31 }) { chosen.append(color) }
        }
        return chosen
    }

    /// The pixels of a small copy of the picture, without transparent ones.
    private static func pixels(of data: Data) -> [RGB] {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 64] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isDrawn else { return [] }
        return stride(from: 0, to: bytes.count, by: 4).compactMap { index in
            let alpha = Double(bytes[index + 3])
            guard alpha >= 128 else { return nil }
            return RGB(red: Double(bytes[index]) / alpha, green: Double(bytes[index + 1]) / alpha, blue: Double(bytes[index + 2]) / alpha)
        }
    }
}
