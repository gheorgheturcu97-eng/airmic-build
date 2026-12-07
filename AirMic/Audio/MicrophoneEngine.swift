import AVFoundation
import Accelerate

/// The real-time voice path. No UI code here.
///
///   iPhone mic (inputNode)
///     → inputConverter  (mono → stereo, AVAudioMixerNode)
///     → preamp          (AVAudioUnitEQ global gain = MIC GAIN)
///     → tone            (AVAudioUnitEQ: rumble HPF, bass, mid, treble,
///                        clarity presence/de-mud, 2 auto feedback notches)
///     → dynamics        (Apple DynamicsProcessor AU: compressor + gentle gate)
///     → reverb          (AVAudioUnitReverb, KARAOKE only)
///     → limiter         (Apple PeakLimiter AU: anti-clipping)
///     → voiceBus        (AVAudioMixerNode: fades, feedback ducking)
///     → mainMixerNode   (MASTER level)
///     → outputNode      → current iOS route (Bluetooth A2DP speaker)
///
///   probePlayer (AVAudioPlayerNode) → mainMixerNode : latency measurement ping.
///
/// Nothing is ever written to disk: the input tap only computes levels.
final class MicrophoneEngine {
    enum EngineError: LocalizedError {
        case microphoneUnavailable
        case formatUnavailable
        case notRunning

        var errorDescription: String? {
            switch self {
            case .microphoneUnavailable: return "The iPhone microphone is not available."
            case .formatUnavailable: return "Could not create an audio format for this route."
            case .notRunning: return "The audio engine is not running."
            }
        }
    }

    struct Meter {
        var levels: [Float]
        var peak: Float
    }

    /// Called on the audio tap thread.
    var onMeter: ((Meter) -> Void)?
    /// Called on the main thread with the suppressed frequency.
    var onFeedbackSuppressed: ((Float) -> Void)?
    /// Called on the main thread when iOS reconfigured the engine (route / format change).
    var onConfigurationChange: (() -> Void)?

    private var engine = AVAudioEngine()
    private var chain = Chain()
    private let analyzer = SignalAnalyzer()
    private var configObserver: NSObjectProtocol?
    private var tapInstalled = false
    private var processingFormat: AVAudioFormat?

    // Shared with the tap thread — guarded by `lock`.
    private let lock = NSLock()
    private var gainLinear: Float = 1
    private var feedbackGuardEnabled = true
    private var probe: ProbeState?

    // Main-thread state.
    private var settings = AudioSettings.default
    private var voiceTarget: Float = 1
    private var notchFrequencies: [Float] = [0, 0]
    private var nextNotch = 0
    private var fadeTimer: Timer?
    private var fadeFrom: Float = 0
    private var fadeTo: Float = 0
    private var fadeStep = 0
    private var fadeSteps = 1
    private var duckRelease: DispatchWorkItem?

    var isRunning: Bool { engine.isRunning }

    init() {
        observeConfigurationChanges()
    }

    deinit {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
    }

    // MARK: - Lifecycle

    /// Starts the live voice path. The AVAudioSession must already be active.
    func start(settings: AudioSettings, feedbackGuard: Bool, muted: Bool = false) throws {
        if engine.isRunning { return }
        try buildGraph()
        lock.lock(); feedbackGuardEnabled = feedbackGuard; lock.unlock()
        apply(settings)
        clearNotches()
        analyzer.reset()

        // Start silent and fade in: no pop when the mic opens.
        chain.voiceBus.outputVolume = 0
        voiceTarget = muted ? 0 : 1
        engine.prepare()
        try engine.start()
        fadeVoice(to: voiceTarget, duration: 0.25)
    }

    func stop() {
        fadeTimer?.invalidate()
        duckRelease?.cancel()
        lock.lock(); probe = nil; lock.unlock()
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        chain.probePlayer.stop()
        engine.stop()
        clearNotches()
    }

    /// After `mediaServicesWereReset` every audio object is invalid: rebuild them all.
    func recreateAfterMediaServicesReset() {
        stop()
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        engine = AVAudioEngine()
        chain = Chain()
        tapInstalled = false
        observeConfigurationChanges()
    }

    /// Fully re-wires the graph with the current hardware formats and restarts
    /// (used after AVAudioEngineConfigurationChange, e.g. sample-rate change).
    func restart() throws {
        let wasMuted = voiceTarget == 0
        stop()
        try start(settings: settings, feedbackGuard: feedbackGuardEnabled, muted: wasMuted)
    }

