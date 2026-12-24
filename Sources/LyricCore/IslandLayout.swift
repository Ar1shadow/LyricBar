import CoreGraphics

public enum LineFit: Equatable, Sendable {
    case normal
    case shrunk(CGFloat)
    case scrolling

    static let minimumScale: CGFloat = 0.8

    /// Shrinks a line down to 80% before giving up and scrolling it.
    public static func fitting(_ width: CGFloat, into available: CGFloat, canShrink: Bool) -> LineFit {
        if width <= available { return .normal }
        let scale = available / width
        return canShrink && scale >= minimumScale ? .shrunk(scale) : .scrolling
    }
}

/// Size of the island while it is not expanded.
public struct IslandLayout: Equatable, Sendable {
    public static let expandedWidth: CGFloat = 380
    public static let maximumWidth: CGFloat = 480
    public static let horizontalPadding: CGFloat = 14
    static let minimumWidth: CGFloat = 340

    public let size: CGSize
    public let fit: LineFit

    public static func resting(
        _ content: IslandContent, notch: CGSize, currentWidth: CGFloat, canShrink: Bool
    ) -> IslandLayout {
        let extraHeight: CGFloat
        switch content {
        case .hidden: return IslandLayout(size: .zero, fit: .normal)
        case .collapsed: return IslandLayout(size: notch, fit: .normal)
        case .permissionNeeded, .trackInfo: extraHeight = 26
        case .lyrics: extraHeight = 46
        }

        let width = min(max(currentWidth + 2 * horizontalPadding, minimumWidth), maximumWidth)
        let fit = LineFit.fitting(currentWidth, into: maximumWidth - 2 * horizontalPadding, canShrink: canShrink)
        return IslandLayout(size: CGSize(width: width, height: notch.height + extraHeight), fit: fit)
    }
}
