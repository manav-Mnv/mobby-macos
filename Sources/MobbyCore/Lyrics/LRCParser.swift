import Foundation

/// Parses standard LRC synced lyrics supporting `[mm:ss.xx]`, `[mm:ss.xxx]`, `[mm:ss]`,
/// multiple timestamps per line, and `[offset:±ms]` header metadata.
///
/// Explicitly rejects plain text or metadata-only tags (`[ar:]`, `[ti:]`, etc.) so
/// unsynced content is never misclassified as synced lyrics.
public enum LRCParser {
    private static let timestampRegex = try! NSRegularExpression(
        pattern: #"\[(\d{1,3}):(\d{2})(?:\.(\d{1,3}))?\]"#,
        options: []
    )
    private static let wordTimestampRegex = try! NSRegularExpression(
        pattern: #"<(\d{1,3}):(\d{2})(?:\.(\d{1,3}))?>([^<]*)"#,
        options: []
    )
    private static let offsetRegex = try! NSRegularExpression(
        pattern: #"^\[offset:\s*([+-]?\d+)\s*\]$"#,
        options: [.caseInsensitive]
    )

    public static func parse(_ rawLRC: String) -> [LyricLine] {
        var offsetSeconds: TimeInterval = 0
        var entries: [(timestamp: TimeInterval, text: String, words: [LyricWord])] = []

        let rawLines = rawLRC.components(separatedBy: .newlines)
        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            // Check [offset:ms] metadata tag.
            let fullRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            if let offsetMatch = offsetRegex.firstMatch(in: trimmed, options: [], range: fullRange),
               let msRange = Range(offsetMatch.range(at: 1), in: trimmed),
               let ms = Double(trimmed[msRange]) {
                // Positive offset in LRC moves lyrics earlier (so subtract from timestamp).
                offsetSeconds = -(ms / 1000.0)
                continue
            }

            let matches = timestampRegex.matches(in: trimmed, options: [], range: fullRange)
            guard !matches.isEmpty else { continue }

            // Extract lyric text after the last timestamp tag on the line.
            guard let lastMatch = matches.last,
                  let lastEnd = Range(lastMatch.range, in: trimmed)?.upperBound else {
                continue
            }
            let rawPayload = String(trimmed[lastEnd...]).trimmingCharacters(in: .whitespaces)
            let parsedWords = parseEnhancedWords(from: rawPayload, offsetSeconds: offsetSeconds)
            let lyricText = parsedWords.isEmpty
                ? rawPayload
                : parsedWords.map(\.text).joined().trimmingCharacters(in: .whitespaces)

            for match in matches {
                guard let minRange = Range(match.range(at: 1), in: trimmed),
                      let secRange = Range(match.range(at: 2), in: trimmed),
                      let minutes = Double(trimmed[minRange]),
                      let seconds = Double(trimmed[secRange]) else {
                    continue
                }

                let fractional = parseFractional(match: match, groupIndex: 3, in: trimmed)
                let rawTime = minutes * 60.0 + seconds + fractional + offsetSeconds
                entries.append((timestamp: max(0, rawTime), text: lyricText, words: parsedWords))
            }
        }

        // Preserve order for equal timestamps using stable sort.
        let sorted = entries.enumerated().sorted { lhs, rhs in
            if lhs.element.timestamp == rhs.element.timestamp {
                return lhs.offset < rhs.offset
            }
            return lhs.element.timestamp < rhs.element.timestamp
        }

        return sorted.enumerated().map { idx, item in
            LyricLine(
                index: idx,
                timestamp: item.element.timestamp,
                text: item.element.text,
                words: item.element.words
            )
        }
    }

    private static func parseEnhancedWords(from payload: String, offsetSeconds: TimeInterval) -> [LyricWord] {
        guard payload.contains("<") else { return [] }
        let nsRange = NSRange(payload.startIndex..<payload.endIndex, in: payload)
        let matches = wordTimestampRegex.matches(in: payload, options: [], range: nsRange)
        guard !matches.isEmpty else { return [] }

        var rawItems: [(start: TimeInterval, text: String)] = []
        for match in matches {
            guard let minRange = Range(match.range(at: 1), in: payload),
                  let secRange = Range(match.range(at: 2), in: payload),
                  let textRange = Range(match.range(at: 4), in: payload),
                  let minutes = Double(payload[minRange]),
                  let seconds = Double(payload[secRange]) else {
                continue
            }
            let fractional = parseFractional(match: match, groupIndex: 3, in: payload)
            let start = max(0, minutes * 60.0 + seconds + fractional + offsetSeconds)
            let token = String(payload[textRange])
            if !token.trimmingCharacters(in: .whitespaces).isEmpty {
                rawItems.append((start: start, text: token))
            }
        }

        return rawItems.enumerated().map { idx, item in
            let nextStart = (idx + 1 < rawItems.count) ? rawItems[idx + 1].start : nil
            return LyricWord(index: idx, startTime: item.start, endTime: nextStart, text: item.text)
        }
    }

    private static func parseFractional(match: NSTextCheckingResult, groupIndex: Int, in source: String) -> Double {
        guard match.range(at: groupIndex).location != NSNotFound,
              let fracRange = Range(match.range(at: groupIndex), in: source) else {
            return 0
        }
        let fracString = String(source[fracRange])
        guard let fracVal = Double(fracString) else { return 0 }
        switch fracString.count {
        case 1: return fracVal / 10.0
        case 2: return fracVal / 100.0
        default: return fracVal / 1000.0
        }
    }

    /// Returns true if the input contains at least two valid `[mm:ss...]` lyric cues.
    public static func containsValidSyncedTimestamps(_ rawLRC: String) -> Bool {
        let parsed = parse(rawLRC)
        return parsed.count >= 2 && parsed.contains { !$0.text.isEmpty }
    }
}
