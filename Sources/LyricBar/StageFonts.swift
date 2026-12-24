import AppKit
import LyricCore

extension StageFont {
    /// Sizes the font may take, largest first. A pixel font must keep each of its pixels on whole screen pixels.
    func sizes(near size: CGFloat, displayScale: CGFloat) -> [CGFloat] {
        guard self == .pixel else { return RowFit.smoothScales.map { size * $0 } }
        let step = 12 / displayScale
        let largest = max((size / step).rounded(.down), 1)
        return stride(from: largest, through: max((largest * 0.6).rounded(.up), 1), by: -1).map { $0 * step }
    }

    func font(for text: String, motion: MotionStyle, size: CGFloat) -> NSFont {
        switch self {
        case .standard: return LyricStyle.standard.font(size: size, isBold: true, for: text)
        case .pixel: return LyricStyle.pixel.font(size: size, isBold: true, for: text)
        case .script: return LyricStyle.script.font(size: size, isBold: true, for: text)
        case .followStyle: break
        }
        let system = NSFont.systemFont(ofSize: size, weight: .heavy)
        switch motion {
        case .dance: return system.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? system
        case .jazz: return .cascading(["Didot-Italic", "STSongti-SC-Regular"], size: size) ?? system
        case .rock: return .cascading(["Rockwell-Bold", "PingFangSC-Semibold"], size: size) ?? system
        case .folk: return LyricStyle.script.font(size: size, isBold: true, for: text)
        }
    }

    func displayed(_ text: String) -> String {
        self == .pixel ? LyricStyle.pixel.displayed(text) : text
    }
}
