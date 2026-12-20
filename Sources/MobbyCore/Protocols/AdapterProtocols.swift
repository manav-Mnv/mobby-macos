import Foundation

/// Layer 1 (Bottom) isolated contracts keeping OSS adapters decoupled from Mobby Core.

/// Primary media source contract (implemented by `MediaRemoteAdapterBackend` & `AppleScriptMediaBackend`).
public typealias MediaSourceProtocol = MediaBackend

/// Lyrics provider contract (implemented by `LRCLIBClient` adapter; NetEase scrapers explicitly excluded).
public protocol LyricProvider: Sendable {
    var providerName: String { get }
    func fetchLyrics(for track: TrackMetadata) async throws -> LyricsResult
}

/// Real-time audio spectrum snapshot (normalized magnitudes `0.0...1.0`).
public struct AudioSpectrumFrame: Equatable, Sendable {
    public let bins: [Float]
    public let rmsLevel: Float
    public let isLiveCapture: Bool

    public init(bins: [Float], rmsLevel: Float, isLiveCapture: Bool) {
        self.bins = bins
        self.rmsLevel = max(0, min(1, rmsLevel))
        self.isLiveCapture = isLiveCapture
    }

    public static let silent = AudioSpectrumFrame(bins: Array(repeating: 0, count: 16), rmsLevel: 0, isLiveCapture: false)
}

/// Zero-driver audio spectrum capture contract (adapted for `edespino/mac-visualizer`, Apache-2.0).
public protocol AudioSpectrumSource: AnyObject, Sendable {
    var isAvailable: Bool { get }
    func start(binCount: Int, onFrame: @escaping @Sendable (AudioSpectrumFrame) -> Void)
    func stop()
}
