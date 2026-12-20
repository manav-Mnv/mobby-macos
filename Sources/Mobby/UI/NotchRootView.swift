import AppKit
import MobbyCore
import SwiftUI

struct NotchRootView: View {
    @Environment(AppState.self) private var appState
    let displayID: String

    private var layout: NotchLayout {
        guard let screen = NSScreen.screens.first(where: { DisplayGeometryProvider.stableDisplayID(for: $0) == displayID })
            ?? NSScreen.main
            ?? NSScreen.screens.first else {
            let fallback = ScreenMetrics(
                screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
                visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 876),
                safeAreaTopInset: 0
            )
            return NotchLayout.compute(for: fallback, hasActiveMedia: appState.hasActiveMedia)
        }
        let metrics = DisplayGeometryProvider.metrics(for: screen)
        return NotchLayout.compute(for: metrics, hasActiveMedia: appState.hasActiveMedia)
    }

    private var isExpandedHere: Bool {
        appState.isExpanded && appState.expandedDisplayID == displayID
    }

    var body: some View {
        let currentLayout = layout
        let isPhysicalNotch: Bool = {
            if case .physicalNotch = currentLayout.style { return true }
            return false
        }()
        let notchHeight: CGFloat = {
            if case .physicalNotch(_, let h) = currentLayout.style { return h }
            return 0
        }()

        let shape = containerShape(isPhysicalNotch: isPhysicalNotch)

        MobbyGlassContainer(spacing: 10) {
            ZStack {
                if isPhysicalNotch {
                    Color.black
                }

                if isExpandedHere {
                    ExpandedNotchView(topSafePadding: isPhysicalNotch ? notchHeight : 8)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                } else {
                    CompactNotchView(style: currentLayout.style)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            appState.toggleExpanded(on: displayID)
                        }
                        .transition(.opacity)
                }
            }
            .mobbyGlassSurface(
                in: shape,
                useDarkFrostedFallback: isPhysicalNotch ? false : appState.useDarkFrostedFallback
            )
            .clipShape(shape)
        }
        .shadow(color: .black.opacity(isExpandedHere ? 0.35 : (isPhysicalNotch ? 0.0 : 0.28)), radius: 14, y: 6)
        .mobbySpring(value: isExpandedHere)
    }

    private func containerShape(isPhysicalNotch: Bool) -> UnevenRoundedRectangle {
        let radii = MobbyDesignTokens.default.cornerRadii
        if isPhysicalNotch {
            return UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: isExpandedHere ? radii.notchExpandedBottom : radii.notchCompactBottom,
                bottomTrailingRadius: isExpandedHere ? radii.notchExpandedBottom : radii.notchCompactBottom,
                topTrailingRadius: 0,
                style: .continuous
            )
        }
        let r = isExpandedHere ? radii.capsuleExpanded : radii.capsuleCompact
        return UnevenRoundedRectangle(
            topLeadingRadius: r,
            bottomLeadingRadius: r,
            bottomTrailingRadius: r,
            topTrailingRadius: r,
            style: .continuous
        )
    }
}
