import Foundation

/// DTO returned by LRCLIB `/api/get` and `/api/search`.
public struct LRCLIBRecord: Codable, Equatable, Sendable {
    public let id: Int?
    public let trackName: String?
    public let artistName: String?
    public let albumName: String?
    public let duration: Double?
    public let instrumental: Bool?
    public let plainLyrics: String?
    public let syncedLyrics: String?

    public init(
        id: Int? = nil,
        trackName: String? = nil,
        artistName: String? = nil,
        albumName: String? = nil,
        duration: Double? = nil,
        instrumental: Bool? = nil,
        plainLyrics: String? = nil,
        syncedLyrics: String? = nil
    ) {
        self.id = id
        self.trackName = trackName
        self.artistName = artistName
        self.albumName = albumName
        self.duration = duration
        self.instrumental = instrumental
        self.plainLyrics = plainLyrics
        self.syncedLyrics = syncedLyrics
    }
}

/// Pure, unit-testable candidate scoring engine implementing Mobby's multi-stage LRCLIB heuristics.
public enum LRCLIBScorer {
    public static func selectBestCandidate(
        from candidates: [LRCLIBRecord],
        for query: NormalizedTrackQuery
    ) -> (record: LRCLIBRecord, syncedLines: [LyricLine])? {
        var bestSynced: (record: LRCLIBRecord, lines: [LyricLine], score: Double)?
        var bestPlain: (record: LRCLIBRecord, score: Double)?

        let queryTitleTokens = TrackNormalizer.wordTokens(from: query.title)
        let queryArtistTokens = TrackNormalizer.wordTokens(from: query.primaryArtist)
        let queryAlbumLower = query.album.lowercased()

        for candidate in candidates {
            guard let candidateTitle = candidate.trackName,
                  let candidateArtist = candidate.artistName else {
                continue
            }

            // Reject instrumental entries if user is querying vocal track (handled separately if exact).
            let candidateDuration = candidate.duration
            var score = 0.0

            // 1. Duration proximity gate (hard reject > 10s when both durations known).
            if let qDur = query.durationSeconds, let cDur = candidateDuration, cDur > 0 {
                let delta = abs(Double(qDur) - cDur)
                if delta > 10.0 {
                    continue
                } else if delta <= 2.0 {
                    score += 50.0
                } else if delta <= 5.0 {
                    score += 35.0 - (delta - 2.0) * 6.0
                } else {
                    score += 17.0 - (delta - 5.0) * 4.0
                }
            } else {
                score += 10.0
            }

            // 2. Primary artist agreement.
            let candidateArtistTokens = TrackNormalizer.wordTokens(from: candidateArtist)
            let artistOverlap = overlapRatio(queryArtistTokens, candidateArtistTokens)
            if !queryArtistTokens.isEmpty && artistOverlap < 0.5 {
                continue
            }
            score += artistOverlap * 25.0

            // 3. Title word overlap >= 50% + excess character penalty.
            let candidateTitleTokens = TrackNormalizer.wordTokens(from: candidateTitle)
            let titleOverlap = overlapRatio(queryTitleTokens, candidateTitleTokens)
            if !queryTitleTokens.isEmpty && titleOverlap < 0.5 {
                continue
            }
            score += titleOverlap * 30.0
            let excessChars = max(0, candidateTitle.count - query.title.count)
            score -= Double(excessChars) * 0.5

            // 4. Album match bonus.
            if !queryAlbumLower.isEmpty,
               let cAlbum = candidate.albumName?.lowercased(),
               !cAlbum.isEmpty,
               cAlbum == queryAlbumLower || cAlbum.contains(queryAlbumLower) || queryAlbumLower.contains(cAlbum) {
                score += 8.0
            }

            // 5. Semantic edition consistency (avoid Live/Remix/Clean mismatch).
            let candidateLower = "\(candidateTitle) \(candidate.albumName ?? "")".lowercased()
            if query.flags.isLive != candidateLower.contains("live") {
                score -= 18.0
            }
            if query.flags.isRemix != candidateLower.contains("remix") {
                score -= 15.0
            }
            if query.flags.isAcoustic != candidateLower.contains("acoustic") {
                score -= 12.0
            }
            if query.flags.isClean && !candidateLower.contains("clean") {
                score -= 5.0
            } else if !query.flags.isClean && candidateLower.contains("clean") {
                score -= 6.0
            }

            // 6. Validate synced LRC timestamps strictly.
            if let synced = candidate.syncedLyrics, LRCParser.containsValidSyncedTimestamps(synced) {
                let parsed = LRCParser.parse(synced)
                let syncedScore = score + 20.0
                if bestSynced == nil || syncedScore > bestSynced!.score {
                    bestSynced = (candidate, parsed, syncedScore)
                }
            } else if let plain = candidate.plainLyrics,
                      !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if bestPlain == nil || score > bestPlain!.score {
                    bestPlain = (candidate, score)
                }
            }
        }

