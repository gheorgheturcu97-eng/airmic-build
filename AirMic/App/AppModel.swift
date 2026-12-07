import AVFoundation
import SwiftUI
import UIKit

/// Live level data for the waveform and the pulsing button. Kept separate
/// from `AppModel` so ~50 updates/second only redraw the views that need them.
final class MeterModel: ObservableObject {
    static let historyCount = 56

    @Published private(set) var history: [Float] = Array(repeating: 0, count: MeterModel.historyCount)
    @Published private(set) var level: Float = 0
    @Published private(set) var isClipping = false

    private var clipHoldUntil = Date.distantPast
    private var pending: [Float] = []

    /// Main thread.
    func push(_ meter: MicrophoneEngine.Meter) {
        // Group ~5 ms chunks into ~21 ms bars.
        pending.append(contentsOf: meter.levels)
        var bars: [Float] = []
        while pending.count >= 4 {
            bars.append(pending.prefix(4).max() ?? 0)
            pending.removeFirst(4)
        }
        if !bars.isEmpty {
            var h = history
            h.append(contentsOf: bars)
            if h.count > Self.historyCount { h.removeFirst(h.count - Self.historyCount) }
            history = h
        }
        let newest = meter.levels.max() ?? 0
        // Fast attack, slow release — feels like a real VU meter.
        level = newest > level ? newest : max(newest, level * 0.86)

        let now = Date()
        if meter.peak >= 0.99 { clipHoldUntil = now.addingTimeInterval(0.6) }
        let clipping = now < clipHoldUntil
        if clipping != isClipping { isClipping = clipping }
    }

    func reset() {
        pending.removeAll()
        history = Array(repeating: 0, count: Self.historyCount)
        level = 0
        isClipping = false
    }
}

struct SessionDiagnostics: Equatable {
    var sessionsStarted = 0
    var engineRestarts = 0
    var interruptions = 0
    var routeChanges = 0
    var feedbackEvents = 0
    var longestSession: TimeInterval = 0
}

/// Application state machine. Owns the audio session + engine; the views only
/// read published state and call intent methods.
final class AppModel: ObservableObject {
    enum MicState: Equatable { case off, starting, live, measuring }

    enum StopReason {
        case user, speakerDisconnected, unsafeRoute, interrupted, mediaReset
        case failure(String)
    }

    struct Banner: Identifiable, Equatable {
        enum Kind { case info, success, warning, error, feedback }
        enum Action: Equatable { case resume, openSettings, connectSpeaker }
        let id = UUID()
        let kind: Kind
        let title: String
        let message: String
        var action: Action? = nil
    }

    enum Permission { case undetermined, granted, denied }

    @Published private(set) var micState: MicState = .off
    @Published private(set) var route = RouteInfo()
    @Published var banner: Banner?
    @Published var showConnection = false
    @Published var showPermissionAlert = false
    @Published private(set) var liveSince: Date?
    @Published private(set) var measuredLatencyMs: Double?
    @Published private(set) var latencyMessage: String?
    @Published private(set) var diagnostics = SessionDiagnostics()
    @Published private(set) var lastFeedbackHz: Float?

