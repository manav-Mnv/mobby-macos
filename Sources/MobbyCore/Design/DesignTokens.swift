import Foundation

/// Shared design tokens mirroring `DesignSystem/tokens.json` (Middle Layer — Mobby Core).
/// Used consistently across the adaptive notch, live lyric pill, expanded player,
/// Lock Screen widget, and Luminare-inspired settings panel.
public struct MobbyDesignTokens: Codable, Equatable, Sendable {
    public struct Spacing: Codable, Equatable, Sendable {
        public let xs: Double
        public let sm: Double
        public let md: Double
        public let lg: Double
        public let xl: Double
    }

    public struct CornerRadii: Codable, Equatable, Sendable {
        public let notchCompactBottom: Double
        public let notchExpandedBottom: Double
        public let capsuleCompact: Double
        public let capsuleExpanded: Double
        public let lockScreenCard: Double
        public let artworkSmall: Double
        public let artworkMedium: Double
        public let settingsCard: Double
    }

    public struct Dimensions: Codable, Equatable, Sendable {
        public let compactWingWidth: Double
        public let capsuleCompactWidth: Double
        public let capsuleCompactHeight: Double
        public let liveLyricPillWidth: Double
        public let expandedWidth: Double
        public let expandedHeight: Double
        public let lockScreenWidth: Double
        public let lockScreenHeight: Double
    }

    public struct Motion: Codable, Equatable, Sendable {
        public let springResponse: Double
        /// 0.80 damping inspired by `jackson-storm/DynamicNotch` (GPL-3.0).
        public let springDamping: Double
        public let springStiffness: Double
        /// 1.07 subtle hover lift inspired by `jackson-storm/DynamicNotch` (GPL-3.0).
        public let hoverScale: Double
        public let metaballBlendRadius: Double
        public let lyricTransitionDuration: Double
    }

    public struct Contrast: Codable, Equatable, Sendable {
        public let minTextRatio: Double
        public let minLargeTextRatio: Double
        public let activeLyricOpacity: Double
        public let inactiveLyricOpacity: Double
        public let secondaryTextOpacity: Double
        public let tertiaryTextOpacity: Double
    }

    public struct Typography: Codable, Equatable, Sendable {
        public let lockClockDesign: String
        public let timestampDesign: String
        public let bodyFontFamily: String
        public let monoFontFamily: String
    }

    public let version: String
    public let spacing: Spacing
    public let cornerRadii: CornerRadii
    public let dimensions: Dimensions
    public let motion: Motion
    public let contrast: Contrast
    public let typography: Typography

    /// Canonical compiled-in defaults matching `DesignSystem/tokens.json`.
    public static let `default` = MobbyDesignTokens(
        version: "1.0.0",
        spacing: .init(xs: 4, sm: 8, md: 12, lg: 18, xl: 24),
        cornerRadii: .init(
            notchCompactBottom: 13,
            notchExpandedBottom: 22,
            capsuleCompact: 18,
            capsuleExpanded: 24,
            lockScreenCard: 26,
            artworkSmall: 5,
            artworkMedium: 12,
            settingsCard: 14
        ),
        dimensions: .init(
            compactWingWidth: 56,
            capsuleCompactWidth: 260,
            capsuleCompactHeight: 34,
            liveLyricPillWidth: 340,
            expandedWidth: 420,
            expandedHeight: 292,
            lockScreenWidth: 460,
            lockScreenHeight: 296
        ),
        motion: .init(
            springResponse: 0.32,
            springDamping: 0.80,
            springStiffness: 320.0,
            hoverScale: 1.07,
            metaballBlendRadius: 12.0,
            lyricTransitionDuration: 0.22
        ),
        contrast: .init(
            minTextRatio: 4.5,
            minLargeTextRatio: 3.0,
            activeLyricOpacity: 1.0,
            inactiveLyricOpacity: 0.45,
            secondaryTextOpacity: 0.72,
            tertiaryTextOpacity: 0.50
        ),
        typography: .init(
            lockClockDesign: "rounded",
            timestampDesign: "monospaced",
            bodyFontFamily: "SF Pro",
            monoFontFamily: "SF Mono"
        )
    )

    public static func load(from url: URL) throws -> MobbyDesignTokens {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(MobbyDesignTokens.self, from: data)
    }

    /// Computes WCAG 2.1 relative luminance for sRGB channels in `0...1`.
    public static func relativeLuminance(r: Double, g: Double, b: Double) -> Double {
        func linearize(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    /// Computes WCAG 2.1 contrast ratio between two sRGB colors (range `1.0...21.0`).
    public static func contrastRatio(
        fg: (r: Double, g: Double, b: Double),
        bg: (r: Double, g: Double, b: Double)
    ) -> Double {
        let l1 = relativeLuminance(r: fg.r, g: fg.g, b: fg.b)
        let l2 = relativeLuminance(r: bg.r, g: bg.g, b: bg.b)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }
}
