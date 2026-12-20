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
    private static let offsetRegex = try! NSRegularExpression(
        pattern: #"^\[offset:\s*([+-]?\d+)\s*\]$"#,
        options: [.caseInsensitive]
    )

    public static func parse(_ rawLRC: String) -> [LyricLine] {
        var offsetSeconds: TimeInterval = 0
        var entries: [(timestamp: TimeInterval, text: String)] = []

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
            let lyricText = String(trimmed[lastEnd...]).trimmingCharacters(in: .whitespaces)

            for match in matches {
                guard let minRange = Range(match.range(at: 1), in: trimmed),
                      let secRange = Range(match.range(at: 2), in: trimmed),
                      let minutes = Double(trimmed[minRange]),
                      let seconds = Double(trimmed[secRange]) else {
                    continue
                }

                var fractional: Double = 0
                if match.range(at: 3).location != NSNotFound,
                   let fracRange = Range(match.range(at: 3), in: trimmed) {
                    let fracString = String(trimmed[fracRange])
                    if let fracVal = Double(fracString) {
                        switch fracString.count {
                        case 1: fractional = fracVal / 10.0
                        case 2: fractional = fracVal / 100.0
                        default: fractional = fracVal / 1000.0
                        }
                    }
                }

                let rawTime = minutes * 60.0 + seconds + fractional + offsetSeconds
                entries.append((timestamp: max(0, rawTime), text: lyricText))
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
            LyricLine(index: idx, timestamp: item.element.timestamp, text: item.element.text)
        }
    }

    /// Returns true if the input contains at least two valid `[mm:ss...]` lyric cues.
    public static func containsValidSyncedTimestamps(_ rawLRC: String) -> Bool {
        let parsed = parse(rawLRC)
        return parsed.count >= 2 && parsed.contains { !$0.text.isEmpty }
    }
}
