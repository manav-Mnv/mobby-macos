import SwiftUI

/// Animated multi-point ambient album-art glow inspired by `Lakr233/ColorfulX` (MIT)
/// & `Boris-Em/ColorKit` (MIT). Pauses animation when playback is paused to preserve idle CPU.
struct AmbientMeshGlowView: View {
    let colors: [Color]
    let isPlaying: Bool
    var opacity: Double = 0.42

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let c0 = colors.first ?? Color.indigo
            let c1 = colors.count > 1 ? colors[1] : Color.pink
            let c2 = colors.count > 2 ? colors[2] : Color.cyan

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                ZStack {
                    Circle()
                        .fill(c0)
                        .frame(width: w * 0.72, height: w * 0.72)
                        .position(
                            x: w * (0.28 + 0.12 * sin(t * 0.55)),
                            y: h * (0.32 + 0.10 * cos(t * 0.42))
                        )
                    Circle()
                        .fill(c1)
                        .frame(width: w * 0.68, height: w * 0.68)
                        .position(
                            x: w * (0.74 + 0.10 * cos(t * 0.48)),
                            y: h * (0.38 + 0.14 * sin(t * 0.37))
                        )
                    Circle()
                        .fill(c2)
                        .frame(width: w * 0.60, height: w * 0.60)
                        .position(
                            x: w * (0.50 + 0.14 * sin(t * 0.33 + 1.2)),
                            y: h * (0.82 + 0.08 * cos(t * 0.51))
                        )
                }
                .blur(radius: 42)
                .opacity(opacity)
            }
        }
        .allowsHitTesting(false)
    }
}
