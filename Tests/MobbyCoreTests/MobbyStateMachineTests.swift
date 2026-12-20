import XCTest
@testable import MobbyCore

final class MobbyStateMachineTests: XCTestCase {
    func testFullLifecycleTransitions() {
        var sm = MobbyStateMachine(initial: .hidden, showLiveLyricInPill: true)
        XCTAssertEqual(sm.state, .hidden)

        // Media starts without lyrics -> Compact Pill
        XCTAssertEqual(sm.send(.mediaActivated(hasSyncedLyric: false), hasActiveMedia: true, hasCurrentLyricLine: false), .compactPill)

        // Synced lyric line arrives -> Live Lyric Pill
        XCTAssertEqual(sm.send(.lyricLineAvailable(true), hasActiveMedia: true, hasCurrentLyricLine: true), .liveLyricPill)

        // User expands -> Expanded Player
        XCTAssertEqual(sm.send(.userToggledExpand, hasActiveMedia: true, hasCurrentLyricLine: true), .expandedPlayer)

        // Lock screen mounts when enabled + media active
        XCTAssertEqual(sm.send(.screenLocked(lockWidgetEnabled: true, hasMedia: true), hasActiveMedia: true, hasCurrentLyricLine: true), .lockScreen)

        // Unlock restores pre-lock state cleanly
        XCTAssertEqual(sm.send(.screenUnlocked, hasActiveMedia: true, hasCurrentLyricLine: true), .expandedPlayer)

        // Collapse returns to Live Lyric Pill
        XCTAssertEqual(sm.send(.userCollapsed, hasActiveMedia: true, hasCurrentLyricLine: true), .liveLyricPill)

        // Media clears -> Hidden
        XCTAssertEqual(sm.send(.mediaCleared, hasActiveMedia: false, hasCurrentLyricLine: false), .hidden)
    }

    func testLockScreenStaysHiddenWhenDisabled() {
        var sm = MobbyStateMachine(initial: .compactPill)
        XCTAssertEqual(sm.send(.screenLocked(lockWidgetEnabled: false, hasMedia: true), hasActiveMedia: true, hasCurrentLyricLine: false), .hidden)
        XCTAssertEqual(sm.send(.screenUnlocked, hasActiveMedia: true, hasCurrentLyricLine: false), .compactPill)
    }
}
