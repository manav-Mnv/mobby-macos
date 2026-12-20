import XCTest
@testable import MobbyCore

final class DesignTokensTests: XCTestCase {
    func testDefaultTokensMatchDynamicNotchAndWCAGTargets() {
        let tokens = MobbyDesignTokens.default
        XCTAssertEqual(tokens.motion.springDamping, 0.80, accuracy: 0.001)
        XCTAssertEqual(tokens.motion.hoverScale, 1.07, accuracy: 0.001)
        XCTAssertEqual(tokens.contrast.minTextRatio, 4.5, accuracy: 0.001)

        // White text on dark glass backdrop easily exceeds WCAG AA (4.5:1)
        let ratio = MobbyDesignTokens.contrastRatio(
            fg: (1.0, 1.0, 1.0),
            bg: (0.08, 0.09, 0.12)
        )
        XCTAssertGreaterThanOrEqual(ratio, tokens.contrast.minTextRatio)
    }

    func testParsesEnhancedWordByWordLRCAndSustainedNote() {
        let raw = """
        [00:10.00]<00:10.00>Hold <00:10.50>on <00:11.00>forever
        [00:13.00]<00:13.00>Next <00:13.40>line
        """
        let lines = LRCParser.parse(raw)
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasWordTimings)
        XCTAssertEqual(lines[0].words.count, 3)
        XCTAssertEqual(lines[0].words[0].text, "Hold ")
        XCTAssertEqual(lines[0].words[1].text, "on ")
        XCTAssertEqual(lines[0].words[2].text, "forever")
        // Verify JSON tokens round-trip cleanly
        let encoded = try? JSONEncoder().encode(MobbyDesignTokens.default)
        XCTAssertNotNil(encoded)
        let decoded = encoded.flatMap { try? JSONDecoder().decode(MobbyDesignTokens.self, from: $0) }
        XCTAssertEqual(decoded, MobbyDesignTokens.default)
    }

    func testSustainedNoteDetection() {
        let sustained = LyricWord(index: 0, startTime: 2.0, endTime: 3.8, text: "fly")
        let normal = LyricWord(index: 1, startTime: 3.8, endTime: 4.1, text: "away")
        XCTAssertTrue(sustained.isSustainedNote)
        XCTAssertFalse(normal.isSustainedNote)
    }
}
