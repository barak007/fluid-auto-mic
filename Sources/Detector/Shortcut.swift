import AppKit

public enum Shortcut {
    public static let bundleID = "com.FluidApp.app"
    public static let key: CGKeyCode = 105
    public static let flags = CGEventFlags.maskSecondaryFn

    public static var running: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    public static func event(down: Bool) -> CGEvent? {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)
        event?.flags = flags
        return event
    }

    public static func tap(_ down: CGEvent, _ up: CGEvent) {
        down.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.1)
        up.post(tap: .cghidEventTap)
    }
}
