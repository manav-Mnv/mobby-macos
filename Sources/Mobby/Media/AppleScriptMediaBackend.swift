import AppKit
import Foundation
import MobbyCore

/// Zero-private-API fallback using `osascript` / Apple Events for **Spotify** and **Apple Music**.
///
/// Selection priority:
/// 1. User's explicitly selected player (if running).
/// 2. Whichever player (Spotify or Apple Music) is actively playing.
/// 3. Spotify by default if both are paused/idle.
public final class AppleScriptMediaBackend: MediaBackend, @unchecked Sendable {
    public let kind: MediaBackendKind = .appleScript

    private let queue = DispatchQueue(label: "app.mobby.applescript-media", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var preferredPlayer: PlayerSource?
    private var onUpdate: (@Sendable (PlaybackSnapshot?) -> Void)?
    private var onPlayersChanged: (@Sendable ([PlayerSource]) -> Void)?
    private var lastReportedKey: String?

    private static let fieldSeparator = "\u{1F}"

    public init() {}

    public func start(
        onUpdate: @escaping @Sendable (PlaybackSnapshot?) -> Void,
        onPlayersChanged: @escaping @Sendable ([PlayerSource]) -> Void
    ) {
        queue.async { [weak self] in
            guard let self else { return }
            self.onUpdate = onUpdate
            self.onPlayersChanged = onPlayersChanged
            self.startPollingLocked()
        }
    }

    public func stop() {
        queue.async { [weak self] in
            self?.timer?.cancel()
            self?.timer = nil
        }
    }

    public func selectPreferredPlayer(_ player: PlayerSource?) {
        queue.async { [weak self] in
            self?.preferredPlayer = player
            self?.pollOnceLocked()
        }
    }

    public func send(_ command: PlaybackCommand, to target: PlayerSource?) async -> Bool {
        let resolvedTarget = target ?? preferredPlayer ?? resolveActivePlayer()
        guard let script = controlScript(for: command, target: resolvedTarget) else {
            return false
        }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let output = Self.runAppleScript(script)
                continuation.resume(returning: output != nil)
            }
        }
    }

    // MARK: - Polling

    private func startPollingLocked() {
        timer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(1500), leeway: .milliseconds(250))
        timer.setEventHandler { [weak self] in
            self?.pollOnceLocked()
        }
        self.timer = timer
        timer.resume()
    }

    private func pollOnceLocked() {
        let running = Self.runningSupportedPlayers()
        onPlayersChanged?(running)

        guard !running.isEmpty else {
            if lastReportedKey != nil {
                lastReportedKey = nil
                onUpdate?(nil)
            }
            return
        }

        let candidates: [PlayerSource]
        if let preferred = preferredPlayer, running.contains(preferred) {
            candidates = [preferred] + running.filter { $0 != preferred }
        } else {
            // Default ordering prefers Spotify if both are paused; actively playing always wins.
            candidates = running.sorted { lhs, rhs in
                if lhs == .spotify && rhs != .spotify { return true }
                if rhs == .spotify && lhs != .spotify { return false }
                return lhs.displayName < rhs.displayName
            }
        }

        var firstPaused: PlaybackSnapshot?
        for player in candidates {
            if let snapshot = Self.querySnapshot(for: player) {
                if snapshot.isPlaying {
                    emitIfChanged(snapshot)
                    return
                }
                if firstPaused == nil {
                    firstPaused = snapshot
                }
            }
        }

        if let firstPaused {
            emitIfChanged(firstPaused)
        } else if lastReportedKey != nil {
            lastReportedKey = nil
            onUpdate?(nil)
        }
    }

    private func emitIfChanged(_ snapshot: PlaybackSnapshot) {
        let key = "\(snapshot.source.bundleIdentifier)|\(snapshot.track.cacheKey)|\(snapshot.isPlaying)|\(Int(snapshot.elapsedTime))"
        lastReportedKey = key
        onUpdate?(snapshot)
    }

    private func resolveActivePlayer() -> PlayerSource {
        let running = Self.runningSupportedPlayers()
        if running.contains(.spotify) { return .spotify }
        if running.contains(.appleMusic) { return .appleMusic }
        return .spotify
    }

    // MARK: - AppleScript Helpers

    private static func runningSupportedPlayers() -> [PlayerSource] {
        let apps = NSWorkspace.shared.runningApplications
        var result: [PlayerSource] = []
        if apps.contains(where: { $0.bundleIdentifier == PlayerSource.spotify.bundleIdentifier }) {
            result.append(.spotify)
        }
        if apps.contains(where: { $0.bundleIdentifier == PlayerSource.appleMusic.bundleIdentifier }) {
            result.append(.appleMusic)
        }
        return result
    }

    private static func querySnapshot(for player: PlayerSource) -> PlaybackSnapshot? {
        let sep = fieldSeparator
        let script: String
        switch player {
        case .spotify:
            script = """
            tell application "Spotify"
                if player state is stopped then return ""
                set sep to "\(sep)"
                set s to "paused"
                if player state is playing then set s to "playing"
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to (duration of current track) / 1000
                set tPos to player position
                set tArt to ""
                try
                    set tArt to artwork url of current track
                end try
                return s & sep & tName & sep & tArtist & sep & tAlbum & sep & (tDur as text) & sep & (tPos as text) & sep & tArt
            end tell
            """
        case .appleMusic:
            script = """
            tell application "Music"
                if player state is stopped then return ""
                set sep to "\(sep)"
                set s to "paused"
                if player state is playing then set s to "playing"
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to duration of current track
                set tPos to player position
                return s & sep & tName & sep & tArtist & sep & tAlbum & sep & (tDur as text) & sep & (tPos as text) & sep & ""
            end tell
            """
        default:
            return nil
        }

        guard let raw = runAppleScript(script)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }

        let parts = raw.components(separatedBy: sep)
        guard parts.count >= 6 else { return nil }

        let isPlaying = (parts[0] == "playing")
        let title = parts[1]
        let artist = parts[2]
        let album = parts[3]
        let duration = parseLocaleDouble(parts[4]) ?? 0
        let elapsed = parseLocaleDouble(parts[5]) ?? 0
        let artworkURL = parts.count >= 7 && !parts[6].isEmpty ? URL(string: parts[6]) : nil

        guard !title.isEmpty else { return nil }

        return PlaybackSnapshot(
            source: player,
            track: TrackMetadata(
                title: title,
                artist: artist,
                album: album,
                duration: duration,
                artworkURL: artworkURL
            ),
            isPlaying: isPlaying,
            playbackRate: isPlaying ? 1.0 : 0.0,
            elapsedTime: elapsed,
            anchorUptime: ProcessInfo.processInfo.systemUptime
        )
    }

    private func controlScript(for command: PlaybackCommand, target: PlayerSource) -> String? {
        let appName: String
        switch target {
        case .spotify: appName = "Spotify"
        case .appleMusic: appName = "Music"
        default: return nil
        }

        switch command {
        case .play:
            return "tell application \"\(appName)\" to play"
        case .pause:
            return "tell application \"\(appName)\" to pause"
        case .togglePlayPause:
            return "tell application \"\(appName)\" to playpause"
        case .nextTrack:
            return "tell application \"\(appName)\" to next track"
        case .previousTrack:
            return "tell application \"\(appName)\" to previous track"
        case .seek(let seconds):
            let pos = String(format: "%.2f", max(0, seconds))
            return "tell application \"\(appName)\" to set player position to \(pos)"
        }
    }

    private static func runAppleScript(_ source: String) -> String? {
        var errorDict: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let descriptor = script.executeAndReturnError(&errorDict)
        if errorDict != nil {
            return nil
        }
        return descriptor.stringValue
    }

    private static func parseLocaleDouble(_ string: String) -> Double? {
        let normalized = string.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }
}
