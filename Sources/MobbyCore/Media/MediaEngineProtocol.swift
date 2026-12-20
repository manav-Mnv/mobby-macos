import Foundation

/// Abstract media backend implemented by `MediaRemoteAdapterBackend` and `AppleScriptMediaBackend`.
public protocol MediaBackend: AnyObject, Sendable {
    var kind: MediaBackendKind { get }
    func start(
        onUpdate: @escaping @Sendable (PlaybackSnapshot?) -> Void,
        onPlayersChanged: @escaping @Sendable ([PlayerSource]) -> Void
    )
    func stop()
    func send(_ command: PlaybackCommand, to target: PlayerSource?) async -> Bool
    func selectPreferredPlayer(_ player: PlayerSource?)
}

/// Parses newline-delimited JSON payloads streamed by `ungive/mediaremote-adapter`.
public enum MediaRemoteAdapterJSONParser {
    private static let isoFormatterWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatterPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Parses a single JSON line from `mediaremote-adapter.pl stream` (supports `diff` envelope or flat payload).
    public static func parseLine(
        _ line: String,
        previous: PlaybackSnapshot?,
        nowUptime: TimeInterval = ProcessInfo.processInfo.systemUptime,
        nowDate: Date = Date()
    ) -> (snapshot: PlaybackSnapshot?, isClearEvent: Bool)? {
        guard let data = line.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        // `stream` mode emits `{"type": "data", "diff": bool, "payload": {...}}`.
        let isDiff = (raw["diff"] as? Bool) ?? false
        let payload: [String: Any]
        if let nested = raw["payload"] as? [String: Any] {
            payload = nested
        } else {
            payload = raw
        }

        if payload.isEmpty && !isDiff {
            return (nil, true)
        }

        let prev = isDiff ? previous : nil

        let bundleID = (payload["bundleIdentifier"] as? String)
            ?? (payload["parentApplicationBundleIdentifier"] as? String)
            ?? prev?.source.bundleIdentifier

        let title = (payload["title"] as? String) ?? prev?.track.title
        guard let bundleID, !bundleID.isEmpty, let title, !title.isEmpty else {
            if !isDiff && payload["title"] == nil && payload["bundleIdentifier"] == nil {
                return (nil, true)
            }
            return nil
        }

        let artist = (payload["artist"] as? String) ?? prev?.track.artist ?? ""
        let album = (payload["album"] as? String) ?? prev?.track.album ?? ""
        let duration = doubleValue(payload["duration"]) ?? prev?.track.duration ?? 0
        let isPlaying = (payload["playing"] as? Bool) ?? prev?.isPlaying ?? false
        let playbackRate = doubleValue(payload["playbackRate"]) ?? (isPlaying ? 1.0 : 0.0)

        var elapsed = doubleValue(payload["elapsedTime"]) ?? prev?.elapsedTime ?? 0
        if let timestampString = payload["timestamp"] as? String,
           let payloadDate = parseISO8601(timestampString),
           isPlaying {
            let age = nowDate.timeIntervalSince(payloadDate)
            // Reject implausible clock skews before adjusting elapsed position.
            if age >= -1.0 && age <= 30.0 {
                elapsed = max(0, elapsed + max(0, age) * max(0, playbackRate))
            }
        }

        let hasArtworkKey = payload.keys.contains("artworkData")
        var artworkData: Data? = nil
        if hasArtworkKey {
            if let base64 = payload["artworkData"] as? String, !base64.isEmpty {
                artworkData = Data(base64Encoded: base64, options: .ignoreUnknownCharacters)
            }
        }

        let track = TrackMetadata(
            title: title,
            artist: artist,
            album: album,
            duration: duration
        )

        let snapshot = PlaybackSnapshot(
            source: PlayerSource(bundleIdentifier: bundleID),
            track: track,
            isPlaying: isPlaying,
            playbackRate: playbackRate,
            elapsedTime: duration > 0 ? min(elapsed, duration) : max(0, elapsed),
            anchorUptime: nowUptime,
            artworkData: artworkData,
            hasArtworkUpdate: hasArtworkKey
        )
        return (snapshot, false)
    }

    private static func doubleValue(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String { return Double(s) }
        return nil
    }

    private static func parseISO8601(_ string: String) -> Date? {
        isoFormatterWithFractional.date(from: string) ?? isoFormatterPlain.date(from: string)
    }
}
