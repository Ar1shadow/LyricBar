import Foundation

public struct LyricTimeline: Equatable, Sendable {
    /// A blank line only counts as an interlude when the next line is further away than this.
    static let interludeThreshold: TimeInterval = 5

    private let lines: [LyricLine]

    /// `lines` must be sorted by time, as `LRCParser` returns them.
    public init(lines: [LyricLine]) {
        self.lines = lines
    }

    public func frame(at time: TimeInterval) -> LyricFrame {
        let next = lines.first { $0.time > time && !$0.text.isEmpty }
        let sungIndex = lines.lastIndex { $0.time <= time && !$0.text.isEmpty }
        guard let sungIndex else { return LyricFrame(current: nil, next: next?.text) }

        let blankIndex = sungIndex + 1
        if let next, lines[blankIndex].text.isEmpty, lines[blankIndex].time <= time,
           next.time - lines[blankIndex].time > Self.interludeThreshold {
            return LyricFrame(current: nil, next: next.text)
        }
        return LyricFrame(current: original(at: lines[sungIndex].time), next: next?.text)
    }

    /// When the line that `frame(at:)` calls current began. Tells repeated lines apart.
    public func currentStart(at time: TimeInterval) -> TimeInterval? {
        guard frame(at: time).current != nil else { return nil }
        return lines.last { $0.time <= time && !$0.text.isEmpty }?.time
    }

    /// Translations often follow the original with the same timestamp. The first one is what is sung.
    private func original(at time: TimeInterval) -> String? {
        lines.first { $0.time == time && !$0.text.isEmpty }?.text
    }

    public func nextChange(after time: TimeInterval) -> TimeInterval? {
        lines.first { $0.time > time }?.time
    }
}
