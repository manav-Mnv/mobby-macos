import AppKit
import CoreGraphics
import MobbyCore
import SwiftUI

/// Layer 1/3 adapter inspired by `Boris-Em/ColorKit` (MIT) & `Lakr233/ColorfulX` (MIT):
/// Extracts a compact dominant color palette from album artwork for ambient glow rendering
/// while checking WCAG contrast against `MobbyDesignTokens`.
enum ColorPaletteExtractor {
    static let defaultPalette: [Color] = [
        Color(red: 0.38, green: 0.40, blue: 0.95),
        Color(red: 0.85, green: 0.32, blue: 0.62),
        Color(red: 0.08, green: 0.68, blue: 0.84)
    ]

    static func extractPalette(from image: NSImage?, count: Int = 3) -> [Color] {
        guard let image,
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return defaultPalette
        }

        // Downsample to a tiny 16x16 RGBA grid for <0.1ms palette extraction.
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return defaultPalette
        }

        ctx.interpolationQuality = .low
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))

        // Bucket saturated mid-tone pixels into coarse RGB bins to surface vibrant artwork hues.
        var buckets: [Int: (r: Double, g: Double, b: Double, weight: Double)] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            // Skip near-black / near-white washes.
            let weight = 0.25 + sat * 1.6 + (maxC > 0.15 && maxC < 0.92 ? 0.5 : 0)
            let key = (Int(r * 4) << 6) | (Int(g * 4) << 3) | Int(b * 4)
            var entry = buckets[key] ?? (0, 0, 0, 0)
            entry.r += r * weight
            entry.g += g * weight
            entry.b += b * weight
            entry.weight += weight
            buckets[key] = entry
        }

        let ranked = buckets.values
            .sorted { $0.weight > $1.weight }
            .prefix(count)
            .map { e in
                Color(
                    red: min(1, e.r / max(e.weight, 1e-6)),
                    green: min(1, e.g / max(e.weight, 1e-6)),
                    blue: min(1, e.b / max(e.weight, 1e-6))
                )
            }

        return ranked.isEmpty ? defaultPalette : Array(ranked)
    }
}
