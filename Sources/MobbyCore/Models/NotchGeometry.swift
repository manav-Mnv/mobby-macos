import CoreGraphics
import Foundation

/// Pure AppKit-free screen metrics so notch layout math is unit-testable on any host.
public struct ScreenMetrics: Equatable, Sendable {
    public let screenFrame: CGRect
    public let visibleFrame: CGRect
    public let safeAreaTopInset: CGFloat
    public let auxiliaryTopLeftArea: CGRect?
    public let auxiliaryTopRightArea: CGRect?

    public init(
        screenFrame: CGRect,
        visibleFrame: CGRect,
        safeAreaTopInset: CGFloat,
        auxiliaryTopLeftArea: CGRect? = nil,
        auxiliaryTopRightArea: CGRect? = nil
    ) {
        self.screenFrame = screenFrame
        self.visibleFrame = visibleFrame
        self.safeAreaTopInset = max(0, safeAreaTopInset)
        self.auxiliaryTopLeftArea = auxiliaryTopLeftArea
        self.auxiliaryTopRightArea = auxiliaryTopRightArea
    }
}

public enum IslandStyle: Equatable, Sendable {
    /// Wraps around a physical MacBook camera notch flush to the top bezel.
    case physicalNotch(notchWidth: CGFloat, notchHeight: CGFloat)
    /// Detached floating capsule used on notchless Macs and external monitors.
    case floatingCapsule
}

public struct NotchLayout: Equatable, Sendable {
    public let style: IslandStyle
    /// Anchor X center in global AppKit screen coordinates.
    public let centerX: CGFloat
    /// Top Y edge in global AppKit screen coordinates (origin bottom-left).
    public let topY: CGFloat
    public let compactSize: CGSize
    public let expandedSize: CGSize
    /// Extra top margin from the physical top edge (0 for physical notch, >0 for floating capsule).
    public let topMargin: CGFloat

    public func panelFrame(expanded: Bool) -> CGRect {
        let size = expanded ? expandedSize : compactSize
        let originX = (centerX - size.width / 2.0).rounded()
        let originY = (topY - topMargin - size.height).rounded()
        return CGRect(origin: CGPoint(x: originX, y: originY), size: size)
    }

    /// Computes layout metrics from `ScreenMetrics`.
    /// - Parameters:
    ///   - metrics: Display frame & notch safe area metrics.
    ///   - expandedContentWidth: Desired expanded panel width.
    ///   - expandedContentHeight: Desired expanded panel height.
    public static func compute(
        for metrics: ScreenMetrics,
        hasActiveMedia: Bool,
        expandedContentWidth: CGFloat = 420,
        expandedContentHeight: CGFloat = 290
    ) -> NotchLayout {
        let screenMaxY = metrics.screenFrame.maxY

        // Detect physical notch when safeAreaTopInset > 0 and both auxiliary top rects exist.
        if metrics.safeAreaTopInset > 0,
           let left = metrics.auxiliaryTopLeftArea,
           let right = metrics.auxiliaryTopRightArea,
           right.minX > left.maxX {
            let physicalWidth = (right.minX - left.maxX).rounded()
            let physicalHeight = metrics.safeAreaTopInset.rounded()
            let notchCenterX = (left.maxX + right.minX) / 2.0
            let wingWidth: CGFloat = hasActiveMedia ? 56 : 0
            let compactWidth = max(physicalWidth + wingWidth * 2, physicalWidth)
            let compactHeight = max(physicalHeight, 32)
            let expandedWidth = min(expandedContentWidth, metrics.screenFrame.width - 32)
            return NotchLayout(
                style: .physicalNotch(notchWidth: physicalWidth, notchHeight: physicalHeight),
                centerX: notchCenterX,
                topY: screenMaxY,
                compactSize: CGSize(width: compactWidth, height: compactHeight),
                expandedSize: CGSize(width: expandedWidth, height: max(expandedContentHeight, physicalHeight + 210)),
                topMargin: 0
            )
        }

        // Notchless display or external monitor -> detached floating capsule.
        let menuBarHeight = max(0, screenMaxY - metrics.visibleFrame.maxY)
        let compactWidth: CGFloat = hasActiveMedia ? 260 : 156
        let compactHeight: CGFloat = 34
        let topMargin: CGFloat = menuBarHeight > 0 ? max(8, (menuBarHeight - compactHeight) / 2.0 + 4) : 10
        let expandedWidth = min(expandedContentWidth, metrics.screenFrame.width - 32)
        return NotchLayout(
            style: .floatingCapsule,
            centerX: metrics.screenFrame.midX,
            topY: screenMaxY,
            compactSize: CGSize(width: compactWidth, height: compactHeight),
            expandedSize: CGSize(width: expandedWidth, height: expandedContentHeight),
            topMargin: topMargin.rounded()
        )
    }
}
