import MobbyCore
import SwiftUI

/// Translucent grouped settings window inspired by `MrKai77/Luminare` (BSD-3-Clause),
/// built exclusively with native macOS controls, SF Symbols, SF Pro, and SF Mono.
struct SettingsView: View {
    @Bindable var appState: AppState
    private let radii = MobbyDesignTokens.default.cornerRadii

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sectionCard(title: "Playback & Media", icon: "waveform") {
                    HStack {
                        Text("Active Engine")
                        Spacer()
                        Text(appState.activeBackendKind.rawValue)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Divider()
                    Toggle("Show Live Lyric in Compact Pill", isOn: $appState.showLiveLyricInPill)
                    Divider()
                    Toggle("Use Audio Spectrum Tap (Opt-In)", isOn: .constant(false))
                        .disabled(true)
                    Text("Live Core Audio Process Tap stays opt-in so Mobby launches with zero permission prompts.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                sectionCard(title: "Lock Screen & Appearance", icon: "lock.display") {
                    Toggle("Lock Screen Music + Lyrics Widget", isOn: $appState.isLockScreenWidgetEnabled)
                        .disabled(!appState.lockScreenSupported)
                    if !appState.lockScreenSupported, let reason = appState.lockScreenUnavailableReason {
                        Text(reason)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Divider()
                    Toggle("Dark Frosted Backdrop Fallback", isOn: $appState.useDarkFrostedFallback)
                    Text("Recommended over macOS 26 Live Wallpapers if Glass backdrop refreshes lag.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                sectionCard(title: "Synced Lyrics (LRCLIB)", icon: "quote.bubble") {
                    HStack {
                        Text("Current Sync Offset")
                        Spacer()
                        Text(String(format: "%+.1fs", appState.lyricsOffset))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 8) {
                        Button("−0.1s") { appState.nudgeLyricsOffset(by: -0.1) }
                        Button("Reset") { appState.resetLyricsOffset() }
                        Button("+0.1s") { appState.nudgeLyricsOffset(by: 0.1) }
                        Spacer()
                        Button("Refresh Lyrics") { appState.refreshLyrics() }
                            .disabled(!appState.hasActiveMedia)
                    }
                }

                sectionCard(title: "Privacy & Architecture", icon: "checkmark.shield") {
                    Text("GPL-3.0 open-source. Zero telemetry, zero accounts, zero Spotify cookie scraping. Only outbound requests go to LRCLIB and artwork URLs from your active player.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Text("State Machine")
                        Spacer()
                        Text(appState.islandState.rawValue)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Design Tokens")
                        Spacer()
                        Text("v\(MobbyDesignTokens.default.version)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(18)
        }
        .frame(width: 460, height: 480)
        .background(.ultraThinMaterial)
    }

    private func sectionCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 8) {
                content()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: radii.settingsCard, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: radii.settingsCard, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
                    )
            )
        }
    }
}
