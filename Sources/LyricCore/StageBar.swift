import Foundation

/// The full-screen control bar, which is a small ball until it is clicked, and rolls up again when it is not used.
public struct StageBar: Equatable, Sendable {
    static let rest: TimeInterval = 5

    public private(set) var isOpen = false
    /// nil while it stays as it is.
    public var closesAt: Date? { isOpen && !isMenuOpen ? lastUse.addingTimeInterval(Self.rest) : nil }

    private var isMenuOpen = false
    private var lastUse = Date.distantPast

    public init() {}

    public mutating func toggle(now: Date) {
        isOpen.toggle()
        lastUse = now
    }

    public mutating func use(now: Date) { lastUse = now }

    public mutating func close() { isOpen = false }

    public mutating func menuOpened() { isMenuOpen = true }

    public mutating func menuClosed(now: Date) {
        isMenuOpen = false
        lastUse = now
    }
}
