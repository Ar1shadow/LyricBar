import Testing
@testable import LyricCore

@Suite struct LRCParserTests {
    @Test func parsesTwoAndThreeDigitFractions() {
        #expect(LRCParser.parse("[00:01.50]一\n[01:02.345]二")
            == [.init(time: 1.5, text: "一"), .init(time: 62.345, text: "二")])
    }

    @Test func handlesCRLFMultipleStampsAndDisorder() {
        #expect(LRCParser.parse("[00:09.00]尾\r\n[00:05.00][00:01.00] 副歌 \r\n")
            == [.init(time: 1, text: "副歌"), .init(time: 5, text: "副歌"), .init(time: 9, text: "尾")])
    }

    @Test func keepsTimedBlanksAndSkipsMetadata() {
        #expect(LRCParser.parse("[ar:某人]\n没有时间\n[00:03.00]") == [.init(time: 3, text: "")])
    }

    @Test func returnsEmptyForUntimedText() {
        #expect(LRCParser.parse("一\n二").isEmpty)
    }

    @Test func keepsBracketsInsideTheLyric() {
        #expect(LRCParser.parse("[00:02.00]唱 [和声]") == [.init(time: 2, text: "唱 [和声]")])
    }
}
