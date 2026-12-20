import Foundation

/// Phase 2-ready contract for optional, user-supplied BYO-Client-ID **Spotify Web API** features
/// using OAuth 2.0 Authorization Code Flow with PKCE (S256) and `http://127.0.0.1:<port>/callback`.
///
/// v0.1 ships completely zero-login with `DisabledSpotifyExtrasProvider`.
/// Core playback, artwork, and synced lyrics never depend on this protocol.
public struct SpotifyQueueItem: Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let uri: String
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let artworkURL: URL?

    public init(
        id: String,
        uri: String,
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval,
        artworkURL: URL? = nil
    ) {
        self.id = id
        self.uri = uri
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.artworkURL = artworkURL
    }
}

public enum SpotifyRepeatMode: String, Codable, Sendable {
    case off
    case context
    case track
}

public struct SpotifyExtrasState: Equatable, Sendable {
    public let isConnected: Bool
    public let isCurrentTrackLiked: Bool?
    public let isShuffled: Bool?
    public let repeatMode: SpotifyRepeatMode?
    public let upNextQueue: [SpotifyQueueItem]

    public init(
        isConnected: Bool = false,
        isCurrentTrackLiked: Bool? = nil,
        isShuffled: Bool? = nil,
        repeatMode: SpotifyRepeatMode? = nil,
        upNextQueue: [SpotifyQueueItem] = []
    ) {
        self.isConnected = isConnected
        self.isCurrentTrackLiked = isCurrentTrackLiked
        self.isShuffled = isShuffled
        self.repeatMode = repeatMode
        self.upNextQueue = upNextQueue
    }

    public static let disconnected = SpotifyExtrasState()
}

/// Optional BYO-Client-ID Spotify Extras backend.
/// Must use only surviving 2026 Personal-tier endpoints:
/// - `GET /me/library/contains?uris=spotify:track:...`
/// - `PUT /me/library` / `DELETE /me/library`
/// - `GET /me/player/queue` / `POST /me/player/queue`
/// - `PUT /me/player/shuffle` / `PUT /me/player/repeat`
public protocol SpotifyExtrasProvider: AnyObject, Sendable {
    var isEnabled: Bool { get }
    func fetchState(forTrackURI uri: String?) async -> SpotifyExtrasState
    func setLiked(_ liked: Bool, trackURI: String) async throws
    func addToQueue(trackURI: String) async throws
    func setShuffle(_ enabled: Bool) async throws
    func setRepeat(_ mode: SpotifyRepeatMode) async throws
}

public final class DisabledSpotifyExtrasProvider: SpotifyExtrasProvider, @unchecked Sendable {
    public let isEnabled: Bool = false

    public init() {}

    public func fetchState(forTrackURI uri: String?) async -> SpotifyExtrasState {
        .disconnected
    }

    public func setLiked(_ liked: Bool, trackURI: String) async throws {}
    public func addToQueue(trackURI: String) async throws {}
    public func setShuffle(_ enabled: Bool) async throws {}
    public func setRepeat(_ mode: SpotifyRepeatMode) async throws {}
}
