import Foundation

/// Monotonic-clock playback timeline interpolator.
///
/// Neither macOS `MediaRemote` nor AppleScript emits smooth per-frame timestamps.
/// Anchor `(elapsedTime, anchorUptime, playbackRate)` once per snapshot and compute:
///     t_current = clamp(p0 + r * (t_mono_now - t_mono_anchor) + userOffset + audioLatencyOffset, 0, duration)
public struct PlaybackClock: Equatable, Sendable {
    public private(set) var anchorElapsed: TimeInterval
    public private(set) var anchorUptime: TimeInterval
    public private(set) var playbackRate: Double
    public private(set) var duration: TimeInterval
    public private(set) var isPlaying: Bool
    public var userOffset: TimeInterval
    public var audioLatencyOffset: TimeInterval

    public init(
        anchorElapsed: TimeInterval = 0,
        anchorUptime: TimeInterval = ProcessInfo.processInfo.systemUptime,
        playbackRate: Double = 0,
        duration: TimeInterval = 0,
        isPlaying: Bool = false,
        userOffset: TimeInterval = 0,
        audioLatencyOffset: TimeInterval = 0
    ) {
        self.anchorElapsed = max(0, anchorElapsed)
        self.anchorUptime = anchorUptime
        self.playbackRate = playbackRate
        self.duration = max(0, duration)
        self.isPlaying = isPlaying
        self.userOffset = userOffset
        self.audioLatencyOffset = audioLatencyOffset
    }

    public mutating func anchor(to snapshot: PlaybackSnapshot, userOffset: TimeInterval? = nil) {
        self.anchorElapsed = max(0, snapshot.elapsedTime)
        self.anchorUptime = snapshot.anchorUptime
        self.isPlaying = snapshot.isPlaying
        self.playbackRate = snapshot.isPlaying ? max(0, snapshot.playbackRate) : 0
        self.duration = max(0, snapshot.track.duration)
        if let userOffset {
            self.userOffset = userOffset
        }
    }

    public mutating func markSeeked(to position: TimeInterval, at uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        self.anchorElapsed = clamp(position)
        self.anchorUptime = uptime
    }

    public func currentPosition(at nowUptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> TimeInterval {
        let delta = isPlaying ? max(0, nowUptime - anchorUptime) * playbackRate : 0
        return clamp(anchorElapsed + delta)
    }

    /// Position adjusted for synced lyrics display (applies per-track user offset and Bluetooth audio offset).
    public func lyricPosition(at nowUptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> TimeInterval {
        clamp(currentPosition(at: nowUptime) + userOffset + audioLatencyOffset)
    }

    /// Binary search for the active lyric line index at `position`.
    /// Returns `nil` if `lines` is empty or playback hasn't reached the first cue yet.
    public static func activeLineIndex(in lines: [LyricLine], at position: TimeInterval) -> Int? {
        guard !lines.isEmpty, position >= lines[0].timestamp else {
            return nil
        }
        var low = 0
        var high = lines.count - 1
        var result = 0
        while low <= high {
            let mid = low + (high - low) / 2
            if lines[mid].timestamp <= position {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }

    /// Computes the exact delay in seconds until the next lyric line transition,
    /// enabling a single OS timer per line (~0% idle CPU) instead of 60 Hz polling.
    public func delayUntilNextLyricBoundary(
        in lines: [LyricLine],
        at nowUptime: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> TimeInterval? {
        guard isPlaying, playbackRate > 0, !lines.isEmpty else {
            return nil
        }
        let pos = lyricPosition(at: nowUptime)
        let nextIndex: Int
        if let active = Self.activeLineIndex(in: lines, at: pos) {
            nextIndex = active + 1
        } else {
            nextIndex = 0
        }
        guard nextIndex < lines.count else {
            return nil
        }
        let targetLyricTime = lines[nextIndex].timestamp
        let remaining = (targetLyricTime - pos) / playbackRate
        return max(0.01, remaining)
    }

    private func clamp(_ value: TimeInterval) -> TimeInterval {
        let lowerBounded = max(0, value)
        if duration > 0 {
            return min(lowerBounded, duration)
        }
        return lowerBounded
    }
}
