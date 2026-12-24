import CoreGraphics
import Testing
@testable import LyricCore

@Suite struct IslandLayoutTests {
    static let notch = CGSize(width: 185, height: 32)
    static let lyrics = IslandContent.lyrics(LyricFrame(current: "一", next: "二"))
    static let info = IslandContent.trackInfo(Track(title: "歌", artist: "甲", album: "", duration: 1))

    static func layout(_ content: IslandContent, width: CGFloat = 200, canShrink: Bool = true) -> IslandLayout {
        .resting(content, notch: notch, currentWidth: width, canShrink: canShrink)
    }

    @Test func heightFollowsContent() {
        #expect(Self.layout(Self.lyrics).size == CGSize(width: 340, height: 78))
        #expect(Self.layout(Self.info).size == CGSize(width: 340, height: 58))
        #expect(Self.layout(.permissionNeeded).size == CGSize(width: 340, height: 58))
        #expect(Self.layout(.collapsed).size == Self.notch)
        #expect(Self.layout(.hidden).size == .zero)
    }

    @Test(arguments: [(200, 340), (400, 428), (452, 480)] as [(CGFloat, CGFloat)])
    func widensForLongLines(text: CGFloat, island: CGFloat) {
        let layout = Self.layout(Self.lyrics, width: text)
        #expect(layout.size.width == island)
        #expect(layout.fit == .normal)
    }

    @Test(arguments: [(500, 0.904), (565, 0.8)] as [(CGFloat, CGFloat)])
    func shrinksWhenWideningIsNotEnough(text: CGFloat, scale: CGFloat) throws {
        let layout = Self.layout(Self.lyrics, width: text)
        #expect(layout.size.width == 480)
        guard case .shrunk(let actual) = layout.fit else { Issue.record("expected shrunk, got \(layout.fit)"); return }
        #expect(abs(actual - scale) < 0.001)
    }

    @Test func scrollsWhenShrinkingIsNotEnoughOrNotAllowed() {
        #expect(Self.layout(Self.lyrics, width: 600).fit == .scrolling)
        #expect(Self.layout(Self.lyrics, width: 500, canShrink: false).fit == .scrolling)
    }
}
