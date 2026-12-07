// Off-device test of SignalAnalyzer (feedback detection + metering) and presets.
import Foundation

let sr = 48_000.0
var failures = 0
func check(_ ok: Bool, _ msg: String) { print(ok ? "  ✅ \(msg)" : "  ❌ \(msg)"); if !ok { failures += 1 } }

struct Result { var detections: [(t: Double, hz: Float)] = []; var meanLevel: Float = 0; var maxPeak: Float = 0 }

/// Feeds `seconds` of signal through a fresh analyzer in tap-sized buffers.
func run(_ seconds: Double, buffer: Int = 1024, gainDB: Float = 0, _ gen: (Double) -> Float) -> Result {
    let a = SignalAnalyzer()
    var r = Result(); var levels: [Float] = []
    let total = Int(seconds * sr); var i = 0
    let gain = powf(10, gainDB / 20)
    var buf = [Float](repeating: 0, count: buffer)
    while i < total {
        let n = min(buffer, total - i)
        for k in 0..<n { buf[k] = gen(Double(i + k) / sr) }
        let out = buf.withUnsafeBufferPointer { a.process($0.baseAddress!, count: n, sampleRate: sr, gain: gain, detectFeedback: true) }
        levels += out.levels; r.maxPeak = max(r.maxPeak, out.peak)
        if let f = out.feedbackFrequency { r.detections.append((Double(i + n) / sr, f)) }
        i += n
    }
    r.meanLevel = levels.reduce(0, +) / Float(max(1, levels.count))
    return r
}

var rng = SystemRandomNumberGenerator()
func noise() -> Float { Float.random(in: -1...1, using: &rng) }

/// Speech-like: glottal harmonics (f0 gliding 110–220 Hz), formant-ish rolloff, syllable envelope, breath noise.
func speech(_ t: Double) -> Float {
    let f0 = 165 + 55 * sin(2 * .pi * 0.7 * t) + 15 * sin(2 * .pi * 3.1 * t)
    let phase = 2 * .pi * (165 * t - 55 / (2 * .pi * 0.7) * cos(2 * .pi * 0.7 * t) - 15 / (2 * .pi * 3.1) * cos(2 * .pi * 3.1 * t))
    _ = f0
    var v = 0.0
    for h in 1...25 {
        let formant = exp(-pow((Double(h) * 165 - 700) / 500, 2)) + 0.5 * exp(-pow((Double(h) * 165 - 1800) / 600, 2)) + 0.15
        v += formant / Double(h).squareRoot() * sin(Double(h) * phase)
    }
    let syllable = max(0, sin(2 * .pi * 4 * t)) // ~4 syllables/s
    return Float(0.06 * v * syllable) + 0.01 * noise()
}

print("\n▶ 1. Silence + room noise (−50 dBFS)")
let quiet = run(3) { _ in 0.003 * noise() }
check(quiet.detections.isEmpty, "no feedback reported")
check(quiet.meanLevel < 0.2, String(format: "meter near zero (%.2f)", quiet.meanLevel))

print("\n▶ 2. Meter calibration: sine 1 kHz, amplitude 0.1 (−23 dBFS RMS)")
let cal = run(1) { t in Float(0.1 * sin(2 * .pi * 1000 * t)) }
let expectedD: Double = (20 * log10(0.1 / 2.0.squareRoot()) + 60) / 60
let expected = Float(expectedD)
check(abs(cal.meanLevel - Float(expected)) < 0.02, String(format: "level %.3f ≈ expected %.3f", cal.meanLevel, Float(expected)))
check(abs(cal.maxPeak - 0.1) < 0.002, String(format: "peak %.4f ≈ 0.1", cal.maxPeak))
print("   (note: a steady pure tone IS what feedback looks like — detections here: \(cal.detections.count))")

print("\n▶ 3. Normal speech, 10 s (false-positive test)")
let sp = run(10, speech)
check(sp.detections.isEmpty, "no false feedback on speech (got \(sp.detections.count))")
check(sp.meanLevel > 0.3, String(format: "meter shows speech (mean %.2f)", sp.meanLevel))

