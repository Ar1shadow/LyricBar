import Foundation

public enum StageCommand: Equatable, Sendable {
    case player(PlayerCommand)
    /// Shows the lyrics of this song so many seconds earlier.
    case nudge(TimeInterval)
    case close
}

public enum StageKeys {
    /// nil for keys that the full-screen lyrics do not use. Shortcuts such as Command-N belong to the system.
    /// While an album is being picked, all keys but Esc are for typing, and Esc first goes to an unfinished word.
    public static func command(keyCode: UInt16, characters: String, isRepeat: Bool, hasModifiers: Bool,
                               isPicking: Bool = false, isComposing: Bool = false) -> StageCommand? {
        guard !hasModifiers else { return nil }
        if isPicking { return keyCode == 53 && !isRepeat && !isComposing ? .close : nil }
        switch keyCode {
        case 123: return .nudge(-0.5)
        case 124: return .nudge(0.5)
        default: break
        }
        // Holding any other key would skip songs or flip between play and pause.
        guard !isRepeat else { return nil }
        if keyCode == 53 { return .close }
        switch characters.lowercased() {
        case " ": return .player(.playPause)
        case "n": return .player(.next)
        case "p": return .player(.previous)
        default: return nil
        }
    }
}
