import AVFoundation

/// Snapshot of where audio is going, read from AVAudioSession.currentRoute.
/// This is the *playback* route (Bluetooth A2DP / LE Audio etc.). Air Mic
/// does not use Bluetooth Low Energy / CoreBluetooth at all.
struct RouteInfo: Equatable {
    var outputName: String = "iPhone"
    var outputPort: AVAudioSession.Port = .builtInReceiver
    var inputName: String = "iPhone Microphone"
    var inputPort: AVAudioSession.Port = .builtInMic
    var sampleRate: Double = 0
    var ioBufferDuration: TimeInterval = 0
    var inputLatency: TimeInterval = 0
    var outputLatency: TimeInterval = 0

    var isBluetooth: Bool {
        [.bluetoothA2DP, .bluetoothLE, .bluetoothHFP].contains(outputPort)
    }

    /// Outputs that are physically away from the phone's microphone.
    /// The built-in speaker / receiver are rejected: they would howl.
    var isSafeExternalOutput: Bool {
        [.bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .headphones, .usbAudio,
         .carAudio, .HDMI, .lineOut, .airPlay].contains(outputPort)
    }

    var connectionType: String {
        switch outputPort {
        case .bluetoothA2DP: return "Bluetooth · A2DP"
        case .bluetoothLE: return "Bluetooth · LE Audio"
        case .bluetoothHFP: return "Bluetooth · Hands-Free"
        case .headphones: return "Wired"
        case .usbAudio: return "USB Audio"
        case .airPlay: return "AirPlay"
        case .carAudio: return "CarPlay"
        case .HDMI: return "HDMI"
        case .lineOut: return "Line Out"
        case .builtInSpeaker: return "iPhone Speaker"
        case .builtInReceiver: return "iPhone Receiver"
        default: return outputPort.rawValue
        }
    }

    /// Latency the system reports for the whole loop
    /// (mic hardware + 2 I/O buffers + output, which includes the Bluetooth codec).
    var reportedRoundTripMs: Double {
        (inputLatency + outputLatency + 2 * ioBufferDuration) * 1000
    }

    var hasHighLatencyWarning: Bool { outputPort == .airPlay }
}

/// Owns AVAudioSession configuration and turns system notifications into callbacks.
final class AudioSessionController {
    enum Event {
        case routeChanged(reason: AVAudioSession.RouteChangeReason, route: RouteInfo)
        case interruptionBegan
        case interruptionEnded(shouldResume: Bool)
        case mediaServicesReset
    }

    var onEvent: ((Event) -> Void)?

    private let session = AVAudioSession.sharedInstance()
    private var observers: [NSObjectProtocol] = []

    init() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification,
                                        object: session, queue: .main) { [weak self] note in
            self?.handleRouteChange(note)
        })
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification,
                                        object: session, queue: .main) { [weak self] note in
            self?.handleInterruption(note)
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                        object: session, queue: .main) { [weak self] _ in
            self?.onEvent?(.mediaServicesReset)
        })
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    /// Sets the category without activating, so `currentRoute` already reflects
    /// where a playAndRecord session would send audio (A2DP speaker if connected).
    func configureCategory(mixWithOthers: Bool) {
        var options: AVAudioSession.CategoryOptions = [.allowBluetoothA2DP]
        if mixWithOthers { options.insert(.mixWithOthers) }
        // NOTE: `.allowBluetooth` (HFP) is deliberately NOT set. With HFP, iOS
        // would take the microphone from the speaker and drop to 16 kHz
        // phone-call quality. A2DP-only keeps the iPhone mic as input and the
        // speaker as a high-quality output.
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: options)
        } catch {
            NSLog("AirMic: setCategory failed: \(error)")
        }
    }

    /// Activates the session for live use.
    func activate(lowLatency: Bool, mixWithOthers: Bool) throws {
        configureCategory(mixWithOthers: mixWithOthers)
        try? session.setPreferredIOBufferDuration(lowLatency ? 0.005 : 0.0116)
        try session.setActive(true)
        selectBuiltInMicrophone()
    }

    func deactivate() {
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Uses the iPhone's bottom microphone with a cardioid pattern when the
    /// hardware supports it: it rejects sound from behind the phone, which
    /// helps against feedback from the speaker.
    private func selectBuiltInMicrophone() {
        guard let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic }) else { return }
        try? session.setPreferredInput(builtIn)
        guard let sources = builtIn.dataSources, !sources.isEmpty else { return }
        let preferred = sources.first(where: { $0.orientation == .bottom })
            ?? sources.first(where: { $0.orientation == .front })
            ?? sources.first
        guard let source = preferred else { return }
        if let patterns = source.supportedPolarPatterns, patterns.contains(.cardioid) {
            try? source.setPreferredPolarPattern(.cardioid)
        }
        try? builtIn.setPreferredDataSource(source)
    }

    func currentRoute() -> RouteInfo {
        var info = RouteInfo()
        let route = session.currentRoute
        if let out = route.outputs.first {
            info.outputName = out.portName
            info.outputPort = out.portType
        }
        if let input = route.inputs.first {
            info.inputName = input.portName
            info.inputPort = input.portType
        }
        info.sampleRate = session.sampleRate
        info.ioBufferDuration = session.ioBufferDuration
        info.inputLatency = session.inputLatency
        info.outputLatency = session.outputLatency
        return info
    }

    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        onEvent?(.routeChanged(reason: reason, route: currentRoute()))
    }

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            onEvent?(.interruptionBegan)
        case .ended:
            let optRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let opts = AVAudioSession.InterruptionOptions(rawValue: optRaw)
            onEvent?(.interruptionEnded(shouldResume: opts.contains(.shouldResume)))
        @unknown default:
            break
        }
    }
}
