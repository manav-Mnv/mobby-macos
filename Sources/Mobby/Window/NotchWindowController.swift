import AppKit
import MobbyCore
import SwiftUI

/// Manages one isolated `NotchPanel` per active display (matching macOS 26 multi-monitor
/// hardening) and recovers cleanly from sleep/wake, display hot-plug, and fullscreen Space
/// transitions (preventing Boring Notch Issue #336 disappearances).
@MainActor
final class NotchWindowController {
    private let appState: AppState
    private var panels: [String: NotchPanel] = [:]
    private var observers: [NSObjectProtocol] = []
    private var isVisible = false

    init(appState: AppState) {
        self.appState = appState
    }

    func start() {
        isVisible = true
        reconcileScreens(forceReorder: true)
        installSystemObservers()
    }

    func stop() {
        isVisible = false
        removeSystemObservers()
        for (_, panel) in panels {
            panel.orderOut(nil)
            panel.close()
        }
        panels.removeAll()
    }

    func updateFrames(animated: Bool = true) {
        guard isVisible else { return }
        for screen in NSScreen.screens {
            let id = DisplayGeometryProvider.stableDisplayID(for: screen)
            guard let panel = panels[id] else { continue }
            let metrics = DisplayGeometryProvider.metrics(for: screen)
            let layout = NotchLayout.compute(
                for: metrics,
                hasActiveMedia: appState.hasActiveMedia
            )
            let isExpanded = appState.isExpanded && appState.expandedDisplayID == id
            let targetFrame = layout.panelFrame(expanded: isExpanded)
            if animated {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.28
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    panel.animator().setFrame(targetFrame, display: true)
                }
            } else {
                panel.setFrame(targetFrame, display: true)
            }
        }
    }

    // MARK: - Reconciliation & Recovery

    func reconcileScreens(forceReorder: Bool = false) {
        guard isVisible else { return }
        let screens = NSScreen.screens
        var activeIDs: Set<String> = []

        for screen in screens {
            let id = DisplayGeometryProvider.stableDisplayID(for: screen)
            activeIDs.insert(id)
            let metrics = DisplayGeometryProvider.metrics(for: screen)
            let layout = NotchLayout.compute(
                for: metrics,
                hasActiveMedia: appState.hasActiveMedia
            )
            let isExpanded = appState.isExpanded && appState.expandedDisplayID == id
            let frame = layout.panelFrame(expanded: isExpanded)

            if let existing = panels[id] {
                existing.setFrame(frame, display: true)
                if forceReorder || !existing.isVisible {
                    existing.level = .mainMenu
                    existing.orderFrontRegardless()
                    existing.contentView?.needsDisplay = true
                }
            } else {
                let panel = makePanel(for: id, frame: frame)
                panels[id] = panel
                panel.orderFrontRegardless()
            }
        }

        // Remove stale panels for disconnected displays.
        for (id, panel) in panels where !activeIDs.contains(id) {
            panel.orderOut(nil)
            panel.close()
            panels.removeValue(forKey: id)
        }
    }

    private func makePanel(for displayID: String, frame: NSRect) -> NotchPanel {
        let panel = NotchPanel(contentRect: frame, isLockScreenPanel: false)
        let rootView = NotchRootView(displayID: displayID)
            .environment(appState)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView
        return panel
    }

    // MARK: - System Observers (Boring Notch #336 & Multi-Monitor Wake Safety)

    private func installSystemObservers() {
        removeSystemObservers()
        let wsCenter = NSWorkspace.shared.notificationCenter
        let appCenter = NotificationCenter.default

        observers.append(
            appCenter.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.reconcileScreens(forceReorder: true)
                }
            }
        )

        observers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.schedulePostWakeRecovery()
            }
        )

        observers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.screensDidWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.schedulePostWakeRecovery()
            }
        )

        observers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.reconcileScreens(forceReorder: true)
                }
            }
        )
    }

    /// Re-verifies frames and z-order across two short delays after wake so late HDMI/external
    /// display settlements on macOS 15/26 never leave the notch off-screen or hidden.
    private func schedulePostWakeRecovery() {
        Task { @MainActor [weak self] in
            self?.appState.reanchorClockOnWake()
            self?.reconcileScreens(forceReorder: true)
            try? await Task.sleep(nanoseconds: 450_000_000)
            self?.reconcileScreens(forceReorder: true)
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            self?.reconcileScreens(forceReorder: true)
        }
    }

    private func removeSystemObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let appCenter = NotificationCenter.default
        for token in observers {
            wsCenter.removeObserver(token)
            appCenter.removeObserver(token)
        }
        observers.removeAll()
    }
}
