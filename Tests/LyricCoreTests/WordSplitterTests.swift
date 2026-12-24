import Testing
@testable import LyricCore

@Suite struct WordSplitterTests {
    @Test(arguments: [
        ("Write me when", ["Write ", "me ", "when"]),
        ("La nuit s’éveille", ["La ", "nuit ", "s’éveille"]),
        ("夜里的风 慢慢", ["夜", "里", "的", "风 ", "慢", "慢"]),
        ("你好, 世界!", ["你", "好, ", "世", "界!"]),
        ("「夜」の風", ["「夜」", "の", "風"]),
        ("사랑해 너를", ["사랑해 ", "너를"]),
        ("我love你", ["我", "love", "你"]),
        ("Hey(oh) 👨‍👩‍👧", ["Hey(oh) ", "👨‍👩‍👧"]),
        ("...", ["..."]),
        ("", []),
    ])
    func splits(text: String, words: [String]) {
        #expect(WordSplitter.split(text) == words)
        #expect(WordSplitter.split(text).joined() == text)
    }
}
