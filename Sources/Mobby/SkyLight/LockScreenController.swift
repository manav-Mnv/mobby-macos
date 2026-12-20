import AppKit
import Foundation
import SwiftUI

/// Listens to macOS screen lock/unlock distributed notifications and mounts per-display
/// non-activating Music + Synced Lyrics cards above the Lock Screen via `SkyLightSpaceManager`.
@MainActor
final class LockScreenController {
    private let appState: AppState
    private let spaceManager: any LockScreenPresenter
    private var lockPanels: [String: NotchPanel] = [:]
    private var observers: [NSObjectProtocol] = []
    private var isScreenLocked = false

    var isSupported: Bool { spaceManager.isSupported }
    var unavailableReason: String? { spaceManager.unavailableReason }

    init(appState: AppState, spaceManager: (any LockScreenPresenter)? = nil) {
        self.appState = appState
        self.spaceManager = spaceManager ?? SkyLightSpaceManager()
    }

    func start() {
        guard observers.isEmpty else { return }
        let distCenter = DistributedNotificationCenter.default()
        let wsCenter = NSWorkspace.shared.notificationCenter
        let appCenter = NotificationCenter.default

        observers.append(
            distCenter.addObserver(
                forName: NSNotification.Name("com.apple.screenIsLocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenLocked()
                }
            }
        )

        observers.append(
            distCenter.addObserver(
                forName: NSNotification.Name("com.apple.screenIsUnlocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenUnlocked()
                }
            }
        )

        observers.append(
            appCenter.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshPanelsIfLocked()
                }
            }
        )

        observers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.screensDidWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshPanelsIfLocked()
                }
            }
        )
    }

    func stop() {
        teardownLockPanels()
        let distCenter = DistributedNotificationCenter.default()
        let wsCenter = NSWorkspace.shared.notificationCenter
        let appCenter = NotificationCenter.default
        for token in observers {
            distCenter.removeObserver(token)
            wsCenter.removeObserver(token)
            appCenter.removeObserver(token)
        }
        observers.removeAll()
    }

    func handlePreferenceChanged(enabled: Bool) {
        if !enabled {
            teardownLockPanels()
        } else if isScreenLocked {
            mountLockPanels()
        }
    }

    // MARK: - Private

    private func handleScreenLocked() {
        isScreenLocked = true
        appState.setLockState(true)
        guard appState.isLockScreenWidgetEnabled, spaceManager.isSupported else { return }
        mountLockPanels()
    }

    private func handleScreenUnlocked() {
        isScreenLocked = false
        appState.setLockState(false)
        teardownLockPanels()
    }

    private func refreshPanelsIfLocked() {
        guard isScreenLocked, appState.isLockScreenWidgetEnabled, spaceManager.isSupported else { return }
        mountLockPanels()
        spaceManager.refreshActiveSpace()
    }

    private func mountLockPanels() {
        teardownLockPanels()
        guard appState.hasActiveMedia else { return }

        var windowsToAttach: [NSWindow] = []
        for screen in NSScreen.screens {
            let id = DisplayGeometryProvider.stableDisplayID(for: screen)
            let frame = cardFrame(on: screen)
            let panel = NotchPanel(contentRect: frame, isLockScreenPanel: true)
            let view = LockScreenCardView()
                .environment(appState)
            let hosting = NSHostingView(rootView: view)
            hosting.wantsLayer = true
            hosting.layer?.backgroundColor = NSColor.clear.cgColor
            panel.contentView = hosting
            panel.orderFrontRegardless()
            lockPanels[id] = panel
            windowsToAttach.append(panel)
        }

        if !spaceManager.attachWindows(windowsToAttach) {
            // Gracefully roll back if SkyLight delegation fails at runtime.
            teardownLockPanels()
        }
    }

    private func teardownLockPanels() {
        spaceManager.detachAndDestroy()
        for (_, panel) in lockPanels {
            panel.orderOut(nil)
            panel.close()
        }
        lockPanels.removeAll()
    }

    private func cardFrame(on screen: NSScreen) -> NSRect {
        let width: CGFloat = min(460, screen.frame.width - 64)
        let height: CGFloat = 290
        let x = (screen.frame.midX - width / 2.0).rounded()
        // Position cleanly in the lower-middle third so Apple's clock & password prompt stay unobstructed.
        let y = (screen.frame.minY + max(110, screen.frame.height * 0.14)).rounded()
        return NSRect(x: x, y: y, width: width, height: height)
    }
}
