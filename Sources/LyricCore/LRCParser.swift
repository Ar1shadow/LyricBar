import Foundation

public enum LRCParser {
    public static func parse(_ text: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            var rest = raw.drop(while: \.isWhitespace)
            var times: [TimeInterval] = []
            while let match = rest.prefixMatch(of: /\[(\d+):(\d{1,2}(?:\.\d+)?)\]\s*/),
                  let minutes = Double(match.1), let seconds = Double(match.2) {
                times.append(minutes * 60 + seconds)
                rest = rest[match.range.upperBound...]
            }
            let lyric = rest.trimmingCharacters(in: .whitespaces)
            lines += times.map { LyricLine(time: $0, text: lyric) }
        }
        return lines.enumerated()
            .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }
            .map(\.element)
    }
}
