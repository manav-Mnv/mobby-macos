import Foundation

/// Preserved semantic edition markers so studio tracks aren't mismatched onto live/remix/clean variants.
public struct TrackEditionFlags: Equatable, Hashable, Sendable {
    public let isLive: Bool
    public let isAcoustic: Bool
    public let isRemix: Bool
    public let isClean: Bool
    public let isInstrumental: Bool

    public init(
        isLive: Bool = false,
        isAcoustic: Bool = false,
        isRemix: Bool = false,
        isClean: Bool = false,
        isInstrumental: Bool = false
    ) {
        self.isLive = isLive
        self.isAcoustic = isAcoustic
        self.isRemix = isRemix
        self.isClean = isClean
        self.isInstrumental = isInstrumental
    }
}

public struct NormalizedTrackQuery: Equatable, Sendable {
    public let rawTitle: String
    public let rawArtist: String
    public let rawAlbum: String
    public let title: String
    public let primaryArtist: String
    public let album: String
    public let durationSeconds: Int?
    public let flags: TrackEditionFlags

    public init(
        rawTitle: String,
        rawArtist: String,
        rawAlbum: String,
        title: String,
        primaryArtist: String,
        album: String,
        durationSeconds: Int?,
        flags: TrackEditionFlags
    ) {
        self.rawTitle = rawTitle
        self.rawArtist = rawArtist
        self.rawAlbum = rawAlbum
        self.title = title
        self.primaryArtist = primaryArtist
        self.album = album
        self.durationSeconds = durationSeconds
        self.flags = flags
    }
}

/// Deterministic Unicode NFKC + regex metadata normalization for LRCLIB lookups.
public enum TrackNormalizer {
    private static let trailingNoisePatterns: [String] = [
        // Remaster / Edition / Deluxe / Anniversary suffixes after dash
        #"\s*[-–—]\s*(?:\d{4}\s+)?(?:remaster(?:ed)?(?:\s+\d{4})?|digital(?:ly)?\s+remaster(?:ed)?|radio\s+edit|single\s+version|album\s+version|original\s+mix|deluxe(?:\s+edition)?|expanded(?:\s+edition)?|special(?:\s+edition)?|bonus\s+track|explicit|mono|stereo)\b.*$"#,
        // Bracketed / parenthesized remaster, explicit, video tags
        #"\s*[\(\[]\s*(?:\d{4}\s+)?(?:remaster(?:ed)?(?:\s+\d{4})?|digital(?:ly)?\s+remaster(?:ed)?|official\s+(?:music\s+)?video|official\s+audio|official\s+lyric(?:s)?\s+video|lyric(?:s)?\s+video|audio|video|hd|4k|hq|mv|explicit|clean(?:\s+version)?|deluxe(?:\s+edition)?|expanded(?:\s+edition)?|bonus\s+track|mono|stereo|radio\s+edit|single\s+version|album\s+version)\s*[\)\]]"#,
        // Featured artist clauses inside title
        #"\s*[\(\[]\s*(?:feat\.?|ft\.?|featuring|with)\s+[^\)\]]+[\)\]]"#,
        #"\s+(?:feat\.?|ft\.?|featuring)\s+.*$"#
    ]

    private static let artistChannelSuffixPatterns: [String] = [
        #"\s*-\s*Topic$"#,
        #"\s*VEVO$"#,
        #"\s*Official\s+Artist\s+Channel$"#,
        #"\s*Official$"#
    ]

