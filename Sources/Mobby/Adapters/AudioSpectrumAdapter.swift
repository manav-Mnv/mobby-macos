import Accelerate
import Foundation
import MobbyCore

/// Layer 1 (Bottom) adapter for `edespino/mac-visualizer` (Apache-2.0):
/// Zero-driver Accelerate `vDSP` FFT spectrum processor conforming to `AudioSpectrumSource`.
///
/// NOTE: macOS Core Audio Process Tap (`AudioHardwareCreateProcessTap`, macOS 14.2+) requires
/// the user to grant System Audio Recording permission. When live tap audio is unavailable or
/// disabled, callers gracefully animate `VisualizerView` from playback state without crashing.
final class VDSPSpectrumProcessor: @unchecked Sendable {
    private let fftSize: Int
    private let log2n: vDSP_Length
    private let fftSetup: FFTSetup?
    private var window: [Float]

    init(fftSize: Int = 512) {
        self.fftSize = fftSize
        self.log2n = vDSP_Length(log2(Double(fftSize)))
        self.fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        self.window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
    }

    deinit {
        if let fftSetup {
            vDSP_destroy_fftsetup(fftSetup)
        }
    }

    /// Computes normalized logarithmic magnitude bins (`0...1`) and RMS level from mono PCM samples.
    func process(samples: [Float], binCount: Int) -> AudioSpectrumFrame {
        guard binCount > 0, let fftSetup, samples.count >= fftSize else {
            return .silent
        }

        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(samples, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        var rms: Float = 0
        vDSP_rmsqv(windowed, 1, &rms, vDSP_Length(fftSize))

        let half = fftSize / 2
        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)

        var magnitudes = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { realBuf in
            imag.withUnsafeMutableBufferPointer { imagBuf in
                var split = DSPSplitComplex(realp: realBuf.baseAddress!, imagp: imagBuf.baseAddress!)
                windowed.withUnsafeBufferPointer { winBuf in
                    winBuf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) { complexPtr in
                        vDSP_ctoz(complexPtr, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(half))
            }
        }

        // Group FFT bins into perceptually spaced buckets.
        var output = [Float](repeating: 0, count: binCount)
        let maxIndex = max(1, half - 1)
        for i in 0..<binCount {
            let startFrac = pow(Double(i) / Double(binCount), 1.8)
            let endFrac = pow(Double(i + 1) / Double(binCount), 1.8)
            let lo = min(maxIndex, Int(startFrac * Double(maxIndex)))
            let hi = max(lo + 1, min(half, Int(endFrac * Double(maxIndex))))
            var sum: Float = 0
            for j in lo..<hi { sum += sqrtf(max(0, magnitudes[j])) }
            let avg = sum / Float(max(1, hi - lo))
            let dbNormalized = max(0, min(1, (20.0 * log10f(max(avg, 1e-6)) + 52.0) / 52.0))
            output[i] = dbNormalized
        }

        return AudioSpectrumFrame(bins: output, rmsLevel: min(1, rms * 3.5), isLiveCapture: true)
    }
}

/// Safe default `AudioSpectrumSource` implementation exposing availability for Core Audio Process Tap
/// without forcing a System Audio Recording prompt until the user opts in inside Settings.
final class ProcessTapSpectrumAdapter: AudioSpectrumSource, @unchecked Sendable {
    var isAvailable: Bool {
        if #available(macOS 14.2, *) { return true }
        return false
    }

    private let processor = VDSPSpectrumProcessor()
    private var isRunning = false

    func start(binCount: Int, onFrame: @escaping @Sendable (AudioSpectrumFrame) -> Void) {
        // Live tap activation is opt-in to preserve Mobby's zero-permission v0.1 startup.
        // Call `processor.process(samples:binCount:)` from the Core Audio IO proc once enabled.
        isRunning = true
        _ = processor
        onFrame(AudioSpectrumFrame(bins: Array(repeating: 0, count: binCount), rmsLevel: 0, isLiveCapture: false))
    }

    func stop() {
        isRunning = false
    }
}
