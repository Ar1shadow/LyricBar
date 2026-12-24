import AppKit
import LyricCore
import SwiftUI

/// A transparent window of fixed size over the notch. Only the black shape inside it changes size.
@MainActor final class IslandWindow {
    private enum Delay {
        static let expand: TimeInterval = 0.15
        static let collapse: TimeInterval = 0.3
        /// Lets the closing animation finish before the window goes away.
        static let orderOut: TimeInterval = 0.5
        static let tracking: TimeInterval = 0.05
    }

    private let model: IslandModel
    private let presentation: IslandPresentation
    private let panel: IslandPanel
    private var notch = NSRect.zero
    private var pointerMonitor: Any?
    private var expandTimer: Timer?
    private var trackingTimer: Timer?
    private var orderOutTimer: Timer?
    private var leftAt: Date?

    init(model: IslandModel, presentation: IslandPresentation) {
        self.model = model
        self.presentation = presentation
        panel = IslandPanel(content: IslandView(model: model, presentation: presentation))

        // Events that reach other apps, which is every move while the island ignores the mouse.
        pointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateScreen() }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateScreen() }
        }
        updateScreen()
    }

    /// Shows or removes the window to match the model. Call after every model update.
    func sync() {
        if model.content == .hidden {
            collapse()
            guard panel.isVisible, orderOutTimer == nil else { return }
            orderOutTimer = .scheduledTimer(withTimeInterval: Delay.orderOut, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.orderOut() }
            }
        } else {
            orderOutTimer?.invalidate()
            orderOutTimer = nil
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
    }

    private func orderOut() {
        orderOutTimer = nil
        if model.content == .hidden { panel.orderOut(nil) }
    }

    private func updateScreen() {
        let screen = NotchScreen.current()
        if let screen {
            notch = screen.notch
            if presentation.notch != notch.size { presentation.notch = notch.size }
            let size = IslandView.windowSize
            panel.setFrame(NSRect(x: notch.midX - size.width / 2, y: notch.maxY - size.height,
                                  width: size.width, height: size.height), display: true)
        }
        model.isBlocked = screen?.isFullScreen ?? true
        // Full screen has its own content, so leave at once instead of animating over it.
        if model.isBlocked {
            collapse()
            panel.orderOut(nil)
        }
        sync()
    }

    // MARK: Hover

    private func pointerMoved() {
        guard !presentation.isExpanded, model.content != .hidden else { return }
        guard isOverNotch else {
            expandTimer?.invalidate()
            expandTimer = nil
            return
        }
        guard expandTimer == nil else { return }
        expandTimer = .scheduledTimer(withTimeInterval: Delay.expand, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.expandIfStillHovering() }
        }
    }

    private func expandIfStillHovering() {
        expandTimer = nil
        guard isOverNotch, model.content != .hidden else { return }
        presentation.isExpanded = true
        leftAt = nil
        trackPointer()
        trackingTimer = .scheduledTimer(withTimeInterval: Delay.tracking, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackPointer() }
        }
    }

    /// The window is wider than the island, so it takes the mouse only while the pointer is on the black shape.
    private func trackPointer() {
        let size = IslandView.size(model: model, presentation: presentation)
        let island = NSRect(x: notch.midX - size.width / 2, y: notch.maxY - size.height, width: size.width, height: size.height + 1)
        let isInside = island.contains(NSEvent.mouseLocation)
        panel.ignoresMouseEvents = !isInside
        if isInside {
            leftAt = nil
        } else if let leftAt {
            if Date().timeIntervalSince(leftAt) >= Delay.collapse { collapse() }
        } else {
            leftAt = Date()
        }
    }

    private func collapse() {
        trackingTimer?.invalidate()
        trackingTimer = nil
        expandTimer?.invalidate()
        expandTimer = nil
        panel.ignoresMouseEvents = true
        if presentation.isExpanded { presentation.isExpanded = false }
    }

    /// Includes the row of points at the very top edge, where the pointer stops when pushed upwards.
    private var isOverNotch: Bool {
        NSRect(x: notch.minX, y: notch.minY, width: notch.width, height: notch.height + 1).contains(NSEvent.mouseLocation)
    }
}

private final class IslandPanel: NSPanel {
    init(content: some View) {
        super.init(contentRect: NSRect(origin: .zero, size: IslandView.windowSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        contentView = FirstClickHostingView(rootView: content)
    }

    override var canBecomeKey: Bool { false }

    /// AppKit would otherwise push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        // The notch counts as unsafe area, and the island is meant to cover it.
        safeAreaRegions = []
        sizingOptions = []
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
