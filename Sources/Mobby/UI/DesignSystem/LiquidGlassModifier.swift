import MobbyCore
import SwiftUI

/// Layer 3 (Top) Apple-native surface modifier.
///
/// - On **macOS 26+ (compiled with Swift 6.2 / macOS 26 SDK)**: uses genuine native Liquid Glass
///   (`glassEffect(_:in:)`, `Glass.regular`, and `GlassEffectContainer`).
/// - On **macOS 14–15** (or Xcode 16.4 CI): falls back seamlessly to native `.ultraThinMaterial`
///   or an optional opaque dark frosted surface for Live Wallpaper stability (Atoll #261).
struct MobbyGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let useDarkFrostedFallback: Bool
    var tintOpacity: Double = 0.42

    func body(content: Content) -> some View {
        if useDarkFrostedFallback {
            content
                .background(shape.fill(Color.black.opacity(0.86)))
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26, *) {
                content
                    .glassEffect(Glass.regular, in: shape)
            } else {
                legacyMaterialSurface(content: content)
            }
            #else
            legacyMaterialSurface(content: content)
            #endif
        }
    }

    private func legacyMaterialSurface(content: Content) -> some View {
        content
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(shape.fill(Color.black.opacity(tintOpacity)))
            }
    }
}

/// Groups sibling Liquid Glass controls so macOS 26+ merges their specular/refraction contours
/// (while acting as a zero-overhead `Group` on macOS 14–15).
struct MobbyGlassContainer<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

extension View {
    func mobbyGlassSurface<S: InsettableShape>(
        in shape: S,
        useDarkFrostedFallback: Bool,
        tintOpacity: Double = 0.42
    ) -> some View {
        modifier(
            MobbyGlassSurfaceModifier(
                shape: shape,
                useDarkFrostedFallback: useDarkFrostedFallback,
                tintOpacity: tintOpacity
            )
        )
    }

    /// Unified 0.8-damping spring physics matching `DesignSystem/tokens.json`
    /// (adapted from `jackson-storm/DynamicNotch`, GPL-3.0).
    func mobbySpring<V: Equatable>(value: V) -> some View {
        let motion = MobbyDesignTokens.default.motion
        return animation(
            .spring(response: motion.springResponse, dampingFraction: motion.springDamping),
            value: value
        )
    }

    /// Subtle `1.07` hover lift for interactive media buttons.
    func mobbyHoverLift(isHovered: Bool) -> some View {
        let motion = MobbyDesignTokens.default.motion
        return scaleEffect(isHovered ? motion.hoverScale : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: motion.springDamping), value: isHovered)
    }
}
