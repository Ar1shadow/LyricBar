import AppKit

/// Private WindowServer calls. No public API reports whether another app is in full screen:
/// `currentSystemPresentationOptions` and window collection behaviours were both tried and failed.
@_silgen_name("CGSMainConnectionID") private func CGSMainConnectionID() -> Int32
@_silgen_name("CGSCopyManagedDisplaySpaces") private func CGSCopyManagedDisplaySpaces(_ connection: Int32) -> CFArray?

struct NotchScreen {
    /// The notch in global coordinates.
    let notch: NSRect
    let isFullScreen: Bool

    @MainActor static func current() -> NotchScreen? {
        for screen in NSScreen.screens {
            guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { continue }
            let height = screen.safeAreaInsets.top
            let notch = NSRect(x: left.maxX, y: screen.frame.maxY - height, width: right.minX - left.maxX, height: height)
            return NotchScreen(notch: notch, isFullScreen: isFullScreen(screen))
        }
        return nil
    }

    private static func isFullScreen(_ screen: NSScreen) -> Bool {
        let fullScreenSpace = 4
        let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? []
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        let uuid = CGDisplayCreateUUIDFromDisplayID(number).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
        // With "Displays have separate Spaces" off there is a single entry named "Main".
        let display = displays.first { $0["Display Identifier"] as? String == uuid } ?? displays.first
        let space = display?["Current Space"] as? [String: Any]
        return space?["type"] as? Int == fullScreenSpace
    }
}