        if let bestSynced {
            return (bestSynced.record, bestSynced.lines)
        }
        if let bestPlain {
            return (bestPlain.record, [])
        }
        return nil
    }

    private static func overlapRatio(_ queryTokens: Set<String>, _ candidateTokens: Set<String>) -> Double {
        guard !queryTokens.isEmpty else { return 1.0 }
        let matched = queryTokens.intersection(candidateTokens).count
        return Double(matched) / Double(queryTokens.count)
    }
}

/// Zero-key, privacy-preserving LRCLIB client implementing sequential lookup with
/// `Lrclib-App-Id` identification and `Retry-After` jittered exponential backoff.
public actor LRCLIBClient: LyricProvider {
    public nonisolated let providerName = "LRCLIB"
    public static let defaultBaseURL = URL(string: "https://lrclib.net")!
    public let baseURL: URL
    public let appId: String
    private let session: URLSession
    private let maxRetries: Int

    public init(
        appId: String = "Mobby/0.1.0 (https://github.com/manav-Mnv/mobby-macos)",
        baseURL: URL = LRCLIBClient.defaultBaseURL,
        session: URLSession = .shared,
        maxRetries: Int = 2
    ) {
        self.appId = appId
        self.baseURL = baseURL
        self.session = session
        self.maxRetries = maxRetries
    }

    /// Runs Stages 1 -> 2 -> 3 sequentially without hammering LRCLIB.
    public func fetchLyrics(for track: TrackMetadata) async throws -> LyricsResult {
        let normalized = TrackNormalizer.normalize(track)

        // Stage 1: Exact /api/get using raw metadata (preserves exact remaster matches).
        if let rawHit = try await getExact(
            trackName: track.title,
            artistName: track.artist,
            albumName: track.album,
            duration: normalized.durationSeconds
        ) {
            let result = makeResult(from: rawHit, track: track, source: .lrclibExact)
            if result.hasSyncedLyrics || result.isInstrumental {
                return result
            }
        }

        // Stage 2: Exact /api/get with normalized metadata (if meaningfully changed).
        let changed = normalized.title.caseInsensitiveCompare(track.title) != .orderedSame
            || normalized.primaryArtist.caseInsensitiveCompare(track.artist) != .orderedSame
        if changed,
           let normHit = try await getExact(
               trackName: normalized.title,
               artistName: normalized.primaryArtist,
               albumName: normalized.album,
               duration: normalized.durationSeconds
           ) {
            let result = makeResult(from: normHit, track: track, source: .lrclibExact)
            if result.hasSyncedLyrics || result.isInstrumental {
                return result
            }
        }

        // Stage 3: /api/search candidate scoring (max 20 results).
        let candidates = try await search(
            trackName: normalized.title,
            artistName: normalized.primaryArtist
        )
        if let best = LRCLIBScorer.selectBestCandidate(from: candidates, for: normalized) {
            if !best.syncedLines.isEmpty {
                return LyricsResult(
                    cacheKey: track.cacheKey,
                    trackName: best.record.trackName ?? track.title,
                    artistName: best.record.artistName ?? track.artist,
                    albumName: best.record.albumName,
                    duration: best.record.duration,
                    syncedLines: best.syncedLines,
                    plainLyrics: best.record.plainLyrics,
                    isInstrumental: best.record.instrumental ?? false,
                    source: .lrclibSearch
                )
            } else if let plain = best.record.plainLyrics,
                      !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return LyricsResult(
                    cacheKey: track.cacheKey,
                    trackName: best.record.trackName ?? track.title,
                    artistName: best.record.artistName ?? track.artist,
                    albumName: best.record.albumName,
                    duration: best.record.duration,
                    syncedLines: [],
                    plainLyrics: plain,
                    isInstrumental: best.record.instrumental ?? false,
                    source: .plainFallback
                )
            }
        }

        return .miss(for: track)
    }

    // MARK: - HTTP Endpoints

    private func getExact(
        trackName: String,
        artistName: String,
        albumName: String,
        duration: Int?
    ) async throws -> LRCLIBRecord? {
        var components = URLComponents(url: baseURL.appendingPathComponent("api/get"), resolvingAgainstBaseURL: false)
        var items: [URLQueryItem] = [
            URLQueryItem(name: "track_name", value: trackName),
            URLQueryItem(name: "artist_name", value: artistName)
        ]
        if !albumName.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: albumName))
        }
        if let duration, (1...3600).contains(duration) {
            items.append(URLQueryItem(name: "duration", value: String(duration)))
        }
        components?.queryItems = items

        guard let url = components?.url else { throw LyricsError.invalidURL }
        guard let data = try await performGET(url: url, allow404AsNil: true) else {
            return nil
        }
        guard let record = try? JSONDecoder().decode(LRCLIBRecord.self, from: data) else {
            throw LyricsError.decodingFailed
        }
        return record
    }

    private func search(trackName: String, artistName: String) async throws -> [LRCLIBRecord] {
        var components = URLComponents(url: baseURL.appendingPathComponent("api/search"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: trackName),
            URLQueryItem(name: "artist_name", value: artistName)
        ]
        guard let url = components?.url else { throw LyricsError.invalidURL }
        let data = try await performGET(url: url, allow404AsNil: true) ?? Data("[]".utf8)
        var results = (try? JSONDecoder().decode([LRCLIBRecord].self, from: data)) ?? []

        // Fallback to combined free-text query `q=` if structured search returned nothing.
        if results.isEmpty {
            var qComponents = URLComponents(url: baseURL.appendingPathComponent("api/search"), resolvingAgainstBaseURL: false)
            qComponents?.queryItems = [
                URLQueryItem(name: "q", value: "\(artistName) \(trackName)".trimmingCharacters(in: .whitespaces))
            ]
            if let qURL = qComponents?.url,
               let qData = try await performGET(url: qURL, allow404AsNil: true) {
                results = (try? JSONDecoder().decode([LRCLIBRecord].self, from: qData)) ?? []
            }
        }
        return results
    }

    private func performGET(url: URL, allow404AsNil: Bool) async throws -> Data? {
        var attempt = 0
        while true {
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.timeoutInterval = 10
            request.setValue(appId, forHTTPHeaderField: "Lrclib-App-Id")
            request.setValue(appId, forHTTPHeaderField: "User-Agent")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw LyricsError.networkUnavailable
            }

            switch http.statusCode {
            case 200...299:
                return data
            case 404 where allow404AsNil:
                return nil
            case 429, 503:
                let retryAfter = Self.parseRetryAfter(from: http.value(forHTTPHeaderField: "Retry-After"))
                if attempt < maxRetries {
                    attempt += 1
                    let baseDelay = retryAfter ?? (pow(2.0, Double(attempt)) * 0.6)
                    let jitter = Double.random(in: 0.05...0.35)
                    let delayNanos = UInt64(min(15.0, baseDelay + jitter) * 1_000_000_000)
                    try await Task.sleep(nanoseconds: delayNanos)
                    continue
                }
                throw LyricsError.httpStatus(http.statusCode, retryAfter: retryAfter)
            default:
                throw LyricsError.httpStatus(http.statusCode, retryAfter: nil)
            }
        }
    }

    private func makeResult(from record: LRCLIBRecord, track: TrackMetadata, source: LyricsSource) -> LyricsResult {
        if record.instrumental == true {
            return .instrumental(for: track)
        }
        if let synced = record.syncedLyrics, LRCParser.containsValidSyncedTimestamps(synced) {
            return LyricsResult(
                cacheKey: track.cacheKey,
                trackName: record.trackName ?? track.title,
                artistName: record.artistName ?? track.artist,
                albumName: record.albumName,
                duration: record.duration,
                syncedLines: LRCParser.parse(synced),
                plainLyrics: record.plainLyrics,
                isInstrumental: false,
                source: source
            )
        }
        if let plain = record.plainLyrics,
           !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return LyricsResult(
                cacheKey: track.cacheKey,
                trackName: record.trackName ?? track.title,
                artistName: record.artistName ?? track.artist,
                albumName: record.albumName,
                duration: record.duration,
                syncedLines: [],
                plainLyrics: plain,
                isInstrumental: false,
                source: .plainFallback
            )
        }
        return .miss(for: track)
    }

    private static func parseRetryAfter(from header: String?) -> TimeInterval? {
        guard let header = header?.trimmingCharacters(in: .whitespacesAndNewlines), !header.isEmpty else {
            return nil
        }
        if let seconds = TimeInterval(header), seconds >= 0 {
            return seconds
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let date = formatter.date(from: header) {
            return max(0, date.timeIntervalSinceNow)
        }
        return nil
    }
}