    func setFeedbackGuard(_ enabled: Bool) {
        lock.lock(); feedbackGuardEnabled = enabled; lock.unlock()
        if !enabled { clearNotches() }
    }

    func setVoiceMuted(_ muted: Bool) {
        voiceTarget = muted ? 0 : 1
        fadeVoice(to: voiceTarget, duration: 0.08)
    }

    // MARK: - Graph

    private final class Chain {
        let inputConverter = AVAudioMixerNode()
        let preamp = AVAudioUnitEQ(numberOfBands: 1)
        let tone = AVAudioUnitEQ(numberOfBands: 8)
        let dynamics = AVAudioUnitEffect(audioComponentDescription: .appleEffect(kAudioUnitSubType_DynamicsProcessor))
        let reverb = AVAudioUnitReverb()
        let limiter = AVAudioUnitEffect(audioComponentDescription: .appleEffect(kAudioUnitSubType_PeakLimiter))
        let voiceBus = AVAudioMixerNode()
        let probePlayer = AVAudioPlayerNode()
        var attached = false

        var all: [AVAudioNode] {
            [inputConverter, preamp, tone, dynamics, reverb, limiter, voiceBus, probePlayer]
        }

        init() {
            preamp.bands[0].bypass = true
            reverb.loadFactoryPreset(.mediumHall)
        }
    }

    private func buildGraph() throws {
        let input = engine.inputNode
        let inFormat = input.outputFormat(forBus: 0)
        guard inFormat.sampleRate > 0, inFormat.channelCount > 0 else {
            throw EngineError.microphoneUnavailable
        }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: inFormat.sampleRate, channels: 2) else {
            throw EngineError.formatUnavailable
        }
        processingFormat = format

        if !chain.attached {
            chain.all.forEach { engine.attach($0) }
            chain.attached = true
        }
        if tapInstalled {
            input.removeTap(onBus: 0)
            tapInstalled = false
        }
        engine.disconnectNodeOutput(input)
        chain.all.forEach { engine.disconnectNodeOutput($0) }

        let mixer = engine.mainMixerNode
        engine.connect(input, to: chain.inputConverter, format: inFormat)
        engine.connect(chain.inputConverter, to: chain.preamp, format: format)
        engine.connect(chain.preamp, to: chain.tone, format: format)
        engine.connect(chain.tone, to: chain.dynamics, format: format)
        engine.connect(chain.dynamics, to: chain.reverb, format: format)
        engine.connect(chain.reverb, to: chain.limiter, format: format)
        engine.connect(chain.limiter, to: chain.voiceBus, format: format)
        engine.connect(chain.voiceBus, to: mixer, format: format)
        engine.connect(chain.probePlayer, to: mixer, format: format)

        configureLimiter()

