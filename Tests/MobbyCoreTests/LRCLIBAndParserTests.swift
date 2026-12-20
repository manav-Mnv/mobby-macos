import XCTest
@testable import MobbyCore

final class LRCLIBAndParserTests: XCTestCase {
    func testScorerRejectsLargeDurationMismatchAndPrefersSynced() {
        let query = TrackNormalizer.normalize(
            TrackMetadata(title: "Yellow", artist: "Coldplay", album: "Parachutes", duration: 269)
        )
        let candidates = [
            LRCLIBRecord(
                id: 1,
                trackName: "Yellow",
                artistName: "Coldplay",
                albumName: "Parachutes",
                duration: 295, // >10s off -> rejected
                syncedLyrics: "[00:01.00]Wrong\n[00:05.00]Timing"
            ),
            LRCLIBRecord(
                id: 2,
                trackName: "Yellow",
                artistName: "Coldplay",
                albumName: "Parachutes",
                duration: 269,
                plainLyrics: "Look at the stars"
            ),
            LRCLIBRecord(
                id: 3,
                trackName: "Yellow",
                artistName: "Coldplay",
                albumName: "Parachutes",
                duration: 270,
                syncedLyrics: "[00:35.00]Look at the stars\n[00:38.50]Look how they shine for you"
            )
        ]

        let best = LRCLIBScorer.selectBestCandidate(from: candidates, for: query)
        XCTAssertEqual(best?.record.id, 3)
        XCTAssertEqual(best?.syncedLines.count, 2)
    }

    func testMediaRemoteDiffLineMergesWithPreviousSnapshot() {
        let initialLine = """
        {"type":"data","diff":false,"payload":{"bundleIdentifier":"com.spotify.client","title":"Nights","artist":"Frank Ocean","album":"Blonde","duration":307,"elapsedTime":12.5,"playing":true,"playbackRate":1.0}}
        """
        let first = MediaRemoteAdapterJSONParser.parseLine(initialLine, previous: nil, nowUptime: 100)
        XCTAssertEqual(first?.snapshot?.track.title, "Nights")
        XCTAssertEqual(first?.snapshot?.isPlaying, true)

        let diffLine = """
        {"type":"data","diff":true,"payload":{"playing":false,"elapsedTime":45.0}}
        """
        let second = MediaRemoteAdapterJSONParser.parseLine(diffLine, previous: first?.snapshot, nowUptime: 110)
        XCTAssertEqual(second?.snapshot?.track.title, "Nights")
        XCTAssertEqual(second?.snapshot?.source, .spotify)
        XCTAssertEqual(second?.snapshot?.isPlaying, false)
        XCTAssertEqual(second?.snapshot?.elapsedTime ?? 0, 45.0, accuracy: 0.01)
    }
}
