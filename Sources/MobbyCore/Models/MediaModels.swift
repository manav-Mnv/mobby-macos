import Foundation

/// Known desktop/browser media players with friendly labels and bundle identifiers.
public struct PlayerSource: Equatable, Hashable, Codable, Sendable, Identifiable {
    public let bundleIdentifier: String
    public let displayName: String

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, displayName: String? = nil) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName ?? Self.friendlyName(for: bundleIdentifier)
    }

    public static let spotify = PlayerSource(bundleIdentifier: "com.spotify.client", displayName: "Spotify")
    public static let appleMusic = PlayerSource(bundleIdentifier: "com.apple.Music", displayName: "Apple Music")

    public static func friendlyName(for bundleID: String) -> String {
        switch bundleID {
        case "com.spotify.client": return "Spotify"
        case "com.apple.Music": return "Apple Music"
        case "com.apple.Safari": return "Safari"
        case "com.google.Chrome": return "Chrome"
        case "company.thebrowser.Browser": return "Arc"
        case "org.mozilla.firefox": return "Firefox"
        case "org.videolan.vlc": return "VLC"
        case "com.colliderli.iina": return "IINA"
        default:
            return bundleID.split(separator: ".").last.map(String.init) ?? bundleID
        }
    }
}

/// Core metadata for the currently playing (or paused) track.
public struct TrackMetadata: Equatable, Hashable, Codable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let artworkURL: URL?
    public let isInstrumentalHint: Bool

    /// Stable identifier used for lyrics caching and per-track timing offsets.
    public var cacheKey: String {
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let roundedDuration = Int(duration.rounded())
        return "\(normalizedArtist)|\(normalizedTitle)|\(roundedDuration)"
    }

    public init(
        title: String,
        artist: String,
        album: String = "",
        duration: TimeInterval = 0,
        artworkURL: URL? = nil,
        isInstrumentalHint: Bool = false
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = max(0, duration)
        self.artworkURL = artworkURL
        self.isInstrumentalHint = isInstrumentalHint
    }
}

/// Immutable snapshot emitted by a media backend when state changes.
public struct PlaybackSnapshot: Equatable, Sendable {
    public let source: PlayerSource
    public let track: TrackMetadata
    public let isPlaying: Bool
    public let playbackRate: Double
    public let elapsedTime: TimeInterval
    /// Monotonic uptime timestamp (`ProcessInfo.processInfo.systemUptime`) when `elapsedTime` was captured.
    public let anchorUptime: TimeInterval
    /// Optional raw artwork image bytes (decoded and downsampled off the main thread).
    public let artworkData: Data?
    /// True when the snapshot contains an explicit artwork field update (even if empty/cleared).
    public let hasArtworkUpdate: Bool

    public init(
        source: PlayerSource,
        track: TrackMetadata,
        isPlaying: Bool,
        playbackRate: Double? = nil,
        elapsedTime: TimeInterval,
        anchorUptime: TimeInterval = ProcessInfo.processInfo.systemUptime,
        artworkData: Data? = nil,
        hasArtworkUpdate: Bool = false
    ) {
        self.source = source
        self.track = track
        self.isPlaying = isPlaying
        self.playbackRate = playbackRate ?? (isPlaying ? 1.0 : 0.0)
        self.elapsedTime = max(0, elapsedTime)
        self.anchorUptime = anchorUptime
        self.artworkData = artworkData
        self.hasArtworkUpdate = hasArtworkUpdate
    }
}

public enum PlaybackCommand: Equatable, Sendable {
    case play
    case pause
    case togglePlayPause
    case nextTrack
    case previousTrack
    case seek(to: TimeInterval)
}

public enum MediaBackendKind: String, Sendable {
    case mediaRemoteAdapter = "MediaRemote Adapter"
    case appleScript = "AppleScript Fallback"
    case none = "Unavailable"
}