        input.installTap(onBus: 0, bufferSize: 1024, format: inFormat) { [weak self] buffer, when in
            self?.handleTap(buffer: buffer, when: when)
        }
        tapInstalled = true
    }

    private func configureLimiter() {
        setParameter(chain.limiter, kLimiterParam_AttackTime, 0.002)
        setParameter(chain.limiter, kLimiterParam_DecayTime, 0.05)
        setParameter(chain.limiter, kLimiterParam_PreGain, 0)
    }

    // MARK: - Parameters

    /// Applies all controls. Cheap: safe to call on every slider move.
    func apply(_ s: AudioSettings) {
        settings = s
        let c = chain

        c.preamp.globalGain = s.micGainDB
        lock.lock(); gainLinear = powf(10, s.micGainDB / 20); lock.unlock()

        let clarity = max(0, min(1, s.clarity))
        let bands = c.tone.bands
        // 0 — rumble / handling-noise high-pass (rises with clarity; also reduces boomy feedback).
        configure(bands[0], .highPass, freq: 80 + 70 * clarity, bw: 0.5, gain: 0)
        // 1 — BASS
        configure(bands[1], .lowShelf, freq: 150, bw: 1.0, gain: s.bassDB)
        // 2 — MID
        configure(bands[2], .parametric, freq: 1000, bw: 1.4, gain: s.midDB)
        // 3 — TREBLE
        configure(bands[3], .highShelf, freq: 6000, bw: 1.0, gain: s.trebleDB)
        // 4 — VOICE CLARITY: presence lift
        configure(bands[4], .parametric, freq: 3000, bw: 1.2, gain: 7 * clarity)
        // 5 — VOICE CLARITY: low-mid "mud" cut
        configure(bands[5], .parametric, freq: 300, bw: 1.0, gain: -4 * clarity)
        // 6, 7 — reserved for automatic feedback notches.

        // Compressor: more compression = lower threshold, less headroom, more make-up.
        let comp = max(0, min(1, s.compression))
        setParameter(c.dynamics, kDynamicsProcessorParam_Threshold, -10 - 18 * comp)
        setParameter(c.dynamics, kDynamicsProcessorParam_HeadRoom, 12 - 8 * comp)
        setParameter(c.dynamics, kDynamicsProcessorParam_AttackTime, 0.003)
        setParameter(c.dynamics, kDynamicsProcessorParam_ReleaseTime, 0.12)
        setParameter(c.dynamics, kDynamicsProcessorParam_OverallGain, 5 * comp)
        // Gentle downward expansion: quiets room noise between phrases,
        // which also lowers the loop gain that causes feedback.
        setParameter(c.dynamics, kDynamicsProcessorParam_ExpansionThreshold, -55)
        setParameter(c.dynamics, kDynamicsProcessorParam_ExpansionRatio, 1.6)

        c.reverb.wetDryMix = 100 * max(0, min(1, s.reverb))
        c.reverb.bypass = s.reverb < 0.005

        engine.mainMixerNode.outputVolume = max(0, min(1, s.masterLevel))
    }

    private func configure(_ band: AVAudioUnitEQFilterParameters, _ type: AVAudioUnitEQFilterType,
                           freq: Float, bw: Float, gain: Float) {
        band.filterType = type
        band.frequency = freq
        band.bandwidth = bw
        band.gain = gain
        band.bypass = false
    }

    private func setParameter(_ unit: AVAudioUnitEffect, _ id: AudioUnitParameterID, _ value: Float) {
        _ = AudioUnitSetParameter(unit.audioUnit, id, kAudioUnitScope_Global, 0, value, 0)
    }

    // MARK: - Feedback suppression

    private func clearNotches() {
        notchFrequencies = [0, 0]
        nextNotch = 0
        let bands = chain.tone.bands
        bands[6].bypass = true
        bands[7].bypass = true
    }

    /// Main thread. Places a narrow notch on the howling frequency and briefly ducks the voice.
    private func suppressFeedback(at frequency: Float) {
        guard engine.isRunning else { return }
        let bands = chain.tone.bands
        let index: Int
        let depth: Float
        if let existing = notchFrequencies.firstIndex(where: { $0 > 0 && abs($0 - frequency) / frequency < 0.04 }) {
            index = existing
            depth = -24 // the same frequency came back: cut deeper
        } else {
            index = nextNotch
            nextNotch = (nextNotch + 1) % notchFrequencies.count
            depth = -15
        }
        notchFrequencies[index] = frequency
        configure(bands[6 + index], .parametric, freq: frequency, bw: 0.12, gain: depth)

        // Duck, then recover.
        duckRelease?.cancel()
        fadeVoice(to: min(voiceTarget, 0.3), duration: 0.03)
        let release = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.fadeVoice(to: self.voiceTarget, duration: 1.0)
        }
        duckRelease = release
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: release)

        onFeedbackSuppressed?(frequency)
    }

    // MARK: - Fades (main thread)

    private func fadeVoice(to target: Float, duration: TimeInterval) {
        fadeTimer?.invalidate()
        let interval = 0.01
        fadeFrom = chain.voiceBus.outputVolume
        fadeTo = target
        fadeStep = 0
        fadeSteps = max(1, Int(duration / interval))
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            self.fadeStep += 1
            let p = min(1, Float(self.fadeStep) / Float(self.fadeSteps))
            self.chain.voiceBus.outputVolume = self.fadeFrom + (self.fadeTo - self.fadeFrom) * p
            if p >= 1 { t.invalidate() }
        }
        RunLoop.main.add(timer, forMode: .common)
        fadeTimer = timer
    }

    // MARK: - Tap (audio tap thread)

    private func handleTap(buffer: AVAudioPCMBuffer, when: AVAudioTime) {
        guard let channels = buffer.floatChannelData else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        let samples = channels[0]
        let sampleRate = buffer.format.sampleRate

        lock.lock()
        let gain = gainLinear
        let detect = feedbackGuardEnabled && probe == nil
        let activeProbe = probe
        lock.unlock()

        let out = analyzer.process(samples, count: count, sampleRate: sampleRate,
                                   gain: gain, detectFeedback: detect)
        onMeter?(Meter(levels: out.levels, peak: out.peak))

        if let f = out.feedbackFrequency {
            DispatchQueue.main.async { [weak self] in self?.suppressFeedback(at: f) }
        }

        if let activeProbe, when.isHostTimeValid {
            let start = AVAudioTime.seconds(forHostTime: when.hostTime)
            lock.lock()
            activeProbe.scan(samples, count: count, bufferStart: start, sampleRate: sampleRate)
            lock.unlock()
        }
    }

    // MARK: - Latency measurement (acoustic loopback)

    private final class ProbeState {
        let emitSeconds: Double
        var noisePeak: Float = 0
        var detectedSeconds: Double?

        init(emitSeconds: Double) { self.emitSeconds = emitSeconds }

        func scan(_ s: UnsafePointer<Float>, count: Int, bufferStart: Double, sampleRate: Double) {
            guard detectedSeconds == nil else { return }
            for i in 0..<count {
                let t = bufferStart + Double(i) / sampleRate
                let v = abs(s[i])
                if t < emitSeconds {
                    noisePeak = max(noisePeak, v)
                } else if v > max(0.02, noisePeak * 4) {
                    detectedSeconds = t
                    return
                }
            }
        }
    }

    /// Plays short tone bursts through the speaker and listens for them with
    /// the iPhone mic. Returns the median mic→speaker latency in milliseconds
    /// (loop time + one processing buffer), or nil if no ping was heard.
    /// Requires the engine to be running. Voice is muted during the test.
    func measureLatency(pings: Int = 4, completion: @escaping (Double?) -> Void) {
        guard engine.isRunning, let format = processingFormat,
              let burst = makeBurst(format: format) else {
            completion(nil)
            return
        }
        let previousTarget = voiceTarget
        setVoiceMuted(true)
        let results = ResultBox()

        func finish() {
            lock.lock(); probe = nil; lock.unlock()
            chain.probePlayer.stop()
            voiceTarget = previousTarget
            fadeVoice(to: voiceTarget, duration: 0.25)
            guard !results.values.isEmpty else { completion(nil); return }
            let sorted = results.values.sorted()
            let median = sorted[sorted.count / 2]
            completion(median + AVAudioSession.sharedInstance().ioBufferDuration * 1000)
        }

        func ping(_ remaining: Int) {
            guard remaining > 0, engine.isRunning else { finish(); return }
            let lead = 0.3
            let emitHost = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: lead)
            let state = ProbeState(emitSeconds: AVAudioTime.seconds(forHostTime: emitHost))
            lock.lock(); probe = state; lock.unlock()

            chain.probePlayer.stop()
            chain.probePlayer.scheduleBuffer(burst, at: nil, options: [], completionHandler: nil)
            chain.probePlayer.play(at: AVAudioTime(hostTime: emitHost))

            DispatchQueue.main.asyncAfter(deadline: .now() + lead + 1.1) {
                self.lock.lock()
                let detected = state.detectedSeconds
                self.probe = nil
                self.lock.unlock()
                if let detected {
                    let ms = (detected - state.emitSeconds) * 1000
                    if ms > 5 && ms < 1500 { results.values.append(ms) }
                }
                ping(remaining - 1)
            }
        }
        // Give the mute fade time to settle before the first ping.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { ping(pings) }
    }

    private final class ResultBox { var values: [Double] = [] }

    private func makeBurst(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sr = format.sampleRate
        let frames = AVAudioFrameCount(sr * 0.04)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let data = buffer.floatChannelData else { return nil }
        buffer.frameLength = frames
        let fade = Int(sr * 0.002)
        let n = Int(frames)
        for i in 0..<n {
            var env: Float = 1
            if i < fade { env = Float(i) / Float(fade) }
            if i > n - fade { env = Float(n - i) / Float(fade) }
            let v = 0.7 * env * sinf(2 * .pi * 2000 * Float(i) / Float(sr))
            for ch in 0..<Int(format.channelCount) { data[ch][i] = v }
        }
        return buffer
    }

    // MARK: - Notifications

    private func observeConfigurationChanges() {
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.onConfigurationChange?()
        }
    }
}

private extension AudioComponentDescription {
    static func appleEffect(_ subType: OSType) -> AudioComponentDescription {
        AudioComponentDescription(componentType: kAudioUnitType_Effect,
                                  componentSubType: subType,
                                  componentManufacturer: kAudioUnitManufacturer_Apple,
                                  componentFlags: 0,
                                  componentFlagsMask: 0)
    }
}
