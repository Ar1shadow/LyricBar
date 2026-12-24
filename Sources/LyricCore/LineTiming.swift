import Foundation

/// When each word of a line appears and leaves, in song time. Lyrics only say when a line starts,
/// so words are spread over it.
public struct LineTiming: Sendable {
    private enum Share {
        /// The last word starts to appear before this much of the line has passed.
        static let appearing = 0.6
        /// Every word is clear by then, so that short lines can still be read.
        static let readable = 0.75
        /// The old line is gone before this much of the next one has passed.
        static let leaving = 0.25
    }
    private static let longestStep: TimeInterval = 0.45
    /// Used for the last line, whose length is unknown.
    private static let defaultStep: TimeInterval = 0.3

    public let enterDuration: TimeInterval

    private let line: TimedLine
    private let wordCount: Int
    private let step: TimeInterval
    private let leaveDuration: TimeInterval
    private let leaveStagger: TimeInterval

    public init(line: TimedLine, wordCount: Int, style: MotionStyle) {
        self.line = line
        self.wordCount = max(wordCount, 1)
        let natural = switch style {
        case .dance: (enter: 0.34, leave: 0.18, stagger: 0.012)
        case .jazz: (enter: 1.5, leave: 1.9, stagger: 0.045)
        case .rock: (enter: 0.52, leave: 0.42, stagger: 0.018)
        case .folk: (enter: 0.9, leave: 1.0, stagger: 0.02)
        }
        (leaveDuration, leaveStagger) = (natural.leave, natural.stagger)
        if let end = line.end {
            let length = max(end - line.start, 0)
            step = min(Share.appearing * length / Double(self.wordCount), Self.longestStep)
            enterDuration = min(natural.enter, Share.readable * length - Double(self.wordCount - 1) * step)
        } else {
            step = Self.defaultStep
            enterDuration = natural.enter
        }
    }

    public func appears(_ word: Int) -> TimeInterval {
        line.start + Double(word) * step
    }

    /// 0 before the word appears, 1 once it is clear.
    public func enter(_ word: Int, at time: TimeInterval) -> Double {
        Self.progress(time - appears(word), of: enterDuration)
    }

    /// 0 while the word stays, 1 once it is gone. `nextLength` is how long the following line lasts,
    /// or nil when an interlude follows or the length is unknown.
    public func leave(_ word: Int, at time: TimeInterval, nextLength: TimeInterval?) -> Double {
        guard let end = line.end, time > end else { return 0 }
        let pace = leavePace(nextLength: nextLength)
        return Self.progress(time - end - Double(word) * leaveStagger * pace, of: leaveDuration * pace)
    }

    /// When the last word is gone.
    public func leaveEnds(nextLength: TimeInterval?) -> TimeInterval? {
        line.end.map { $0 + naturalLeave * leavePace(nextLength: nextLength) }
    }

    private var naturalLeave: TimeInterval { leaveDuration + Double(wordCount - 1) * leaveStagger }

    /// 1 at the natural speed, less when the next line is short.
    private func leavePace(nextLength: TimeInterval?) -> Double {
        guard let nextLength else { return 1 }
        return min(max(Share.leaving * nextLength, 0) / naturalLeave, 1)
    }

    private static func progress(_ elapsed: TimeInterval, of duration: TimeInterval) -> Double {
        if elapsed <= 0 { return 0 }
        return duration > 0 ? min(elapsed / duration, 1) : 1
    }
}
