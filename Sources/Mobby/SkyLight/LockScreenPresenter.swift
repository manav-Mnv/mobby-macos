import AppKit

/// Clean presenter protocol isolating private `SkyLight` / `Lakr233/SkyLightWindow` (MIT)
/// Space elevation behind Mobby's own window presentation interface.
@MainActor
protocol LockScreenPresenter: AnyObject {
    var isSupported: Bool { get }
    var unavailableReason: String? { get }
    @discardableResult
    func attachWindows(_ windows: [NSWindow]) -> Bool
    func refreshActiveSpace()
    func detachAndDestroy()
}
