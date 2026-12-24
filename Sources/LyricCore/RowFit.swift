/// How a line is broken into at most three rows, and how much smaller it must be drawn.
public struct RowFit: Equatable, Sendable {
    public static let maxRows = 3
    /// 1 down to 0.6, for fonts that can take any size.
    public static let smoothScales: [Double] = (0...8).map { 1 - Double($0) * 0.05 }

    public let scale: Double
    /// Indices of the words in each row. Words left out by truncation are in none.
    public let rows: [Range<Int>]
    /// The last row must end with an ellipsis, or a single word is wider than the row.
    public let isTruncated: Bool

    public init(scale: Double, rows: [Range<Int>], isTruncated: Bool) {
        self.scale = scale
        self.rows = rows
        self.isTruncated = isTruncated
    }

    /// Takes the first of `scales` at which the words fit. `widths` measures them at a scale.
    public static func fit(maxWidth: Double, scales: [Double], widths: (Double) -> [Double]) -> RowFit {
        var smallest = (scale: 1.0, widths: [Double]())
        for scale in scales {
            let words = widths(scale)
            smallest = (scale, words)
            guard (words.max() ?? 0) <= maxWidth else { continue }
            let rows = wrap(words, into: maxWidth)
            if rows.count <= maxRows { return RowFit(scale: scale, rows: balanced(words, rows: rows, maxWidth: maxWidth), isTruncated: false) }
        }

        var rows = wrap(smallest.widths, into: maxWidth)
        if rows.count > maxRows {
            rows = Array(rows.prefix(maxRows))
            if rows[maxRows - 1].count > 1 { rows[maxRows - 1] = rows[maxRows - 1].dropLast() }
        }
        return RowFit(scale: smallest.scale, rows: rows, isTruncated: true)
    }

    private static func wrap(_ words: [Double], into width: Double) -> [Range<Int>] {
        var rows: [Range<Int>] = []
        var start = 0, used = 0.0
        for (index, word) in words.enumerated() {
            // The allowance keeps rounding from pushing out a word that fits exactly.
            if index > start, used + word > width + 0.001 {
                rows.append(start..<index)
                start = index
                used = 0
            }
            used += word
        }
        if start < words.count { rows.append(start..<words.count) }
        return rows
    }

    /// Narrows the rows as far as possible without needing another one, so that they end up about equally long.
    private static func balanced(_ words: [Double], rows: [Range<Int>], maxWidth: Double) -> [Range<Int>] {
        guard rows.count > 1 else { return rows }
        var low = words.max() ?? 0, high = maxWidth, best = rows
        for _ in 0..<20 {
            let middle = (low + high) / 2
            let candidate = wrap(words, into: middle)
            if candidate.count <= rows.count { (best, high) = (candidate, middle) } else { low = middle }
        }
        return best
    }
}
