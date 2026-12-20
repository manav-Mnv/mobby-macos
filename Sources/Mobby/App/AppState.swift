import AppKit
import Foundation
import MobbyCore
import Observation
import SwiftUI

@MainActor
@Observable
final class AppState {
    // MARK: - Media State
    var currentSnapshot: PlaybackSnapshot?
    var activeArtwork: NSImage?
    var artworkPalette: [Color] = ColorPaletteExtractor.defaultPalette
    var availablePlayers: [PlayerSource] = []
    var selectedPlayer: PlayerSource?
    var activeBackendKind: MediaBackendKind = .none

    // MARK: - Lyrics State
    var lyricsResult: LyricsResult?
    var activeLyricLineIndex: Int?
    var lyricsOffset: TimeInterval = 0
    var isLoadingLyrics = false

    // MARK: - Unified State Machine (`Hidden -> Compact Pill -> Live Lyric Pill -> Expanded Player -> Lock Screen`)
    private(set) var stateMachine = MobbyStateMachine()
    var islandState: MobbyIslandState { stateMachine.state }
    var isExpanded = false
    var expandedDisplayID: String?
    var showLyricsInExpanded = false
    var isLocked = false

    // MARK: - User Preferences (persisted in UserDefaults)
    var showLiveLyricInPill: Bool {
        didSet {
            UserDefaults.standard.set(showLiveLyricInPill, forKey: Keys.liveLyricPill)
            stateMachine.showLiveLyricInPill = showLiveLyricInPill
            stateMachine.send(
                .lyricLineAvailable(currentLyricText != nil),
                hasActiveMedia: hasActiveMedia,
                hasCurrentLyricLine: currentLyricText != nil
            )
        }
    }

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
    var currentLyricText: String? {
        guard let lines = lyricsResult?.syncedLines,
              let idx = activeLyricLineIndex,
              idx < lines.count,
              !lines[idx].text.isEmpty else {
            return nil
        }
        return lines[idx].text
    }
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
        static let liveLyricPill = "mobby.showLiveLyricInPill"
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
        if defaults.object(forKey: Keys.liveLyricPill) == nil {
            self.showLiveLyricInPill = true
        } else {
            self.showLiveLyricInPill = defaults.bool(forKey: Keys.liveLyricPill)
        }
        self.useDarkFrostedFallback = defaults.bool(forKey: Keys.darkFrostedFallback)
        self.stateMachine = MobbyStateMachine(initial: .hidden, showLiveLyricInPill: self.showLiveLyricInPill)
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
            stateMachine.send(.userCollapsed, hasActiveMedia: hasActiveMedia, hasCurrentLyricLine: currentLyricText != nil)
        } else {
            expandedDisplayID = displayID
            isExpanded = true
            stateMachine.send(.userToggledExpand, hasActiveMedia: hasActiveMedia, hasCurrentLyricLine: currentLyricText != nil)
        }
        onExpandStateChanged?()
    }

    func collapse() {
        guard isExpanded else { return }
        isExpanded = false
        expandedDisplayID = nil
        stateMachine.send(.userCollapsed, hasActiveMedia: hasActiveMedia, hasCurrentLyricLine: currentLyricText != nil)
        onExpandStateChanged?()
    }

    func setLockState(_ locked: Bool) {
        isLocked = locked
        if locked {
            stateMachine.send(
                .screenLocked(lockWidgetEnabled: isLockScreenWidgetEnabled, hasMedia: hasActiveMedia),
                hasActiveMedia: hasActiveMedia,
                hasCurrentLyricLine: currentLyricText != nil
            )
        } else {
            stateMachine.send(
                .screenUnlocked,
                hasActiveMedia: hasActiveMedia,
                hasCurrentLyricLine: currentLyricText != nil
            )
        }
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
            artworkPalette = ColorPaletteExtractor.defaultPalette
            nextLyricTimerTask?.cancel()
            stateMachine.send(.mediaCleared, hasActiveMedia: false, hasCurrentLyricLine: false)
            if hadMedia { onExpandStateChanged?() }
            return
        }

        let trackChanged = (lastTrackKey != snapshot.track.cacheKey)
        clock.anchor(to: snapshot, userOffset: trackChanged ? nil : lyricsOffset)

        if trackChanged {
            lastTrackKey = snapshot.track.cacheKey
            // Release prior image buffer promptly to avoid memory spikes (Atoll #791).
            activeArtwork = nil
            artworkPalette = ColorPaletteExtractor.defaultPalette
            lyricsResult = nil
            activeLyricLineIndex = nil
            stateMachine.send(.mediaActivated(hasSyncedLyric: false), hasActiveMedia: true, hasCurrentLyricLine: false)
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
            self?.artworkPalette = ColorPaletteExtractor.extractPalette(from: image)
        }
    }

    private func loadArtwork(url: URL, key: String) {
        artworkLoadTask?.cancel()
        artworkLoadTask = Task { [weak self] in
            let image = await ArtworkPipeline.shared.image(from: url, key: key, maxPixelSize: 512)
            guard !Task.isCancelled, self?.lastTrackKey == key else { return }
            self?.activeArtwork = image
            self?.artworkPalette = ColorPaletteExtractor.extractPalette(from: image)
        }
    }

    /// Single next-line OS timer (~0% idle CPU) instead of 60 Hz lyric polling.
    private func rescheduleNextLyricBoundary() {
        nextLyricTimerTask?.cancel()
        guard let lines = lyricsResult?.syncedLines, !lines.isEmpty else {
            activeLyricLineIndex = nil
            stateMachine.send(.lyricLineAvailable(false), hasActiveMedia: hasActiveMedia, hasCurrentLyricLine: false)
            return
        }

        let pos = clock.lyricPosition()
        activeLyricLineIndex = PlaybackClock.activeLineIndex(in: lines, at: pos)
        stateMachine.send(.lyricLineAvailable(currentLyricText != nil), hasActiveMedia: hasActiveMedia, hasCurrentLyricLine: currentLyricText != nil)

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
