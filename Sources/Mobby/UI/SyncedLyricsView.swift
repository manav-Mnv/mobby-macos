import MobbyCore
import SwiftUI

struct SyncedLyricsView: View {
    @Environment(AppState.self) private var appState
    var compact: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !compact {
                offsetBar
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if appState.isLoadingLyrics {
            VStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white.opacity(0.8))
                Text("Finding synced lyrics…")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.65))
            }
        } else if let result = appState.lyricsResult {
            if result.isInstrumental {
                Label("Instrumental track", systemImage: "music.quarternote.3")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
            } else if result.hasSyncedLyrics {
                syncedScrollView(lines: result.syncedLines)
            } else if let plain = result.plainLyrics, result.hasPlainLyrics {
                ScrollView {
                    Text(plain)
                        .font(.system(size: compact ? 12 : 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
            } else {
                Text("No lyrics found for this track.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.55))
            }
        } else {
            Text("Play a track to see synced lyrics.")
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.55))
        }
    }

    private func syncedScrollView(lines: [LyricLine]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: compact ? .center : .leading, spacing: compact ? 6 : 8) {
                    ForEach(lines) { line in
                        let isActive = (line.index == appState.activeLyricLineIndex)
                        Button {
                            appState.seek(to: line.timestamp)
                        } label: {
                            lyricLineLabel(line: line, isActive: isActive)
                                .multilineTextAlignment(compact ? .center : .leading)
                                .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
                                .padding(.vertical, 1)
                        }
                        .buttonStyle(.plain)
                        .id(line.index)
                        .animation(.easeOut(duration: 0.2), value: isActive)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 14)
            }
            .progressiveLyricEdgeFade(top: 0.18, bottom: 0.20)
            .onChange(of: appState.activeLyricLineIndex) { _, newIndex in
                guard let newIndex else { return }
                withAnimation(.spring(response: 0.32, dampingFraction: MobbyDesignTokens.default.motion.springDamping)) {
                    proxy.scrollTo(newIndex, anchor: .center)
                }
            }
        }
    }

    @ViewBuilder
    private func lyricLineLabel(line: LyricLine, isActive: Bool) -> some View {
        if isActive, line.hasWordTimings {
            let pos = appState.clock.lyricPosition()
            let hasSustainedActive = line.words.contains { $0.isSustainedNote && pos >= $0.startTime && pos <= ($0.endTime ?? .infinity) }
            let composed: Text = line.words.reduce(Text("")) { acc, word in
                let reached = pos >= word.startTime
                let piece = Text(word.text)
                    .foregroundColor(reached ? .white : .white.opacity(0.42))
                    .fontWeight(reached ? .bold : .medium)
                return acc + piece
            }
            composed
                .font(.system(size: compact ? 14 : 15))
                .shadow(color: hasSustainedActive ? .white.opacity(0.45) : .clear, radius: hasSustainedActive ? 8 : 0)
        } else {
            Text(line.text.isEmpty ? "♪" : line.text)
                .font(.system(size: isActive ? (compact ? 14 : 15) : (compact ? 12 : 12.5), weight: isActive ? .bold : .medium))
                .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.45))
        }
    }

    private var offsetBar: some View {
        HStack(spacing: 8) {
            Text("Sync")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
            Button("−0.1s") { appState.nudgeLyricsOffset(by: -0.1) }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            Button(String(format: "%+.1fs", appState.lyricsOffset)) {
                appState.resetLyricsOffset()
            }
            .buttonStyle(.plain)
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(.white.opacity(0.7))
            Button("+0.1s") { appState.nudgeLyricsOffset(by: 0.1) }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            Spacer()
            if let source = appState.lyricsResult?.source {
                Text(source.rawValue)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.42))
            }
        }
        .padding(.horizontal, 8)
    }
}
