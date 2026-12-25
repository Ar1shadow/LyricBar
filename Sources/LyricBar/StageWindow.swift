import AppKit
import LyricCore
import SwiftUI

/// The full-screen lyrics in a system full-screen window, which gets a desktop of its own.
/// LyricBar has no Dock icon, so it has to activate itself to receive keys.
@MainActor final class StageWindow: NSObject, NSWindowDelegate {
    var onVisibilityChange: ((Bool) -> Void)?
    /// False from the moment it is asked to close.
    var isOpen: Bool { window != nil && !isClosing }
    private(set) var window: NSWindow?

    private let content: AnyView
    private let isPicking: () -> Bool
    private let onCommand: (StageCommand) -> Void
    private var displayID: CGDirectDisplayID?
    private var previousApp: NSRunningApplication?
    private var isVisible = false
    private var isClosing = false
    /// The system ignores requests that arrive while the window is still entering or leaving full screen.
    private var isChanging = false
    private var activity: (any NSObjectProtocol)?

    /// While `isPicking`, keys are for typing.
    init(content: some View, isPicking: @escaping () -> Bool = { false }, onCommand: @escaping (StageCommand) -> Void) {
        self.content = AnyView(content)
        self.isPicking = isPicking
        self.onCommand = onCommand
        super.init()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateVisibility() }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.closeIfScreenIsGone() }
        }
    }

    func open() {
        if let window {
            // Goes back to its desktop.
            guard !isClosing else { return }
            NSApp.activate()
            return window.makeKeyAndOrderFront(nil)
        }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        previousApp = NSWorkspace.shared.frontmostApplication
        displayID = screen.displayID

        let window = KeyWindow(contentRect: screen.visibleFrame, styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
        window.onCommand = onCommand
        window.isPicking = isPicking
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = .black
        window.collectionBehavior = [.fullScreenPrimary]
        window.contentView = NSHostingView(rootView: content)
        window.delegate = self
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.toggleFullScreen(nil)
    }

    func close() {
        guard let window, !isClosing else { return }
        isClosing = true
        // Someone who closes it from another desktop is busy there already.
        if !isChanging, !window.isOnActiveSpace { previousApp = nil }
        updateVisibility()
        if !isChanging { leaveFullScreen() }
    }

    func keepDisplayOn(_ isOn: Bool) {
        if isOn, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .idleDisplaySleepDisabled, reason: "Full-screen lyrics")
        } else if !isOn, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }

    private func leaveFullScreen() {
        guard let window else { return }
        if window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) } else { finish() }
    }

    private func finish() {
        window?.delegate = nil
        window?.orderOut(nil)
        window = nil
        isClosing = false
        isChanging = false
        updateVisibility()
        previousApp?.activate()
        previousApp = nil
    }

    private func updateVisibility() {
        let isVisible = !isClosing && window.map { $0.occlusionState.contains(.visible) && $0.isOnActiveSpace } ?? false
        guard isVisible != self.isVisible else { return }
        self.isVisible = isVisible
        onVisibilityChange?(isVisible)
    }

    private func closeIfScreenIsGone() {
        guard isOpen, !NSScreen.screens.contains(where: { $0.displayID == displayID }) else { return }
        close()
    }

    // MARK: NSWindowDelegate

    func windowDidChangeOcclusionState(_ notification: Notification) { updateVisibility() }

    func windowWillEnterFullScreen(_ notification: Notification) { isChanging = true }

    func windowDidEnterFullScreen(_ notification: Notification) {
        isChanging = false
        guard isClosing else { return }
        // The system still ignores a request made from inside this call.
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.leaveFullScreen() }
        }
    }

    /// The lyrics stay in an ordinary window, where Esc still closes them.
    func windowDidFailToEnterFullScreen(_ window: NSWindow) {
        isChanging = false
        if isClosing { finish() }
    }

    /// Also happens when the user leaves full screen with the green button.
    func windowWillExitFullScreen(_ notification: Notification) {
        isChanging = true
        isClosing = true
        updateVisibility()
    }

    func windowDidExitFullScreen(_ notification: Notification) { finish() }

    func windowDidFailToExitFullScreen(_ window: NSWindow) {
        isChanging = false
        isClosing = false
        updateVisibility()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        close()
        return false
    }
}

/// Handles its keys before any button can, so that Space never presses the button that was clicked last.
private final class KeyWindow: NSWindow {
    var onCommand: ((StageCommand) -> Void)?
    var isPicking: () -> Bool = { false }

    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown else { return super.sendEvent(event) }
        let isPicking = isPicking(), isComposing = (firstResponder as? NSTextView)?.hasMarkedText() ?? false
        func command(isRepeat: Bool) -> StageCommand? {
            StageKeys.command(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers ?? "", isRepeat: isRepeat,
                              hasModifiers: !event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                              isPicking: isPicking, isComposing: isComposing)
        }
        if let command = command(isRepeat: event.isARepeat) {
            onCommand?(command)
        } else if command(isRepeat: false) == nil {
            super.sendEvent(event)
        }
    }
}

private extension NSScreen {
    var displayID: CGDirectDisplayID? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
}
