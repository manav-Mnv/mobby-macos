import Foundation
import MobbyCore

/// Selects `MediaRemoteAdapterBackend` when its startup self-test passes;
/// gracefully falls back to `AppleScriptMediaBackend` (Spotify & Apple Music).
public final class MediaEngineCoordinator: @unchecked Sendable {
    public private(set) var activeBackend: MediaBackend?
    public var activeBackendKind: MediaBackendKind { activeBackend?.kind ?? .none }

    private let mediaRemoteBackend: MediaRemoteAdapterBackend
    private let appleScriptBackend: AppleScriptMediaBackend

    public init(
        mediaRemoteBackend: MediaRemoteAdapterBackend = MediaRemoteAdapterBackend(),
        appleScriptBackend: AppleScriptMediaBackend = AppleScriptMediaBackend()
    ) {
        self.mediaRemoteBackend = mediaRemoteBackend
        self.appleScriptBackend = appleScriptBackend
    }

    public func start(
        onUpdate: @escaping @Sendable (PlaybackSnapshot?) -> Void,
        onPlayersChanged: @escaping @Sendable ([PlayerSource]) -> Void
    ) -> MediaBackendKind {
        stop()
        if mediaRemoteBackend.runSelfTest() {
            activeBackend = mediaRemoteBackend
        } else {
            activeBackend = appleScriptBackend
        }
        activeBackend?.start(onUpdate: onUpdate, onPlayersChanged: onPlayersChanged)
        return activeBackendKind
    }

    public func stop() {
        activeBackend?.stop()
        activeBackend = nil
    }

    public func selectPreferredPlayer(_ player: PlayerSource?) {
        activeBackend?.selectPreferredPlayer(player)
    }

    public func send(_ command: PlaybackCommand, to target: PlayerSource?) async -> Bool {
        if let activeBackend {
            let ok = await activeBackend.send(command, to: target)
            if ok { return true }
        }
        // If MediaRemote transport fails for Spotify/Apple Music, retry once via AppleScript.
        if activeBackend?.kind == .mediaRemoteAdapter {
            return await appleScriptBackend.send(command, to: target)
        }
        return false
    }
}
