import Foundation

/// One long-lived thread for AppleScript. Music can take a second to answer, which would freeze
/// animations on the main thread, and NSAppleScript objects must stay on the thread that made them.
final class ScriptThread: @unchecked Sendable {
    private let condition = NSCondition()
    private var jobs: [@Sendable () -> Void] = []

    init() {
        let thread = Thread { [self] in
            while true { autoreleasepool { nextJob()() } }
        }
        thread.name = "LyricBar.AppleScript"
        thread.stackSize = 4 << 20
        thread.start()
    }

    func run<T: Sendable>(_ job: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            enqueue { continuation.resume(returning: job()) }
        }
    }

    func enqueue(_ job: @escaping @Sendable () -> Void) {
        condition.withLock {
            jobs.append(job)
            condition.signal()
        }
    }

    private func nextJob() -> @Sendable () -> Void {
        condition.withLock {
            while jobs.isEmpty { condition.wait() }
            return jobs.removeFirst()
        }
    }
}
