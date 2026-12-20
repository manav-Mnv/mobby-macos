import MobbyCore
import SwiftUI

/// Interactive Lock Screen Music + Live Synced Lyrics card rendered inside the
/// elevated `SkyLight` Space. Uses strictly downsampled artwork and avoids keyboard focus.
struct LockScreenCardView: View {
    @Environment(AppState.self) private var appState
    @State private var hoverOffset: CGSize = .zero

    var body: some View {
        let cardShape = RoundedRectangle(
            cornerRadius: MobbyDesignTokens.default.cornerRadii.lockScreenCard,
            style: .continuous
        )

        ZStack {
            backdropLayer

            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    ArtworkThumbnailView(image: appState.activeArtwork, size: 64, cornerRadius: 12)
                        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(appState.currentTrack?.title ?? "Nothing Playing")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(appState.currentTrack?.artist ?? "")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                        if let source = appState.currentSnapshot?.source.displayName {
                            Text(source)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                    }

                    Spacer()

                    VisualizerView(isPlaying: appState.isPlaying, tint: .white, barCount: 4)
                }

                Divider().overlay(Color.white.opacity(0.14))

                SyncedLyricsView(compact: true)
                    .frame(height: 112)

                HStack(spacing: 32) {
                    Button {
                        appState.previousTrack()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .buttonStyle(.plain)

                    Button {
                        appState.togglePlayPause()
                    } label: {
                        Image(systemName: appState.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 38))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button {
                        appState.nextTrack()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .mobbyGlassSurface(in: cardShape, useDarkFrostedFallback: appState.useDarkFrostedFallback)
        .clipShape(cardShape)
        .overlay(
            cardShape
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.42), radius: 22, y: 10)
        .rotation3DEffect(.degrees(Double(hoverOffset.width) * 0.04), axis: (x: 0, y: 1, z: 0))
        .rotation3DEffect(.degrees(Double(-hoverOffset.height) * 0.04), axis: (x: 1, y: 0, z: 0))
        .onContinuousHover { phase in
            switch phase {
            case .active(let location):
                withAnimation(.easeOut(duration: 0.16)) {
                    hoverOffset = CGSize(width: location.x - 230, height: location.y - 145)
                }
            case .ended:
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    hoverOffset = .zero
                }
            }
        }
    }

    @ViewBuilder
    private var backdropLayer: some View {
        ZStack {
            AmbientMeshGlowView(
                colors: appState.artworkPalette,
                isPlaying: appState.isPlaying,
                opacity: appState.useDarkFrostedFallback ? 0.24 : 0.44
            )

            if let artwork = appState.activeArtwork {
                Image(nsImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 36)
                    .opacity(0.28)
                    .scaleEffect(1.18)
            }
        }
    }
}
