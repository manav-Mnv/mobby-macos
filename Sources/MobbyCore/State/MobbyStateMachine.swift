import Foundation

/// Unified presentation state machine for Mobby (Middle Layer — Mobby Core):
/// `Hidden -> Compact Pill -> Live Lyric Pill -> Expanded Player -> Lock Screen`
public enum MobbyIslandState: String, Equatable, Hashable, CaseIterable, Sendable {
    case hidden
    case compactPill
    case liveLyricPill
    case expandedPlayer
    case lockScreen

    public var isExpanded: Bool { self == .expandedPlayer }
    public var isLockScreen: Bool { self == .lockScreen }
    public var isVisibleOnDesktop: Bool {
        switch self {
        case .compactPill, .liveLyricPill, .expandedPlayer: return true
        case .hidden, .lockScreen: return false
        }
    }
}

public enum MobbyStateEvent: Equatable, Sendable {
    case mediaActivated(hasSyncedLyric: Bool)
    case mediaCleared
    case lyricLineAvailable(Bool)
    case userToggledExpand
    case userCollapsed
    case screenLocked(lockWidgetEnabled: Bool, hasMedia: Bool)
    case screenUnlocked
}

public struct MobbyStateMachine: Equatable, Sendable {
    public private(set) var state: MobbyIslandState
    private var preLockState: MobbyIslandState?
    public var showLiveLyricInPill: Bool

    public init(initial: MobbyIslandState = .hidden, showLiveLyricInPill: Bool = true) {
        self.state = initial
        self.showLiveLyricInPill = showLiveLyricInPill
    }

    @discardableResult
    public mutating func send(
        _ event: MobbyStateEvent,
        hasActiveMedia: Bool,
        hasCurrentLyricLine: Bool
    ) -> MobbyIslandState {
        switch event {
        case .screenLocked(let lockWidgetEnabled, let hasMedia):
            if state != .lockScreen {
                preLockState = state
            }
            if lockWidgetEnabled && hasMedia {
                state = .lockScreen
            } else {
                state = .hidden
            }

        case .screenUnlocked:
            if state == .lockScreen || state == .hidden {
                if let restored = preLockState, restored != .lockScreen {
                    state = hasActiveMedia ? restored : .hidden
                } else {
                    state = Self.idleVisibleState(
                        hasActiveMedia: hasActiveMedia,
                        hasLyric: hasCurrentLyricLine,
                        preferLyricPill: showLiveLyricInPill
                    )
                }
            }
            preLockState = nil

        case .mediaCleared:
            if state != .lockScreen {
                state = .hidden
            } else {
                preLockState = .hidden
            }

        case .mediaActivated(let hasSyncedLyric):
            guard state != .lockScreen, state != .expandedPlayer else { break }
            state = Self.idleVisibleState(
                hasActiveMedia: true,
                hasLyric: hasSyncedLyric,
                preferLyricPill: showLiveLyricInPill
            )

        case .lyricLineAvailable(let available):
            guard state == .compactPill || state == .liveLyricPill else { break }
            state = Self.idleVisibleState(
                hasActiveMedia: hasActiveMedia,
                hasLyric: available,
                preferLyricPill: showLiveLyricInPill
            )

        case .userToggledExpand:
            guard state != .lockScreen else { break }
            if state == .expandedPlayer {
                state = Self.idleVisibleState(
                    hasActiveMedia: hasActiveMedia,
                    hasLyric: hasCurrentLyricLine,
                    preferLyricPill: showLiveLyricInPill
                )
            } else {
                state = .expandedPlayer
            }

        case .userCollapsed:
            guard state == .expandedPlayer else { break }
            state = Self.idleVisibleState(
                hasActiveMedia: hasActiveMedia,
                hasLyric: hasCurrentLyricLine,
                preferLyricPill: showLiveLyricInPill
            )
        }
        return state
    }

    private static func idleVisibleState(
        hasActiveMedia: Bool,
        hasLyric: Bool,
        preferLyricPill: Bool
    ) -> MobbyIslandState {
        guard hasActiveMedia else { return .hidden }
        return (hasLyric && preferLyricPill) ? .liveLyricPill : .compactPill
    }
}
