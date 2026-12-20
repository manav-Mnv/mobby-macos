import AppKit
import MobbyCore

enum DisplayGeometryProvider {
    static func metrics(for screen: NSScreen) -> ScreenMetrics {
        let topInset: CGFloat
        let auxLeft: CGRect?
        let auxRight: CGRect?

        if #available(macOS 12.0, *) {
            topInset = screen.safeAreaInsets.top
            auxLeft = screen.auxiliaryTopLeftArea
            auxRight = screen.auxiliaryTopRightArea
        } else {
            topInset = 0
            auxLeft = nil
            auxRight = nil
        }

        return ScreenMetrics(
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            safeAreaTopInset: topInset,
            auxiliaryTopLeftArea: auxLeft,
            auxiliaryTopRightArea: auxRight
        )
    }

    static func primaryScreen() -> NSScreen? {
        if #available(macOS 12.0, *),
           let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notched
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    static func stableDisplayID(for screen: NSScreen) -> String {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return String(number.uint32Value)
        }
        return "\(Int(screen.frame.origin.x))x\(Int(screen.frame.origin.y))-\(Int(screen.frame.width))x\(Int(screen.frame.height))"
    }
}
