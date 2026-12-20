import AppKit
import Foundation
import MobbyCore
import Observation

@MainActor
@Observable
final class AppState {
    // MARK: - Media State
    var currentSnapshot: PlaybackSnapshot?
    var activeArtwork: NSImage?
    var availablePlayers: [PlayerSource] = []
    var selectedPlayer: PlayerSource?
    var activeBackendKind: MediaBackendKind = .none

    // MARK: - Lyrics State
    var lyricsResult: LyricsResult?
    var activeLyricLineIndex: Int?
    var lyricsOffset: TimeInterval = 0
    var isLoadingLyrics = false

    // MARK: - UI State
    var isExpanded = false
    var expandedDisplayID: String?
    var showLyricsInExpanded = false
    var isLocked = false

    // MARK: - User Preferences (persisted in UserDefaults)
    var isLockScreenWidgetEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isLockScreenWidgetEnabled, forKey: Keys.lockScreenEnabled)
            onLockScreenToggle?(isLockScreenWidgetEnabled)
        }
    }

    var useDarkFrostedFallback: Bool {
        didSet {
            UserDefaults.standard.set(useDarkFrostedFallback, forKey: Keys.darkFrostedFallback)
        }
    }

    // MARK: - Optional Phase 2 Spotify Extras (disabled by default; zero-login in v0.1)
    let spotifyExtras: any SpotifyExtrasProvider = DisabledSpotifyExtrasProvider()

    // MARK: - Computed Helpers
    var hasActiveMedia: Bool { currentSnapshot != nil }
    var isPlaying: Bool { currentSnapshot?.isPlaying ?? false }
    var currentTrack: TrackMetadata? { currentSnapshot?.track }
    var clock = PlaybackClock()

    var lockScreenSupported: Bool = false
    var lockScreenUnavailableReason: String?

    var onExpandStateChanged: (() -> Void)?
    var onLockScreenToggle: ((Bool) -> Void)?

    // MARK: - Internal Services
    private let mediaEngine: MediaEngineCoordinator
    private let lyricsService: LyricsService
    private var lastTrackKey: String?
    private var nextLyricTimerTask: Task<Void, Never>?
    private var lyricsFetchTask: Task<Void, Never>?
    private var artworkLoadTask: Task<Void, Never>?

    private enum Keys {
        static let lockScreenEnabled = "mobby.lockScreenWidgetEnabled"
        static let darkFrostedFallback = "mobby.useDarkFrostedFallback"
    }

    init(
        mediaEngine: MediaEngineCoordinator = MediaEngineCoordinator(),
        lyricsService: LyricsService? = nil
    ) {
        self.mediaEngine = mediaEngine
        let appId = (Bundle.main.object(forInfoDictionaryKey: "MobbyLRCLIBAppId") as? String)
            ?? "Mobby/0.1.0 (https://github.com/manav-Mnv/mobby-macos)"
        self.lyricsService = lyricsService ?? LyricsService(client: LRCLIBClient(appId: appId))

        let defaults = UserDefaults.standard
        if defaults.object(forKey: Keys.lockScreenEnabled) == nil {
            self.isLockScreenWidgetEnabled = true
        } else {
            self.isLockScreenWidgetEnabled = defaults.bool(forKey: Keys.lockScreenEnabled)
        }
        self.useDarkFrostedFallback = defaults.bool(forKey: Keys.darkFrostedFallback)
    }

    func start() {
        activeBackendKind = mediaEngine.start(
            onUpdate: { [weak self] snapshot in
                Task { @MainActor in
                    self?.apply(snapshot: snapshot)
                }
            },
            onPlayersChanged: { [weak self] players in
                Task { @MainActor in
                    self?.availablePlayers = players
                }
            }
        )
    }

    func stop() {
        nextLyricTimerTask?.cancel()
        lyricsFetchTask?.cancel()
        artworkLoadTask?.cancel()
        mediaEngine.stop()
    }

    // MARK: - Window Expansion

    func toggleExpanded(on displayID: String) {
        if isExpanded && expandedDisplayID == displayID {
            isExpanded = false
            expandedDisplayID = nil
        } else {
            expandedDisplayID = displayID
            isExpanded = true
        }
        onExpandStateChanged?()
    }

    func collapse() {
        guard isExpanded else { return }
        isExpanded = false
        expandedDisplayID = nil
        onExpandStateChanged?()
    }

    // MARK: - Transport Controls

    func togglePlayPause() {
        Task {
            _ = await mediaEngine.send(.togglePlayPause, to: currentSnapshot?.source)
        }
    }

    func nextTrack() {
        Task {
            _ = await mediaEngine.send(.nextTrack, to: currentSnapshot?.source)
        }
    }

    func previousTrack() {
        Task {
            _ = await mediaEngine.send(.previousTrack, to: currentSnapshot?.source)
        }
    }

    func seek(to seconds: TimeInterval) {
        let clamped = max(0, min(seconds, currentTrack?.duration ?? seconds))
        clock.markSeeked(to: clamped)
        rescheduleNextLyricBoundary()
        Task {
            _ = await mediaEngine.send(.seek(to: clamped), to: currentSnapshot?.source)
        }
    }

    func selectPlayer(_ player: PlayerSource?) {
        selectedPlayer = player
        mediaEngine.selectPreferredPlayer(player)
    }

    // MARK: - Lyrics Controls

    func nudgeLyricsOffset(by delta: TimeInterval) {
        guard let key = currentTrack?.cacheKey else { return }
        Task {
            let updated = await lyricsService.nudgeOffset(by: delta, for: key)
            self.lyricsOffset = updated
            self.clock.userOffset = updated
            self.rescheduleNextLyricBoundary()
        }
    }

    func resetLyricsOffset() {
        guard let key = currentTrack?.cacheKey else { return }
        Task {
            let updated = await lyricsService.resetOffset(for: key)
            self.lyricsOffset = updated
            self.clock.userOffset = updated
            self.rescheduleNextLyricBoundary()
        }
    }

    func refreshLyrics() {
        guard let track = currentTrack else { return }
        fetchLyrics(for: track, forceRefresh: true)
    }

    func reanchorClockOnWake() {
        rescheduleNextLyricBoundary()
    }

    // MARK: - Snapshot Ingestion

    private func apply(snapshot: PlaybackSnapshot?) {
        let hadMedia = currentSnapshot != nil
        currentSnapshot = snapshot

        guard let snapshot else {
            lastTrackKey = nil
            lyricsResult = nil
            activeLyricLineIndex = nil
            activeArtwork = nil
            nextLyricTimerTask?.cancel()
            if hadMedia { onExpandStateChanged?() }
            return
        }

        let trackChanged = (lastTrackKey != snapshot.track.cacheKey)
        clock.anchor(to: snapshot, userOffset: trackChanged ? nil : lyricsOffset)

        if trackChanged {
            lastTrackKey = snapshot.track.cacheKey
            // Release prior image buffer promptly to avoid memory spikes (Atoll #791).
            activeArtwork = nil
            lyricsResult = nil
            activeLyricLineIndex = nil
            fetchLyrics(for: snapshot.track, forceRefresh: false)
        }

        if snapshot.hasArtworkUpdate, let data = snapshot.artworkData {
            loadArtwork(data: data, key: snapshot.track.cacheKey)
        } else if trackChanged, let url = snapshot.track.artworkURL {
            loadArtwork(url: url, key: snapshot.track.cacheKey)
        } else if trackChanged, let data = snapshot.artworkData {
            loadArtwork(data: data, key: snapshot.track.cacheKey)
        }

        rescheduleNextLyricBoundary()
        if !hadMedia { onExpandStateChanged?() }
    }

    private func fetchLyrics(for track: TrackMetadata, forceRefresh: Bool) {
        lyricsFetchTask?.cancel()
        isLoadingLyrics = true
        let expectedKey = track.cacheKey
        lyricsFetchTask = Task { [weak self] in
            guard let self else { return }
            let outcome = await self.lyricsService.lyrics(for: track, forceRefresh: forceRefresh)
            guard !Task.isCancelled, self.lastTrackKey == expectedKey else { return }
            self.lyricsResult = outcome.result
            self.lyricsOffset = outcome.offset
            self.clock.userOffset = outcome.offset
            self.isLoadingLyrics = false
            self.rescheduleNextLyricBoundary()
        }
    }

    private func loadArtwork(data: Data, key: String) {
        artworkLoadTask?.cancel()
        artworkLoadTask = Task { [weak self] in
            let image = await ArtworkPipeline.shared.image(from: data, key: key, maxPixelSize: 512)
            guard !Task.isCancelled, self?.lastTrackKey == key else { return }
            self?.activeArtwork = image
        }
    }

    private func loadArtwork(url: URL, key: String) {
        artworkLoadTask?.cancel()
        artworkLoadTask = Task { [weak self] in
            let image = await ArtworkPipeline.shared.image(from: url, key: key, maxPixelSize: 512)
            guard !Task.isCancelled, self?.lastTrackKey == key else { return }
            self?.activeArtwork = image
        }
    }

    /// Single next-line OS timer (~0% idle CPU) instead of 60 Hz lyric polling.
    private func rescheduleNextLyricBoundary() {
        nextLyricTimerTask?.cancel()
        guard let lines = lyricsResult?.syncedLines, !lines.isEmpty else {
            activeLyricLineIndex = nil
            return
        }

        let pos = clock.lyricPosition()
        activeLyricLineIndex = PlaybackClock.activeLineIndex(in: lines, at: pos)

        guard let delay = clock.delayUntilNextLyricBoundary(in: lines) else {
            return
        }

        let nanos = UInt64(max(0.01, delay) * 1_000_000_000)
        nextLyricTimerTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: nanos)
                guard !Task.isCancelled else { return }
                self?.rescheduleNextLyricBoundary()
            } catch {
                // Cancelled.
            }
        }
    }
}
