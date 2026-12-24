import Testing
@testable import LyricCore

@Suite struct RowFitTests {
    func words(_ count: Int) -> (Double) -> [Double] {
        { Array(repeating: 100 * $0, count: count) }
    }

    @Test func balancesTwoRows() {
        let fit = RowFit.fit(maxWidth: 500, scales: RowFit.smoothScales, widths: words(6))
        #expect(fit == RowFit(scale: 1, rows: [0..<3, 3..<6], isTruncated: false))
    }

    /// Four words fit a row at 0.9, five at 0.8.
    @Test func shrinksToThreeRows() {
        let fit = RowFit.fit(maxWidth: 400, scales: [1, 0.9, 0.8, 0.7, 0.6], widths: words(15))
        #expect(fit == RowFit(scale: 0.8, rows: [0..<5, 5..<10, 10..<15], isTruncated: false))
    }

    /// Six words fit a row at 0.6, and the last row gives up one for the ellipsis.
    @Test func truncatesAtTheSmallestSize() {
        let fit = RowFit.fit(maxWidth: 400, scales: [1, 0.6], widths: words(40))
        #expect(fit == RowFit(scale: 0.6, rows: [0..<6, 6..<12, 12..<17], isTruncated: true))
    }

    @Test func oneWordWiderThanTheScreenStillFitsARow() {
        let fit = RowFit.fit(maxWidth: 400, scales: [1, 0.6]) { [2000 * $0] }
        #expect(fit == RowFit(scale: 0.6, rows: [0..<1], isTruncated: true))
    }

    @Test func emptyLineHasNoRows() {
        let fit = RowFit.fit(maxWidth: 400, scales: [1, 0.6]) { _ in [] }
        #expect(fit == RowFit(scale: 1, rows: [], isTruncated: false))
    }

    @Test func smoothScalesEndAtSixtyPercent() {
        #expect(RowFit.smoothScales.first == 1)
        #expect(abs(RowFit.smoothScales.last! - 0.6) < 0.0001)
        #expect(RowFit.smoothScales.count == 9)
    }
}
