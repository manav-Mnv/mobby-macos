import Foundation

/// Atomic disk cache (write to temp file, then replace/rename) for lyrics hits,
/// negative 404 misses, and per-track manual timing offsets.
public actor LyricsDiskCache {
    public let baseDirectory: URL
    private let fileManager: FileManager
    private let missTTL: TimeInterval
    private let hitTTL: TimeInterval
    private var offsets: [String: TimeInterval] = [:]
    private var offsetsLoaded = false

    public init(
        baseDirectory: URL? = nil,
        fileManager: FileManager = .default,
        hitTTL: TimeInterval = 60 * 60 * 24 * 30, // 30 days
        missTTL: TimeInterval = 60 * 60 * 24 * 3   // 3 days
    ) {
        self.fileManager = fileManager
        self.hitTTL = hitTTL
        self.missTTL = missTTL
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            self.baseDirectory = caches.appendingPathComponent("app.mobby.macos/LyricsCache", isDirectory: true)
        }
    }

    public func load(for cacheKey: String) -> LyricsResult? {
        let url = fileURL(for: cacheKey)
        guard let data = try? Data(contentsOf: url),
              let result = try? JSONDecoder().decode(LyricsResult.self, from: data) else {
            return nil
        }

        let age = Date().timeIntervalSince(result.cachedAt)
        switch result.source {
        case .notFound:
            if age > missTTL { return nil }
        case .instrumental, .lrclibExact, .lrclibSearch, .plainFallback:
            if age > hitTTL { return nil }
        }
        return result
    }

    public func save(_ result: LyricsResult) {
        ensureDirectoryExists()
        let destination = fileURL(for: result.cacheKey)
        guard let data = try? JSONEncoder().encode(result) else { return }
        writeAtomically(data, to: destination)
    }

    public func remove(for cacheKey: String) {
        try? fileManager.removeItem(at: fileURL(for: cacheKey))
    }

    public func timingOffset(for cacheKey: String) -> TimeInterval {
        loadOffsetsIfNeeded()
        return offsets[cacheKey] ?? 0
    }

    public func setTimingOffset(_ offset: TimeInterval, for cacheKey: String) {
        loadOffsetsIfNeeded()
        let clamped = max(-30.0, min(30.0, offset))
        if abs(clamped) < 0.001 {
            offsets.removeValue(forKey: cacheKey)
        } else {
            offsets[cacheKey] = clamped
        }
        persistOffsets()
    }

    // MARK: - Private

    private var offsetsFileURL: URL {
        baseDirectory.appendingPathComponent("offsets.json", isDirectory: false)
    }

    private func fileURL(for cacheKey: String) -> URL {
        let digest = Self.stableHexHash(cacheKey)
        return baseDirectory.appendingPathComponent("\(digest).json", isDirectory: false)
    }

    private func loadOffsetsIfNeeded() {
        guard !offsetsLoaded else { return }
        offsetsLoaded = true
        guard let data = try? Data(contentsOf: offsetsFileURL),
              let decoded = try? JSONDecoder().decode([String: TimeInterval].self, from: data) else {
            return
        }
        offsets = decoded
    }

    private func persistOffsets() {
        ensureDirectoryExists()
        guard let data = try? JSONEncoder().encode(offsets) else { return }
        writeAtomically(data, to: offsetsFileURL)
    }

    private func ensureDirectoryExists() {
        try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
    }

    private func writeAtomically(_ data: Data, to destination: URL) {
        let tempURL = baseDirectory.appendingPathComponent(".\(UUID().uuidString).tmp", isDirectory: false)
        do {
            try data.write(to: tempURL, options: [])
            if fileManager.fileExists(atPath: destination.path) {
                _ = try fileManager.replaceItemAt(destination, withItemAt: tempURL)
            } else {
                try fileManager.moveItem(at: tempURL, to: destination)
            }
        } catch {
            try? fileManager.removeItem(at: tempURL)
        }
    }

    /// Deterministic FNV-1a 64-bit hex digest (safe for filenames, zero external crypto imports).
    public static func stableHexHash(_ input: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }
}
