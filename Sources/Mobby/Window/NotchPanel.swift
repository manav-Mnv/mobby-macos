import AppKit

/// Non-activating, transparent, floating `NSPanel` used for both the adaptive notch
/// island and Lock Screen overlay cards. Never steals keyboard focus or activates the app.
final class NotchPanel: NSPanel {
    init(contentRect: NSRect, isLockScreenPanel: Bool = false) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        self.isFloatingPanel = true
        self.hidesOnDeactivate = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.isMovable = false
        self.isMovableByWindowBackground = false
        self.acceptsMouseMovedEvents = true
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.isReleasedWhenClosed = false
        self.animationBehavior = .none

        // Main menu level keeps notch crisp around camera cutout without blocking critical system alerts.
        self.level = isLockScreenPanel ? .screenSaver : .mainMenu
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
