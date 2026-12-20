import Foundation
import MobbyCore

/// Primary macOS 15.4+ Now Playing bridge wrapping `ungive/mediaremote-adapter`.
///
/// Spawns `/usr/bin/perl mediaremote-adapter.pl <framework> stream` and parses
/// newline-delimited JSON diffs on a background queue. Includes a startup self-test
/// so callers automatically fall back to AppleScript if the adapter is missing or fails.
public final class MediaRemoteAdapterBackend: MediaBackend, @unchecked Sendable {
    public let kind: MediaBackendKind = .mediaRemoteAdapter

    private let perlURL = URL(fileURLWithPath: "/usr/bin/perl")
    private let scriptURL: URL?
    private let frameworkURL: URL?
    private let queue = DispatchQueue(label: "app.mobby.mediaremote-adapter", qos: .utility)

    private var streamProcess: Process?
    private var lineBuffer = Data()
    private var lastSnapshot: PlaybackSnapshot?
    private var preferredBundleID: String?
    private var onUpdate: (@Sendable (PlaybackSnapshot?) -> Void)?
    private var onPlayersChanged: (@Sendable ([PlayerSource]) -> Void)?
    private var knownPlayers: Set<PlayerSource> = []

    public init(bundle: Bundle = .main) {
        self.scriptURL = Self.locateAdapterScript(in: bundle)
        self.frameworkURL = Self.locateAdapterFramework(in: bundle)
    }

    /// Verifies that `/usr/bin/perl`, `mediaremote-adapter.pl`, and `MediaRemoteAdapter.framework`
    /// exist and can execute `test` without error.
    public func runSelfTest() -> Bool {
        guard FileManager.default.isExecutableFile(atPath: perlURL.path),
              let scriptURL,
              let frameworkURL else {
            return false
        }

        let process = Process()
        process.executableURL = perlURL
        process.arguments = [scriptURL.path, frameworkURL.path, "get"]
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            let deadline = Date().addingTimeInterval(2.5)
            while process.isRunning && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.05)
            }
            if process.isRunning {
                process.terminate()
                return false
            }
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    public func start(
        onUpdate: @escaping @Sendable (PlaybackSnapshot?) -> Void,
        onPlayersChanged: @escaping @Sendable ([PlayerSource]) -> Void
    ) {
        queue.async { [weak self] in
            guard let self else { return }
            self.onUpdate = onUpdate
            self.onPlayersChanged = onPlayersChanged
            self.launchStreamLocked()
        }
    }

    public func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.streamProcess?.terminate()
            self.streamProcess = nil
            self.lineBuffer.removeAll(keepingCapacity: false)
        }
    }

    public func selectPreferredPlayer(_ player: PlayerSource?) {
        queue.async { [weak self] in
            self?.preferredBundleID = player?.bundleIdentifier
            self?.restartStreamLocked()
        }
    }

    public func send(_ command: PlaybackCommand, to target: PlayerSource?) async -> Bool {
        guard let scriptURL, let frameworkURL else { return false }

        let args: [String]
        switch command {
        case .play:
            args = [scriptURL.path, frameworkURL.path, "send", "0"]
        case .pause:
            args = [scriptURL.path, frameworkURL.path, "send", "1"]
        case .togglePlayPause:
            args = [scriptURL.path, frameworkURL.path, "send", "2"]
        case .nextTrack:
            args = [scriptURL.path, frameworkURL.path, "send", "4"]
        case .previousTrack:
            args = [scriptURL.path, frameworkURL.path, "send", "5"]
        case .seek(let seconds):
            // mediaremote-adapter seek takes position in seconds (or microseconds depending on version).
            // Passing integer milliseconds/seconds via adapter `seek` command.
            args = [scriptURL.path, frameworkURL.path, "seek", String(Int(max(0, seconds) * 1_000_000))]
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { [perlURL] in
                let proc = Process()
                proc.executableURL = perlURL
                proc.arguments = args
                proc.standardOutput = Pipe()
                proc.standardError = Pipe()
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    continuation.resume(returning: proc.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    // MARK: - Private

    private func restartStreamLocked() {
        streamProcess?.terminate()
        streamProcess = nil
        lineBuffer.removeAll(keepingCapacity: false)
        launchStreamLocked()
    }

    private func launchStreamLocked() {
        guard let scriptURL, let frameworkURL else { return }

        let process = Process()
        process.executableURL = perlURL
        var arguments = [scriptURL.path, frameworkURL.path, "stream", "--debounce=150"]
        if let preferredBundleID, !preferredBundleID.isEmpty {
            arguments.append("--bundle-id=\(preferredBundleID)")
        }
        process.arguments = arguments

        let stdoutPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = Pipe()

        stdoutPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty, let self else { return }
            self.queue.async {
                self.consume(data: chunk)
            }
        }

        process.terminationHandler = { _ in
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
        }

        do {
            try process.run()
            self.streamProcess = process
        } catch {
            self.streamProcess = nil
        }
    }

    private func consume(data: Data) {
        lineBuffer.append(data)
        while let newlineIndex = lineBuffer.firstIndex(of: 0x0A) {
            let lineData = lineBuffer.subdata(in: lineBuffer.startIndex..<newlineIndex)
            lineBuffer.removeSubrange(lineBuffer.startIndex...newlineIndex)
            guard let line = String(data: lineData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !line.isEmpty else {
                continue
            }
            if let parsed = MediaRemoteAdapterJSONParser.parseLine(line, previous: lastSnapshot) {
                if parsed.isClearEvent {
                    lastSnapshot = nil
                    onUpdate?(nil)
                } else if let snapshot = parsed.snapshot {
                    lastSnapshot = snapshot
                    if knownPlayers.insert(snapshot.source).inserted {
                        onPlayersChanged?(Array(knownPlayers).sorted { $0.displayName < $1.displayName })
                    }
                    onUpdate?(snapshot)
                }
            }
        }
    }

    private static func locateAdapterScript(in bundle: Bundle) -> URL? {
        if let url = bundle.url(forResource: "mediaremote-adapter", withExtension: "pl") {
            return url
        }
        let devFallback = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Vendor/mediaremote-adapter/mediaremote-adapter.pl")
        return FileManager.default.fileExists(atPath: devFallback.path) ? devFallback : nil
    }

    private static func locateAdapterFramework(in bundle: Bundle) -> URL? {
        if let fwDir = bundle.privateFrameworksURL?
            .appendingPathComponent("MediaRemoteAdapter.framework", isDirectory: true),
           FileManager.default.fileExists(atPath: fwDir.path) {
            return fwDir
        }
        let devFallback = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Vendor/mediaremote-adapter/MediaRemoteAdapter.framework", isDirectory: true)
        return FileManager.default.fileExists(atPath: devFallback.path) ? devFallback : nil
    }
}
