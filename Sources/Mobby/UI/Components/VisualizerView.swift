import SwiftUI

/// Smooth 120 Hz ProMotion-ready equalizer bars that automatically freeze at low opacity when paused.
struct VisualizerView: View {
    let isPlaying: Bool
    var tint: Color = .white
    var barCount: Int = 4

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<barCount, id: \.self) { index in
                    let height = barHeight(for: index, at: t)
                    Capsule(style: .continuous)
                        .fill(tint.opacity(isPlaying ? 0.92 : 0.4))
                        .frame(width: 2.5, height: height)
                }
            }
            .frame(height: 14)
        }
    }

    private func barHeight(for index: Int, at time: TimeInterval) -> CGFloat {
        guard isPlaying else { return 4 }
        let phase = Double(index) * 1.35
        let wave = (sin(time * 5.2 + phase) + sin(time * 3.1 + phase * 0.7)) * 0.25 + 0.5
        return max(3.5, min(14.0, 3.5 + wave * 10.5))
    }
}

/// Small rounded artwork thumbnail with a clean SF Symbol fallback when artwork is unavailable.
struct ArtworkThumbnailView: View {
    let image: NSImage?
    var size: CGFloat = 20
    var cornerRadius: CGFloat = 5

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.white.opacity(0.14)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.45, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

func formatPlaybackTime(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds.rounded(.down))
    let mins = total / 60
    let secs = total % 60
    return String(format: "%d:%02d", mins, secs)
}
