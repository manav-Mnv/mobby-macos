import XCTest
@testable import MobbyCore

final class TrackNormalizerTests: XCTestCase {
    func testStripsRemasterAndFeaturedTags() {
        let track = TrackMetadata(
            title: "Time - 2011 Remastered Version (feat. Example)",
            artist: "Pink Floyd, Someone Else",
            album: "The Dark Side of the Moon (Deluxe Edition)",
            duration: 425
        )
        let q = TrackNormalizer.normalize(track)
        XCTAssertEqual(q.title, "Time")
        XCTAssertEqual(q.primaryArtist, "Pink Floyd")
        XCTAssertEqual(q.album, "The Dark Side of the Moon")
        XCTAssertEqual(q.durationSeconds, 425)
        XCTAssertFalse(q.flags.isLive)
        XCTAssertFalse(q.flags.isRemix)
    }

    func testYouTubeTopicAndArtistTitleSplit() {
        let track = TrackMetadata(
            title: "Daft Punk - One More Time (Official Video)",
            artist: "YouTube",
            duration: 320
        )
        let q = TrackNormalizer.normalize(track)
        XCTAssertEqual(q.primaryArtist, "Daft Punk")
        XCTAssertEqual(q.title, "One More Time")
    }

    func testPreservesSemanticEditionFlags() {
        let track = TrackMetadata(
            title: "Creep (Acoustic) - Live at Reading",
            artist: "Radiohead - Topic",
            duration: 240
        )
        let q = TrackNormalizer.normalize(track)
        XCTAssertEqual(q.primaryArtist, "Radiohead")
        XCTAssertTrue(q.flags.isAcoustic)
        XCTAssertTrue(q.flags.isLive)
    }
}
