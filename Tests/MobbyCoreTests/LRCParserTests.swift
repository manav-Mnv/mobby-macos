import XCTest
@testable import MobbyCore

final class LRCParserTests: XCTestCase {
    func testParsesCentisecondAndMillisecondAndMultiTimestamp() {
        let raw = """
        [ar:Artist]
        [ti:Track]
        [00:10.50]First line
        [00:15.250][01:02.00]Repeated chorus
        [00:20.00]Second line
        """
        let lines = LRCParser.parse(raw)
        XCTAssertEqual(lines.count, 4)
        XCTAssertEqual(lines[0].text, "First line")
        XCTAssertEqual(lines[0].timestamp, 10.5, accuracy: 0.001)
        XCTAssertEqual(lines[1].text, "Repeated chorus")
        XCTAssertEqual(lines[1].timestamp, 15.25, accuracy: 0.001)
        XCTAssertEqual(lines[2].text, "Second line")
        XCTAssertEqual(lines[3].text, "Repeated chorus")
        XCTAssertEqual(lines[3].timestamp, 62.0, accuracy: 0.001)
        XCTAssertTrue(LRCParser.containsValidSyncedTimestamps(raw))
    }

    func testRejectsPlainTextOrHeaderOnlyMetadata() {
        XCTAssertFalse(LRCParser.containsValidSyncedTimestamps("[ar:Only Header]\n[ti:No Lyrics]"))
        XCTAssertFalse(LRCParser.containsValidSyncedTimestamps("Plain line one\nPlain line two"))
    }
}
