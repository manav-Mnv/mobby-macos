import XCTest
@testable import MobbyCore

final class PlaybackClockTests: XCTestCase {
    func testMonotonicInterpolationAndClamping() {
        let snap = PlaybackSnapshot(
            source: .spotify,
            track: TrackMetadata(title: "Test", artist: "Artist", duration: 100),
            isPlaying: true,
            playbackRate: 1.0,
            elapsedTime: 10,
            anchorUptime: 1000
        )
        var clock = PlaybackClock()
        clock.anchor(to: snap)

        XCTAssertEqual(clock.currentPosition(at: 1005.5), 15.5, accuracy: 0.001)
        XCTAssertEqual(clock.currentPosition(at: 1200), 100.0, accuracy: 0.001)
    }

    func testActiveLineBinarySearchAndNextBoundary() {
        let lines = [
            LyricLine(index: 0, timestamp: 5, text: "A"),
            LyricLine(index: 1, timestamp: 12, text: "B"),
            LyricLine(index: 2, timestamp: 20, text: "C")
        ]
        XCTAssertNil(PlaybackClock.activeLineIndex(in: lines, at: 2))
        XCTAssertEqual(PlaybackClock.activeLineIndex(in: lines, at: 5), 0)
        XCTAssertEqual(PlaybackClock.activeLineIndex(in: lines, at: 15), 1)
        XCTAssertEqual(PlaybackClock.activeLineIndex(in: lines, at: 99), 2)

        let clock = PlaybackClock(
            anchorElapsed: 10,
            anchorUptime: 500,
            playbackRate: 1.0,
            duration: 60,
            isPlaying: true
        )
        XCTAssertEqual(clock.delayUntilNextLyricBoundary(in: lines, at: 500) ?? 0, 2.0, accuracy: 0.001)
    }
}
