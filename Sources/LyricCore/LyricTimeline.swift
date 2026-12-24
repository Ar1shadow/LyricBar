import Foundation

/// A line and the time it is shown. `end` is nil when nothing follows it.
public struct TimedLine: Equatable, Sendable {
    public let text: String
    public let start: TimeInterval
    public let end: TimeInterval?

    public init(text: String, start: TimeInterval, end: TimeInterval?) {
        self.text = text
        self.start = start
        self.end = end
    }
}

/// `LyricFrame` with the times that full-screen motion needs. `previous` may still be leaving.
public struct StageLines: Equatable, Sendable {
    public let previous: TimedLine?
    public let current: TimedLine?
    public let next: String?

    public init(previous: TimedLine?, current: TimedLine?, next: String?) {
        self.previous = previous
        self.current = current
        self.next = next
    }
}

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

    /// Depends on the lyrics alone, so a line keeps its start and end for as long as it is shown.
    public func stageLines(at time: TimeInterval) -> StageLines {
        let frame = frame(at: time)
        guard let sung = lines.last(where: { $0.time <= time && !$0.text.isEmpty }) else {
            return StageLines(previous: nil, current: nil, next: frame.next)
        }
        let latest = timedLine(startingAt: sung.time)
        if frame.current == nil { return StageLines(previous: latest, current: nil, next: frame.next) }
        let before = lines.last { $0.time < sung.time && !$0.text.isEmpty }
        return StageLines(previous: before.flatMap { timedLine(startingAt: $0.time) }, current: latest, next: frame.next)
    }

    private func timedLine(startingAt start: TimeInterval) -> TimedLine? {
        guard let text = original(at: start) else { return nil }
        guard let next = lines.first(where: { $0.time > start && !$0.text.isEmpty })?.time else {
            return TimedLine(text: text, start: start, end: nil)
        }
        // The same test for an interlude as in `frame(at:)`. Something follows, because `next` exists.
        let following = lines[lines.lastIndex { $0.time == start && !$0.text.isEmpty }! + 1]
        let isInterlude = following.text.isEmpty && next - following.time > Self.interludeThreshold
        return TimedLine(text: text, start: start, end: isInterlude ? following.time : next)
    }

    /// Translations often follow the original with the same timestamp. The first one is what is sung.
    private func original(at time: TimeInterval) -> String? {
        lines.first { $0.time == time && !$0.text.isEmpty }?.text
    }

    public func nextChange(after time: TimeInterval) -> TimeInterval? {
        lines.first { $0.time > time }?.time
    }
}