    @Published var settings: AudioSettings {
        didSet {
            guard settings != oldValue else { return }
            engine.apply(settings)
            if let data = try? JSONEncoder().encode(settings) {
                defaults.set(data, forKey: Keys.settings)
            }
        }
    }
    @Published var feedbackGuard: Bool {
        didSet { defaults.set(feedbackGuard, forKey: Keys.feedbackGuard); engine.setFeedbackGuard(feedbackGuard) }
    }
    @Published var lowLatency: Bool {
        didSet {
            defaults.set(lowLatency, forKey: Keys.lowLatency)
            try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(lowLatency ? 0.005 : 0.0116)
            refreshRoute()
        }
    }
    @Published var mixWithOthers: Bool {
        didSet {
            defaults.set(mixWithOthers, forKey: Keys.mixWithOthers)
            session.configureCategory(mixWithOthers: mixWithOthers)
        }
    }
    @Published var keepScreenAwake: Bool {
        didSet { defaults.set(keepScreenAwake, forKey: Keys.keepAwake); updateIdleTimer() }
    }
    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.haptics) }
    }

    let meter = MeterModel()
    private let session = AudioSessionController()
    private let engine = MicrophoneEngine()
    private let defaults = UserDefaults.standard
    private var wasLiveBeforeInterruption = false

    private enum Keys {
        static let settings = "airmic.settings"
        static let feedbackGuard = "airmic.feedbackGuard"
        static let lowLatency = "airmic.lowLatency"
        static let mixWithOthers = "airmic.mixWithOthers"
        static let keepAwake = "airmic.keepAwake"
        static let haptics = "airmic.haptics"
    }

    init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            Keys.feedbackGuard: true, Keys.lowLatency: true, Keys.mixWithOthers: true,
            Keys.keepAwake: true, Keys.haptics: true,
        ])
        if let data = d.data(forKey: Keys.settings),
           let saved = try? JSONDecoder().decode(AudioSettings.self, from: data) {
            settings = saved
        } else {
            settings = .default
        }
        feedbackGuard = d.bool(forKey: Keys.feedbackGuard)
        lowLatency = d.bool(forKey: Keys.lowLatency)
        mixWithOthers = d.bool(forKey: Keys.mixWithOthers)
        keepScreenAwake = d.bool(forKey: Keys.keepAwake)
        hapticsEnabled = d.bool(forKey: Keys.haptics)

        engine.apply(settings)
        engine.onMeter = { [weak self] m in
            DispatchQueue.main.async { self?.meter.push(m) }
        }
        engine.onFeedbackSuppressed = { [weak self] hz in self?.handleFeedback(hz) }
        engine.onConfigurationChange = { [weak self] in self?.handleEngineConfigurationChange() }
        session.onEvent = { [weak self] event in self?.handle(event) }

        session.configureCategory(mixWithOthers: mixWithOthers)
        refreshRoute()
        #if DEBUG
        applyScreenshotModeIfRequested()
        #endif
    }

    // MARK: - Permission

    var permission: Permission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return .granted
        case .denied: return .denied
        default: return .undetermined
        }
    }

    /// Runs `action` once microphone access is granted; otherwise explains why not.
    private func withMicrophonePermission(_ action: @escaping () -> Void) {
        switch permission {
        case .granted:
            action()
        case .denied:
            Haptics.warning(hapticsEnabled)
            showPermissionAlert = true
        case .undetermined:
            AVAudioApplication.requestRecordPermission { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted { action() } else { self.showPermissionAlert = true }
                }
            }
        }
    }

    // MARK: - Microphone

    var isLive: Bool { micState == .live }

    func toggleMic() {
        switch micState {
        case .off: start()
        case .live: stop(reason: .user)
        case .starting: break
        case .measuring:
            banner = Banner(kind: .info, title: "MEASURING LATENCY",
                            message: "Hold on — the test takes about 6 seconds.")
        }
    }

    func start() {
        guard micState == .off else { return }
        withMicrophonePermission { [weak self] in self?.startNow() }
    }

    private func startNow() {
        guard micState == .off else { return }
        guard ensureSafeRoute() else { return }
        micState = .starting
        do {
            try session.activate(lowLatency: lowLatency, mixWithOthers: mixWithOthers)
            refreshRoute()
            guard route.isSafeExternalOutput else {
                session.deactivate()
                micState = .off
                _ = ensureSafeRoute()
                return
            }
            try engine.start(settings: settings, feedbackGuard: feedbackGuard)
            micState = .live
            liveSince = Date()
            diagnostics.sessionsStarted += 1
            lastFeedbackHz = nil
            banner = route.hasHighLatencyWarning
                ? Banner(kind: .warning, title: "AIRPLAY DELAY",
                         message: "AirPlay adds around 2 seconds of delay. Use Bluetooth for live voice.")
                : nil
            Haptics.start(hapticsEnabled)
            updateIdleTimer()
        } catch {
            engine.stop()
            session.deactivate()
            micState = .off
            banner = Banner(kind: .error, title: "COULD NOT START",
                            message: error.localizedDescription)
            Haptics.error(hapticsEnabled)
        }
    }

    /// Refuses to open the mic into the iPhone's own speaker (instant howling).
    private func ensureSafeRoute() -> Bool {
        session.configureCategory(mixWithOthers: mixWithOthers)
        refreshRoute()
        if route.isSafeExternalOutput { return true }
        Haptics.warning(hapticsEnabled)
        banner = Banner(kind: .warning, title: "NO SPEAKER CONNECTED",
                        message: "Connect your JBL speaker over Bluetooth, then tap the microphone.",
                        action: .connectSpeaker)
        showConnection = true
        return false
    }

    func stop(reason: StopReason) {
        guard micState != .off else { return }
        if let since = liveSince {
            diagnostics.longestSession = max(diagnostics.longestSession, Date().timeIntervalSince(since))
        }
        engine.stop()
        session.deactivate()
        micState = .off
        liveSince = nil
        meter.reset()
        updateIdleTimer()
        refreshRoute()

        switch reason {
        case .user:
            Haptics.stop(hapticsEnabled)
        case .speakerDisconnected:
            Haptics.error(hapticsEnabled)
            banner = Banner(kind: .error, title: "SPEAKER DISCONNECTED",
                            message: "Microphone stopped for safety. Reconnect the speaker to continue.",
                            action: .connectSpeaker)
        case .unsafeRoute:
            Haptics.error(hapticsEnabled)
            banner = Banner(kind: .warning, title: "AUDIO MOVED TO IPHONE",
                            message: "Microphone stopped to prevent feedback. Choose your speaker again.",
                            action: .connectSpeaker)
        case .interrupted:
            Haptics.warning(hapticsEnabled)
            banner = Banner(kind: .warning, title: "INTERRUPTED",
                            message: "A call, alarm or Siri took over the audio.",
                            action: .resume)
        case .mediaReset:
            banner = Banner(kind: .warning, title: "AUDIO SYSTEM RESET",
                            message: "iOS restarted its audio services. Tap the microphone to go live again.")
        case .failure(let message):
            Haptics.error(hapticsEnabled)
            banner = Banner(kind: .error, title: "MICROPHONE STOPPED", message: message)
        }
    }

    func perform(_ action: Banner.Action) {
        banner = nil
        switch action {
        case .resume: start()
        case .connectSpeaker: showConnection = true
        case .openSettings: openAppSettings()
        }
    }

    func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Sound

    func selectPreset(_ preset: VoicePreset) {
        settings = preset.settings(keeping: settings)
        Haptics.selection(hapticsEnabled)
    }

    func set(_ keyPath: WritableKeyPath<AudioSettings, Float>, _ value: Float) {
        var s = settings
        s[keyPath: keyPath] = value
        s.isModified = true
        settings = s
    }

    func resetAudio() {
        settings = .default
        Haptics.success(hapticsEnabled)
    }

    // MARK: - Latency

    var isMeasuringLatency: Bool { micState == .measuring || measuringWhileLive }
    @Published private(set) var measuringWhileLive = false

    func measureLatency() {
        guard !isMeasuringLatency, micState != .starting else { return }
        withMicrophonePermission { [weak self] in self?.measureLatencyNow() }
    }

    private func measureLatencyNow() {
        latencyMessage = nil
        if micState == .live {
            measuringWhileLive = true
            engine.measureLatency { [weak self] ms in
                self?.measuringWhileLive = false
                self?.finishLatency(ms)
            }
            return
        }
        guard micState == .off, ensureSafeRoute() else { return }
        do {
            try session.activate(lowLatency: lowLatency, mixWithOthers: mixWithOthers)
            try engine.start(settings: settings, feedbackGuard: false, muted: true)
            micState = .measuring
            refreshRoute()
        } catch {
            engine.stop()
            session.deactivate()
            latencyMessage = error.localizedDescription
            return
        }
        engine.measureLatency { [weak self] ms in
            guard let self else { return }
            if self.micState == .measuring {
                self.engine.stop()
                self.session.deactivate()
                self.micState = .off
                self.meter.reset()
                self.refreshRoute()
            }
            self.finishLatency(ms)
        }
    }

    private func finishLatency(_ ms: Double?) {
        if let ms {
            measuredLatencyMs = ms
            latencyMessage = nil
            Haptics.success(hapticsEnabled)
        } else {
            latencyMessage = "Test tone not detected. Raise the speaker volume, place it 0.5–1 m from the iPhone in a quiet room and try again."
            Haptics.warning(hapticsEnabled)
        }
    }

    // MARK: - System events

    func refreshRoute() {
        #if DEBUG
        if screenshotTimer != nil || screenshotRoute != nil { return }
        #endif
        route = session.currentRoute()
    }

    private func handle(_ event: AudioSessionController.Event) {
        switch event {
        case let .routeChanged(reason, info):
            let previous = route
            route = info
            diagnostics.routeChanges += 1
            if micState == .live || micState == .measuring {
                if !info.isSafeExternalOutput {
                    stop(reason: reason == .oldDeviceUnavailable ? .speakerDisconnected : .unsafeRoute)
                }
            } else if info.isSafeExternalOutput && !previous.isSafeExternalOutput {
                Haptics.success(hapticsEnabled)
                banner = Banner(kind: .success, title: "SPEAKER CONNECTED",
                                message: "\(info.outputName) is ready. Tap the microphone to go live.")
            }
        case .interruptionBegan:
            diagnostics.interruptions += 1
            wasLiveBeforeInterruption = micState == .live
            if micState != .off { stop(reason: .interrupted) }
        case .interruptionEnded(let shouldResume):
            // Never re-open the mic automatically: the user decides (RESUME button).
            if wasLiveBeforeInterruption && shouldResume {
                banner = Banner(kind: .info, title: "READY TO RESUME",
                                message: "The interruption ended.", action: .resume)
            }
            wasLiveBeforeInterruption = false
        case .mediaServicesReset:
            engine.recreateAfterMediaServicesReset()
            engine.apply(settings)
            session.configureCategory(mixWithOthers: mixWithOthers)
            if micState != .off { stop(reason: .mediaReset) }
            refreshRoute()
        }
    }

    private func handleEngineConfigurationChange() {
        guard micState == .live else { return }
        refreshRoute()
        guard route.isSafeExternalOutput else {
            stop(reason: .unsafeRoute)
            return
        }
        do {
            try engine.restart()
            diagnostics.engineRestarts += 1
        } catch {
            stop(reason: .failure(error.localizedDescription))
        }
    }

    private func handleFeedback(_ hz: Float) {
        lastFeedbackHz = hz
        diagnostics.feedbackEvents += 1
        Haptics.light(hapticsEnabled)
        let freq = hz >= 1000 ? String(format: "%.1f kHz", hz / 1000) : String(format: "%.0f Hz", hz)
        banner = Banner(kind: .feedback, title: "FEEDBACK SUPPRESSED",
                        message: "Howl at \(freq) removed. Move the phone away from the speaker or lower MASTER.")
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = keepScreenAwake && micState == .live
    }

    // MARK: - Screenshot mode (DEBUG builds only)

    #if DEBUG
    private var screenshotTimer: Timer?
    private var screenshotRoute: RouteInfo?
    private var screenshotClock = 0.0

    /// Launch with `-AirMicShot off|live` to show a connected speaker (and the
    /// LIVE state with a synthetic level meter) in the Simulator, which has no
    /// Bluetooth. Never active in Release builds or without the launch argument.
    private func applyScreenshotModeIfRequested() {
        guard let mode = UserDefaults.standard.string(forKey: "AirMicShot"), mode != "none" else { return }
        var r = RouteInfo()
        r.outputName = "JBL Flip 6"
        r.outputPort = .bluetoothA2DP
        r.sampleRate = 48_000
        r.ioBufferDuration = 0.0053
        r.inputLatency = 0.004
        r.outputLatency = 0.165
        screenshotRoute = r
        route = r
        measuredLatencyMs = 186
        if UserDefaults.standard.bool(forKey: "AirMicShotSheet") { showConnection = true }
        guard mode == "live" else { return }
        micState = .live
        liveSince = Date().addingTimeInterval(-754)
        diagnostics.sessionsStarted = 3
        diagnostics.longestSession = 1_032
        diagnostics.routeChanges = 2
        diagnostics.feedbackEvents = 1
        let timer = Timer(timeInterval: 1.0 / 40, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.screenshotClock += 1.0 / 40
            let t = self.screenshotClock
            let syllable = max(0, sin(2 * .pi * 2.3 * t)) * (0.75 + 0.25 * sin(2 * .pi * 0.31 * t))
            let levels = (0..<4).map { _ in Float(min(1, 0.35 + 0.55 * syllable + Double.random(in: -0.06...0.06))) }
            self.meter.push(MicrophoneEngine.Meter(levels: levels, peak: 0.5))
        }
        RunLoop.main.add(timer, forMode: .common)
        screenshotTimer = timer
    }
    #endif
}
