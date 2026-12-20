import SwiftUI

/// Progressive masked top/bottom edge fade inspired by `twostraws/Inferno` (`Variablur`, MIT)
/// so scrolling synced lyrics dissolve smoothly into glass surfaces.
struct ProgressiveLyricEdgeFade: ViewModifier {
    var topFraction: CGFloat = 0.18
    var bottomFraction: CGFloat = 0.20

    func body(content: Content) -> some View {
        content
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: topFraction),
                        .init(color: .black, location: 1.0 - bottomFraction),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
    }
}

extension View {
    func progressiveLyricEdgeFade(top: CGFloat = 0.18, bottom: CGFloat = 0.20) -> some View {
        modifier(ProgressiveLyricEdgeFade(topFraction: top, bottomFraction: bottom))
    }
}