    public static func normalize(_ track: TrackMetadata) -> NormalizedTrackQuery {
        var title = track.title.precomposedStringWithCompatibilityMapping
        var artist = track.artist.precomposedStringWithCompatibilityMapping
        var album = track.album.precomposedStringWithCompatibilityMapping

        // Split YouTube-style "Artist - Title" when browser emits a site name as artist.
        let loweredArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if isGenericSiteArtist(loweredArtist), let split = splitArtistTitle(from: title) {
            artist = split.artist
            title = split.title
        }

        let flags = extractFlags(from: title, album: album, isInstrumentalHint: track.isInstrumentalHint)

        for pattern in trailingNoisePatterns {
            title = replacingRegex(in: title, pattern: pattern, with: "")
        }

        for pattern in artistChannelSuffixPatterns {
            artist = replacingRegex(in: artist, pattern: pattern, with: "")
        }
        artist = extractPrimaryArtist(from: artist)

        for pattern in trailingNoisePatterns.prefix(2) {
            album = replacingRegex(in: album, pattern: pattern, with: "")
        }

        title = collapseWhitespace(title)
        artist = collapseWhitespace(artist)
        album = collapseWhitespace(album)

        // Fallback if aggressive regex emptied the string.
        if title.isEmpty { title = collapseWhitespace(track.title) }
        if artist.isEmpty { artist = collapseWhitespace(track.artist) }

        let roundedDuration = Int(track.duration.rounded())
        let validDuration = (1...3600).contains(roundedDuration) ? roundedDuration : nil

        return NormalizedTrackQuery(
            rawTitle: track.title,
            rawArtist: track.artist,
            rawAlbum: track.album,
            title: title,
            primaryArtist: artist,
            album: album,
            durationSeconds: validDuration,
            flags: flags
        )
    }

    /// Extracts significant lowercase alphanumeric word tokens for candidate overlap scoring.
    public static func wordTokens(from text: String) -> Set<String> {
        let normalized = text
            .precomposedStringWithCompatibilityMapping
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let components = normalized.components(separatedBy: CharacterSet.alphanumerics.inverted)
        return Set(components.filter { !$0.isEmpty })
    }

    private static func extractFlags(from title: String, album: String, isInstrumentalHint: Bool) -> TrackEditionFlags {
        let combined = "\(title) \(album)".lowercased()
        return TrackEditionFlags(
            isLive: matchesRegex(combined, #"\b(?:live(?:\s+at|\s+from|\s+in|\s+on)?|concert)\b"#),
            isAcoustic: matchesRegex(combined, #"\bacoustic\b"#),
            isRemix: matchesRegex(combined, #"\bremix\b"#),
            isClean: matchesRegex(combined, #"\bclean(?:\s+version|\s+edit)?\b"#),
            isInstrumental: isInstrumentalHint || matchesRegex(title.lowercased(), #"\b(?:instrumental|karaoke\s+version)\b"#)
        )
    }

    private static func extractPrimaryArtist(from raw: String) -> String {
        let delimiters = [" feat. ", " ft. ", " featuring ", ", ", " & ", " x ", " X ", "; ", " / "]
        var candidate = raw
        for delimiter in delimiters {
            if let range = candidate.range(of: delimiter, options: [.caseInsensitive]) {
                let prefix = String(candidate[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !prefix.isEmpty {
                    candidate = prefix
                }
            }
        }
        return candidate
    }

    private static func isGenericSiteArtist(_ lowered: String) -> Bool {
        let sites: Set<String> = [
            "youtube", "youtube music", "soundcloud", "safari", "chrome", "google chrome", "arc", "firefox", "web"
        ]
        return lowered.isEmpty || sites.contains(lowered)
    }

    private static func splitArtistTitle(from rawTitle: String) -> (artist: String, title: String)? {
        for sep in [" - ", " – ", " — "] {
            let parts = rawTitle.components(separatedBy: sep)
            if parts.count >= 2 {
                let a = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let t = parts.dropFirst().joined(separator: sep).trimmingCharacters(in: .whitespacesAndNewlines)
                if !a.isEmpty, !t.isEmpty {
                    return (a, t)
                }
            }
        }
        return nil
    }

    private static func replacingRegex(in text: String, pattern: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: replacement)
    }

    private static func matchesRegex(_ text: String, _ pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return false
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }

    private static func collapseWhitespace(_ text: String) -> String {
        text
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