print("\n▶ 4. Speech, then a 2.5 kHz howl builds up at t = 3 s")
let howl = run(6) { t in
    let h: Double = t < 3 ? 0 : min(0.4, 0.02 * exp((t - 3) * 6))
    return speech(t) + Float(h * sin(2 * .pi * 2500 * t))
}
if let first = howl.detections.first {
    check(first.t - 3 < 1.0, String(format: "detected %.2f s after onset", first.t - 3))
    check(abs(first.hz - 2500) / 2500 < 0.02, String(format: "frequency %.0f Hz (true 2500 Hz, notch width ±6%%)", first.hz))
} else { check(false, "howl detected") }

print("\n▶ 5. Low howl at 630 Hz under speech")
let low = run(5) { t in speech(t) + (t < 1 ? 0 : Float(0.25 * sin(2 * .pi * 630 * t))) }
if let f = low.detections.first { check(abs(f.hz - 630) / 630 < 0.03, String(format: "detected at %.0f Hz after %.2f s", f.hz, f.t - 1)) }
else { check(false, "630 Hz howl detected") }

print("\n▶ 6. Large iOS tap buffers (4800 frames ≈ 100 ms)")
let big = run(6, buffer: 4800) { t in speech(t) + (t < 3 ? 0 : Float(0.3 * sin(2 * .pi * 3150 * t))) }
if let f = big.detections.first { check(f.t - 3 < 1.2, String(format: "still detected: %.0f Hz after %.2f s", f.hz, f.t - 3)) }
else { check(false, "detected with large buffers") }
let bigSpeech = run(10, buffer: 4800, speech)
check(bigSpeech.detections.isEmpty, "no false positives with large buffers")

print("\n▶ 7. Karaoke: sustained sung note with vibrato (risk case)")
let sung = run(4) { t in
    let depth: Double = 440 * 0.012 / (2 * Double.pi * 5.5)
    let ph: Double = 2 * Double.pi * (440 * t - depth * cos(2 * Double.pi * 5.5 * t))
    var v = 0.0; for h in 1...12 { v += sin(Double(h) * ph) / Double(h) }
    return Float(0.12 * v) + 0.005 * noise()
}
print("   detections on a held note with vibrato: \(sung.detections.count)" + (sung.detections.isEmpty ? " ✅" : " ⚠️ (would add a narrow notch on the sung pitch)"))

print("\n▶ 8. Mic gain is applied to meter/peak")
let g = run(1, gainDB: 12) { t in Float(0.1 * sin(2 * .pi * 1000 * t)) }
check(abs(g.maxPeak - 0.1 * powf(10, 0.6)) < 0.01, String(format: "peak with +12 dB = %.3f", g.maxPeak))

print("\n▶ 9. Presets")
for p in VoicePreset.allCases {
    let s = p.settings(keeping: nil)
    print(String(format: "   %-11@ bass %+5.1f  mid %+5.1f  treble %+5.1f  clarity %3.0f%%  comp %3.0f%%  reverb %3.0f%%",
                 p.title as NSString, s.bassDB, s.midDB, s.trebleDB, s.clarity * 100, s.compression * 100, s.reverb * 100))
}
var custom = AudioSettings.default; custom.masterLevel = 0.35; custom.micGainDB = 6
let switched = VoicePreset.karaoke.settings(keeping: custom)
check(switched.masterLevel == 0.35 && switched.micGainDB == 6, "switching preset keeps MASTER and MIC GAIN (no sudden loudness jump)")
let data = try! JSONEncoder().encode(switched)
check(try! JSONDecoder().decode(AudioSettings.self, from: data) == switched, "settings survive save/load (JSON)")
check(AudioSettings.default.basePreset == .speech && !AudioSettings.default.isModified, "RESET AUDIO default = SPEECH, unmodified")

print("\n" + (failures == 0 ? "ALL CHECKS PASSED" : "\(failures) CHECK(S) FAILED"))
exit(failures == 0 ? 0 : 1)
