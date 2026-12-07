import Accelerate

/// Runs on the audio tap thread. Produces level meters for the UI and
/// detects acoustic feedback ("howling"): a single, loud, stable spectral
/// peak that stands far above the rest of the spectrum.
final class SignalAnalyzer {
    struct Output {
        /// Normalized 0...1 levels, one per ~5 ms chunk, oldest first.
        var levels: [Float]
        /// Peak (linear, post mic gain).
        var peak: Float
        /// Frequency of detected feedback, if any.
        var feedbackFrequency: Float?
    }

    private let fftSize = 2048
    private let log2n: vDSP_Length = 11
    private let chunk = 256
    private let fftSetup: FFTSetup
    private let window: [Float]
    private var ring: [Float]
    private var samplesSinceAnalysis = 0

    private var lastPeakBin = -10
    private var howlSeconds: Double = 0
    private var cooldownSeconds: Double = 0

    /// Peak must stand this far above the in-band average (dB).
    private let peakToMeanThresholdDB: Float = 28
    /// Minimum level for the howl check (dBFS, after mic gain).
    private let minLevelDB: Float = -32
    /// How long the same peak must persist before we call it feedback.
    private let persistence: Double = 0.35

    init() {
        guard let setup = vDSP_create_fftsetup(11, FFTRadix(kFFTRadix2)) else {
            fatalError("vDSP FFT setup failed")
        }
        fftSetup = setup
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized,
                             count: 2048, isHalfWindow: false)
        ring = [Float](repeating: 0, count: 2048)
    }

    deinit { vDSP_destroy_fftsetup(fftSetup) }

    func reset() {
        for i in ring.indices { ring[i] = 0 }
        samplesSinceAnalysis = 0
        howlSeconds = 0
        cooldownSeconds = 0
        lastPeakBin = -10
    }

    func process(_ samples: UnsafePointer<Float>, count: Int, sampleRate: Double,
                 gain: Float, detectFeedback: Bool) -> Output {
        // 1. Meter: RMS per chunk, mapped from -60...0 dBFS to 0...1.
        var levels: [Float] = []
        levels.reserveCapacity(count / chunk + 1)
        var offset = 0
        while offset < count {
            let len = min(chunk, count - offset)
            var rms: Float = 0
            vDSP_rmsqv(samples + offset, 1, &rms, vDSP_Length(len))
            let db = 20 * log10(max(rms * gain, 1e-7))
            levels.append(min(1, max(0, (db + 60) / 60)))
            offset += len
        }
        var peak: Float = 0
        vDSP_maxmgv(samples, 1, &peak, vDSP_Length(count))
        peak *= gain

        // 2. Keep the latest fftSize samples.
        if count >= fftSize {
            ring = Array(UnsafeBufferPointer(start: samples + (count - fftSize), count: fftSize))
        } else {
            ring.removeFirst(count)
            ring.append(contentsOf: UnsafeBufferPointer(start: samples, count: count))
        }
        samplesSinceAnalysis += count

        var feedback: Float?
        if detectFeedback, samplesSinceAnalysis >= fftSize / 2 {
            let elapsed = Double(samplesSinceAnalysis) / sampleRate
            samplesSinceAnalysis = 0
            feedback = analyzeHowl(sampleRate: sampleRate, gain: gain, elapsed: elapsed)
        } else if !detectFeedback {
            samplesSinceAnalysis = 0
            howlSeconds = 0
        }
        return Output(levels: levels, peak: peak, feedbackFrequency: feedback)
    }

    private func analyzeHowl(sampleRate: Double, gain: Float, elapsed: Double) -> Float? {
        if cooldownSeconds > 0 {
            cooldownSeconds -= elapsed
            return nil
        }
        var rms: Float = 0
        vDSP_rmsqv(ring, 1, &rms, vDSP_Length(fftSize))
        let levelDB = 20 * log10(max(rms * gain, 1e-7))
        guard levelDB > minLevelDB else {
            howlSeconds = 0
            return nil
        }

        let half = fftSize / 2
        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(ring, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))
        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var mags = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBytes { raw in
                    let complex = raw.bindMemory(to: DSPComplex.self)
                    vDSP_ctoz(complex.baseAddress!, 2, &split, 1, vDSP_Length(half))
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                mags.withUnsafeMutableBufferPointer { mp in
                    vDSP_zvmags(&split, 1, mp.baseAddress!, 1, vDSP_Length(half))
                }
            }
        }

        let binHz = Float(sampleRate) / Float(fftSize)
        let lo = max(2, Int(150 / binHz))
        let hi = min(half - 2, Int(8000 / binHz))
        guard hi > lo else { return nil }

        var peakBin = lo
        var peakVal: Float = 0
        var sum: Float = 0
        for i in lo...hi {
            let v = mags[i]
            sum += v
            if v > peakVal { peakVal = v; peakBin = i }
        }
        // Mean excluding the peak's own main lobe.
        let lobe = mags[peakBin - 1] + mags[peakBin] + mags[peakBin + 1]
        let mean = max((sum - lobe) / Float(hi - lo - 2), 1e-12)
        let ratioDB = 10 * log10(max(peakVal, 1e-12) / mean)

        if ratioDB > peakToMeanThresholdDB && abs(peakBin - lastPeakBin) <= 2 {
            howlSeconds += elapsed
        } else {
            howlSeconds = ratioDB > peakToMeanThresholdDB ? elapsed : 0
        }
        lastPeakBin = peakBin

        guard howlSeconds >= persistence else { return nil }
        howlSeconds = 0
        cooldownSeconds = 0.6

        // Parabolic interpolation for a more precise notch frequency.
        let a = mags[peakBin - 1], b = mags[peakBin], c = mags[peakBin + 1]
        let denom = a - 2 * b + c
        let shift = denom != 0 ? 0.5 * (a - c) / denom : 0
        return (Float(peakBin) + max(-0.5, min(0.5, shift))) * binHz
    }
}
