import Foundation

/// Individual word cue parsed from Enhanced LRC (`<mm:ss.xx>word`), enabling
/// low-CPU word-by-word highlighting & HDR sustained-note glow.
public struct LyricWord: Equatable, Hashable, Codable, Sendable, Identifiable {
    public var id: Int { index }
    public let index: Int
    public let startTime: TimeInterval
    public let endTime: TimeInterval?
    public let text: String

    /// Sustained notes (>= 1.2s) qualify for subtle HDR glow highlighting (LyricsX-Next pattern).
    public var isSustainedNote: Bool {
        guard let endTime else { return false }
        return (endTime - startTime) >= 1.2
    }

    public init(index: Int, startTime: TimeInterval, endTime: TimeInterval? = nil, text: String) {
        self.index = index
        self.startTime = max(0, startTime)
        self.endTime = endTime.map { max(startTime, $0) }
        self.text = text
    }
}

public struct LyricLine: Equatable, Hashable, Codable, Sendable, Identifiable {
    public var id: Int { index }
    public let index: Int
    public let timestamp: TimeInterval
    public let text: String
    public let words: [LyricWord]

    public var hasWordTimings: Bool { !words.isEmpty }

    public init(index: Int, timestamp: TimeInterval, text: String, words: [LyricWord] = []) {
        self.index = index
        self.timestamp = max(0, timestamp)
        self.text = text
        self.words = words
    }
}

public enum LyricsSource: String, Codable, Sendable {
    case lrclibExact = "LRCLIB Exact"
    case lrclibSearch = "LRCLIB Search"
    case plainFallback = "Plain Lyrics"
    case instrumental = "Instrumental"
    case notFound = "Not Found"
}

public struct LyricsResult: Equatable, Codable, Sendable {
    public let cacheKey: String
    public let trackName: String
    public let artistName: String
    public let albumName: String?
    public let duration: TimeInterval?
    public let syncedLines: [LyricLine]
    public let plainLyrics: String?
    public let isInstrumental: Bool
    public let source: LyricsSource
    public let cachedAt: Date

    public var hasSyncedLyrics: Bool { !syncedLines.isEmpty }
    public var hasPlainLyrics: Bool {
        guard let plainLyrics else { return false }
        return !plainLyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(
        cacheKey: String,
        trackName: String,
        artistName: String,
        albumName: String? = nil,
        duration: TimeInterval? = nil,
        syncedLines: [LyricLine] = [],
        plainLyrics: String? = nil,
        isInstrumental: Bool = false,
        source: LyricsSource,
        cachedAt: Date = Date()
    ) {
        self.cacheKey = cacheKey
        self.trackName = trackName
        self.artistName = artistName
        self.albumName = albumName
        self.duration = duration
        self.syncedLines = syncedLines
        self.plainLyrics = plainLyrics
        self.isInstrumental = isInstrumental
        self.source = source
        self.cachedAt = cachedAt
    }

    public static func miss(for track: TrackMetadata, cachedAt: Date = Date()) -> LyricsResult {
        LyricsResult(
            cacheKey: track.cacheKey,
            trackName: track.title,
            artistName: track.artist,
            albumName: track.album.isEmpty ? nil : track.album,
            duration: track.duration > 0 ? track.duration : nil,
            source: .notFound,
            cachedAt: cachedAt
        )
    }

    public static func instrumental(for track: TrackMetadata, cachedAt: Date = Date()) -> LyricsResult {
        LyricsResult(
            cacheKey: track.cacheKey,
            trackName: track.title,
            artistName: track.artist,
            albumName: track.album.isEmpty ? nil : track.album,
            duration: track.duration > 0 ? track.duration : nil,
            isInstrumental: true,
            source: .instrumental,
            cachedAt: cachedAt
        )
    }
}

public enum LyricsError: Error, Equatable, Sendable {
    case invalidURL
    case httpStatus(Int, retryAfter: TimeInterval?)
    case decodingFailed
    case networkUnavailable
}
