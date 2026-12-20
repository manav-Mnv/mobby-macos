import AppKit
import MobbyCore
import SwiftUI

@main
struct MobbyApp: App {
    @NSApplicationDelegateAdaptor(MobbyAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MobbyMenuContent(appState: appDelegate.appState)
        } label: {
            Image(systemName: appDelegate.appState.isPlaying ? "waveform" : "music.note")
                .accessibilityLabel("Mobby")
        }

        Settings {
            SettingsView(appState: appDelegate.appState)
        }
    }
}

@MainActor
final class MobbyAppDelegate: NSObject, NSApplicationDelegate {
    let appState = AppState()
    private lazy var notchController = NotchWindowController(appState: appState)
    private lazy var lockScreenController = LockScreenController(appState: appState)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        appState.lockScreenSupported = lockScreenController.isSupported
        appState.lockScreenUnavailableReason = lockScreenController.unavailableReason

        appState.onExpandStateChanged = { [weak self] in
            self?.notchController.updateFrames(animated: true)
        }
        appState.onLockScreenToggle = { [weak self] enabled in
            self?.lockScreenController.handlePreferenceChanged(enabled: enabled)
        }

        appState.start()
        notchController.start()
        lockScreenController.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        lockScreenController.stop()
        notchController.stop()
        appState.stop()
    }
}

private struct MobbyMenuContent: View {
    @Bindable var appState: AppState

    var body: some View {
        if let track = appState.currentTrack {
            Text("\(track.title) — \(track.artist)")
                .font(.headline)
            Divider()
            Button(appState.isPlaying ? "Pause" : "Play") {
                appState.togglePlayPause()
            }
            Button("Next Track") {
                appState.nextTrack()
            }
            Button("Previous Track") {
                appState.previousTrack()
            }
            Divider()
        } else {
            Text("Nothing Playing")
                .foregroundStyle(.secondary)
            Divider()
        }

        Text("Engine: \(appState.activeBackendKind.rawValue)")
            .font(.caption)
            .foregroundStyle(.secondary)

        Toggle("Lock Screen Music Widget", isOn: $appState.isLockScreenWidgetEnabled)
            .disabled(!appState.lockScreenSupported)

        if !appState.lockScreenSupported, let reason = appState.lockScreenUnavailableReason {
            Text("Lock Screen unavailable: \(reason)")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }

        Toggle("Dark Frosted Backdrop Fallback", isOn: $appState.useDarkFrostedFallback)

        Divider()

        Button("Refresh Lyrics") {
            appState.refreshLyrics()
        }
        .disabled(!appState.hasActiveMedia)

        SettingsLink {
            Text("Settings…")
        }
        .keyboardShortcut(",")

        Divider()

        Button("Quit Mobby") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
