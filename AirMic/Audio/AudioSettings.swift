import Foundation

/// Every user-adjustable parameter of the voice chain.
/// Stored in UserDefaults (only numbers — never audio).
struct AudioSettings: Codable, Equatable {
    /// Microphone pre-gain in dB.
    var micGainDB: Float = 0
    /// Master output level, 0...1 (linear, applied after the limiter).
    var masterLevel: Float = 0.8
    /// Tone controls in dB.
    var bassDB: Float = 0
    var midDB: Float = 0
    var trebleDB: Float = 0
    /// Voice clarity 0...1 (presence boost + low-mid cleanup + rumble filter).
    var clarity: Float = 0.5
    /// Compression amount 0...1 (driven by presets).
    var compression: Float = 0.5
    /// Reverb wet mix 0...1 (KARAOKE).
    var reverb: Float = 0

    /// Preset the current values started from.
    var basePreset: VoicePreset = .speech
    /// True once the user moved a slider after picking a preset.
    var isModified: Bool = false

    static let micGainRange: ClosedRange<Float> = -12...18
    static let toneRange: ClosedRange<Float> = -12...12

    static let `default` = VoicePreset.speech.settings(keeping: nil)
}

enum VoicePreset: String, Codable, CaseIterable, Identifiable {
    case speech, powerVoice, natural, karaoke

    var id: String { rawValue }

    var title: String {
        switch self {
        case .speech: return "SPEECH"
        case .powerVoice: return "POWER VOICE"
        case .natural: return "NATURAL"
        case .karaoke: return "KARAOKE"
        }
    }

    var subtitle: String {
        switch self {
        case .speech: return "Clear voice for talking"
        case .powerVoice: return "Bigger, more present voice"
        case .natural: return "Natural, minimal processing"
        case .karaoke: return "Vocals with subtle reverb"
        }
    }

    var symbol: String {
        switch self {
        case .speech: return "text.bubble.fill"
        case .powerVoice: return "bolt.fill"
        case .natural: return "leaf.fill"
        case .karaoke: return "music.mic"
        }
    }

    /// Returns the preset's values. Master level and mic gain are kept from
    /// `current` so switching presets never makes the speaker suddenly louder.
    func settings(keeping current: AudioSettings?) -> AudioSettings {
        var s = AudioSettings()
        s.basePreset = self
        s.isModified = false
        switch self {
        case .speech:
            s.bassDB = -2; s.midDB = 1; s.trebleDB = 2
            s.clarity = 0.65; s.compression = 0.55; s.reverb = 0
        case .powerVoice:
            s.bassDB = 3; s.midDB = 2; s.trebleDB = 3
            s.clarity = 0.75; s.compression = 0.85; s.reverb = 0
        case .natural:
            s.bassDB = 0; s.midDB = 0; s.trebleDB = 0
            s.clarity = 0.2; s.compression = 0.2; s.reverb = 0
        case .karaoke:
            s.bassDB = 1; s.midDB = 0; s.trebleDB = 2
            s.clarity = 0.45; s.compression = 0.6; s.reverb = 0.22
        }
        if let current {
            s.masterLevel = current.masterLevel
            s.micGainDB = current.micGainDB
        }
        return s
    }
}
