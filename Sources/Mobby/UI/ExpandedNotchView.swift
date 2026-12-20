import MobbyCore
import SwiftUI

struct ExpandedNotchView: View {
    @Environment(AppState.self) private var appState
    let topSafePadding: CGFloat
    @State private var isScrubbing = false
    @State private var scrubValue: TimeInterval = 0

    var body: some View {
        VStack(spacing: 12) {
            Spacer().frame(height: max(8, topSafePadding))

            headerRow

            if appState.showLyricsInExpanded {
                SyncedLyricsView(compact: false)
                    .frame(height: 126)
            } else {
                trackInfoRow
            }

            seekBar

            controlsRow
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            // Multi-player switcher
            Menu {
                Button("Automatic") { appState.selectPlayer(nil) }
                Divider()
                ForEach(appState.availablePlayers) { player in
                    Button {
                        appState.selectPlayer(player)
                    } label: {
                        HStack {
                            Text(player.displayName)
                            if appState.selectedPlayer == player {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "hifispeaker.fill")
                        .font(.system(size: 10))
                    Text(appState.currentSnapshot?.source.displayName ?? "No Player")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.12)))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Spacer()

            // Lyrics toggle
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    appState.showLyricsInExpanded.toggle()
                }
            } label: {
                Image(systemName: appState.showLyricsInExpanded ? "quote.bubble.fill" : "quote.bubble")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(appState.showLyricsInExpanded ? .white : .white.opacity(0.7))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.white.opacity(appState.showLyricsInExpanded ? 0.22 : 0.08)))
            }
            .buttonStyle(.plain)
            .help("Toggle Synced Lyrics")

            // Lock Screen widget toggle
            Button {
                appState.isLockScreenWidgetEnabled.toggle()
            } label: {
                Image(systemName: appState.isLockScreenWidgetEnabled ? "lock.fill" : "lock.slash")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(appState.isLockScreenWidgetEnabled ? .white : .white.opacity(0.55))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.white.opacity(appState.isLockScreenWidgetEnabled ? 0.22 : 0.08)))
            }
            .buttonStyle(.plain)
            .disabled(!appState.lockScreenSupported)
            .help(appState.lockScreenSupported ? "Toggle Lock Screen Widget" : "SkyLight unavailable on this macOS")

            Button {
                appState.collapse()
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
        }
    }

    private var trackInfoRow: some View {
        HStack(spacing: 14) {
            ArtworkThumbnailView(image: appState.activeArtwork, size: 78, cornerRadius: 12)
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)

            VStack(alignment: .leading, spacing: 4) {
                Text(appState.currentTrack?.title ?? "Nothing Playing")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                Text(appState.currentTrack?.artist ?? "Open Spotify or Apple Music")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)

                if let album = appState.currentTrack?.album, !album.isEmpty {
                    Text(album)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.48))
                        .lineLimit(1)
                }

                if let lines = appState.lyricsResult?.syncedLines,
                   let idx = appState.activeLyricLineIndex,
                   idx < lines.count,
                   !lines[idx].text.isEmpty {
                    Text(lines[idx].text)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 0)
        }
        .frame(height: 126)
    }

    private var seekBar: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !appState.isPlaying || isScrubbing)) { _ in
            let duration = max(1, appState.currentTrack?.duration ?? 0)
            let position = isScrubbing ? scrubValue : appState.clock.currentPosition()

            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { min(duration, max(0, position)) },
                        set: { newVal in
                            scrubValue = newVal
                            isScrubbing = true
                        }
                    ),
                    in: 0...duration,
                    onEditingChanged: { editing in
                        if !editing {
                            appState.seek(to: scrubValue)
                            isScrubbing = false
                        }
                    }
                )
                .tint(.white)
                .disabled(!appState.hasActiveMedia || (appState.currentTrack?.duration ?? 0) <= 0)

                HStack {
                    Text(formatPlaybackTime(position))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.58))
                    Spacer()
                    Text(formatPlaybackTime(appState.currentTrack?.duration ?? 0))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.58))
                }
            }
        }
    }

    private var controlsRow: some View {
        HStack(spacing: 28) {
            Button {
                appState.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(appState.hasActiveMedia ? 0.92 : 0.35))
            }
            .buttonStyle(.plain)
            .disabled(!appState.hasActiveMedia)

            Button {
                appState.togglePlayPause()
            } label: {
                Image(systemName: appState.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.white.opacity(appState.hasActiveMedia ? 1.0 : 0.4))
            }
            .buttonStyle(.plain)
            .disabled(!appState.hasActiveMedia)

            Button {
                appState.nextTrack()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(appState.hasActiveMedia ? 0.92 : 0.35))
            }
            .buttonStyle(.plain)
            .disabled(!appState.hasActiveMedia)
        }
    }
}
