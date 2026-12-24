import Foundation

public enum PlayerCommand: Sendable {
    case playPause, next, previous
}

@MainActor public protocol PlayerSource: AnyObject {
    func read() async -> PlayerReading
    func send(_ command: PlayerCommand)
    func artwork() async -> Data?
    /// Called when the player announces a change, or is opened or quit.
    var onChange: (@MainActor () -> Void)? { get set }
}
