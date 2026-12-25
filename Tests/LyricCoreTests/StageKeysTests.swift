import Testing
@testable import LyricCore

@Suite struct StageKeysTests {
    private func command(_ keyCode: UInt16, _ characters: String, isRepeat: Bool = false, hasModifiers: Bool = false) -> StageCommand? {
        StageKeys.command(keyCode: keyCode, characters: characters, isRepeat: isRepeat, hasModifiers: hasModifiers)
    }

    @Test func mapsKeys() {
        #expect(command(49, " ") == .player(.playPause))
        #expect(command(45, "n") == .player(.next))
        #expect(command(45, "N") == .player(.next))
        #expect(command(35, "p") == .player(.previous))
        #expect(command(123, "") == .nudge(-0.5))
        #expect(command(124, "") == .nudge(0.5))
        #expect(command(53, "") == .close)
        #expect(command(0, "a") == nil)
    }

    @Test func holdingAKeyActsOnce() {
        #expect(command(49, " ", isRepeat: true) == nil)
        #expect(command(45, "n", isRepeat: true) == nil)
        #expect(command(35, "p", isRepeat: true) == nil)
        #expect(command(53, "", isRepeat: true) == nil)
        #expect(command(123, "", isRepeat: true) == .nudge(-0.5))
        #expect(command(124, "", isRepeat: true) == .nudge(0.5))
    }

    @Test func leavesShortcutsAlone() {
        for (code, characters) in [(49, " "), (45, "n"), (35, "p"), (123, ""), (124, ""), (53, "")] as [(UInt16, String)] {
            #expect(command(code, characters, hasModifiers: true) == nil)
        }
    }

    @Test func leavesTypingToThePicker() {
        func picking(_ keyCode: UInt16, _ characters: String, isComposing: Bool = false) -> StageCommand? {
            StageKeys.command(keyCode: keyCode, characters: characters, isRepeat: false, hasModifiers: false, isPicking: true, isComposing: isComposing)
        }
        for (code, characters) in [(49, " "), (45, "n"), (35, "p"), (123, ""), (124, "")] as [(UInt16, String)] {
            #expect(picking(code, characters) == nil)
        }
        #expect(picking(53, "") == .close)
        // Esc takes back what an input method has not finished yet.
        #expect(picking(53, "", isComposing: true) == nil)
    }
}
