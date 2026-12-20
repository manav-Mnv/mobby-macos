import CoreGraphics
import XCTest
@testable import MobbyCore

final class NotchGeometryTests: XCTestCase {
    func testDetectsPhysicalNotchAndCentersCorrectly() {
        let metrics = ScreenMetrics(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944),
            safeAreaTopInset: 38,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 944, width: 660, height: 38),
            auxiliaryTopRightArea: CGRect(x: 852, y: 944, width: 660, height: 38)
        )
        let layout = NotchLayout.compute(for: metrics, hasActiveMedia: true)
        XCTAssertEqual(layout.style, .physicalNotch(notchWidth: 192, notchHeight: 38))
        XCTAssertEqual(layout.centerX, 756, accuracy: 0.1)
        XCTAssertEqual(layout.topMargin, 0)
    }

    func testFallsBackToFloatingCapsuleOnExternalDisplay() {
        let metrics = ScreenMetrics(
            screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            visibleFrame: CGRect(x: 0, y: 0, width: 2560, height: 1416),
            safeAreaTopInset: 0
        )
        let layout = NotchLayout.compute(for: metrics, hasActiveMedia: false)
        XCTAssertEqual(layout.style, .floatingCapsule)
        XCTAssertGreaterThan(layout.topMargin, 0)
    }
}
