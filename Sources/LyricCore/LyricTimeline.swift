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
        return LyricFrame(current: lines[sungIndex].text, next: next?.text)
    }

    public func nextChange(after time: TimeInterval) -> TimeInterval? {
        lines.first { $0.time > time }?.time
    }
}
