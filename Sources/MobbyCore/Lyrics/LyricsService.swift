import Foundation

/// High-level lyrics orchestrator combining Stage 0 atomic disk cache,
/// instrumental short-circuiting, LRCLIB fetching, and per-track timing offsets.
public actor LyricsService {
    private let cache: LyricsDiskCache
    private let client: LRCLIBClient

    public init(cache: LyricsDiskCache = LyricsDiskCache(), client: LRCLIBClient = LRCLIBClient()) {
        self.cache = cache
        self.client = client
    }

    public func lyrics(for track: TrackMetadata, forceRefresh: Bool = false) async -> (result: LyricsResult, offset: TimeInterval) {
        let key = track.cacheKey
        let savedOffset = await cache.timingOffset(for: key)

        if !forceRefresh {
            if let cached = await cache.load(for: key) {
                return (cached, savedOffset)
            }
            let normalized = TrackNormalizer.normalize(track)
            if normalized.flags.isInstrumental {
                let instrumental = LyricsResult.instrumental(for: track)
                await cache.save(instrumental)
                return (instrumental, savedOffset)
            }
        } else {
            await cache.remove(for: key)
        }

        do {
            let fetched = try await client.fetchLyrics(for: track)
            await cache.save(fetched)
            return (fetched, savedOffset)
        } catch {
            // Do not cache transient network/429/503 errors as 404 misses.
            return (.miss(for: track), savedOffset)
        }
    }

    public func nudgeOffset(by delta: TimeInterval, for cacheKey: String) async -> TimeInterval {
        let current = await cache.timingOffset(for: cacheKey)
        let updated = max(-30.0, min(30.0, (current + delta * 1000).rounded() / 1000))
        await cache.setTimingOffset(updated, for: cacheKey)
        return updated
    }

    public func resetOffset(for cacheKey: String) async -> TimeInterval {
        await cache.setTimingOffset(0, for: cacheKey)
        return 0
    }
}
