import MobbyCore
import SwiftUI

struct CompactNotchView: View {
    @Environment(AppState.self) private var appState
    let style: IslandStyle

    var body: some View {
        switch style {
        case .physicalNotch(let notchWidth, _):
            physicalNotchContent(notchWidth: notchWidth)
        case .floatingCapsule:
            floatingCapsuleContent
        }
    }

    private func physicalNotchContent(notchWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            if appState.hasActiveMedia {
                ArtworkThumbnailView(image: appState.activeArtwork, size: 20, cornerRadius: 5)
                    .frame(width: 56, alignment: .center)
            }

            Spacer(minLength: notchWidth)

            if appState.hasActiveMedia {
                VisualizerView(isPlaying: appState.isPlaying, tint: .white, barCount: 4)
                    .frame(width: 56, alignment: .center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var floatingCapsuleContent: some View {
        HStack(spacing: 8) {
            if let track = appState.currentTrack {
                ArtworkThumbnailView(image: appState.activeArtwork, size: 22, cornerRadius: 6)
                VStack(alignment: .leading, spacing: 0) {
                    Text(track.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.white.opacity(0.68))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                VisualizerView(isPlaying: appState.isPlaying, tint: .white, barCount: 3)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                Text("Mobby")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
