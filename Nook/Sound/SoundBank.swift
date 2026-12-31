import AVFoundation
import Synchronization

/// Decode each seamless mono loop once, off the main actor. The audio device
/// can run at a different rate. AVAudioEngine converts the final stereo bus.
struct SoundClip: Sendable {
    static let rate = 48_000
    let cue: SoundCue
    let samples: [Float]

    static func bundled(_ cue: SoundCue) throws -> Self {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: cue.rawValue, withExtension: "caf")
                ?? bundle.url(forResource: cue.rawValue, withExtension: "caf", subdirectory: "Sound")
        else { throw CocoaError(.fileNoSuchFile) }
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard format.channelCount == 1, format.sampleRate == Double(rate),
              (1...Int64(rate * 120)).contains(file.length),
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))
        else { throw CocoaError(.fileReadCorruptFile) }
        try file.read(into: pcm)
        guard pcm.frameLength == file.length, let channel = pcm.floatChannelData?[0] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(pcm.frameLength)))
        guard samples.allSatisfy(\.isFinite) else { throw CocoaError(.fileReadCorruptFile) }
        return Self(cue: cue, samples: samples)
    }
}

/// One writer (main actor) publishes both gains, occlusion and event counters
/// in a single atomic word. All other mutable state belongs to the audio
/// callback. No dispatch, locks, decoding or buffer allocation while rendering.
private final class SoundVoice: @unchecked Sendable {
    let clip: SoundClip
    private let command = Atomic<UInt64>(0)
    private var applied: UInt64 = 0
    private var cursor = 0
    private var gain = SIMD2<Float>.zero
    private var tone: Float = 1
    private var filtered: Float = 0

    init(_ clip: SoundClip) {
        self.clip = clip
        if !clip.cue.loops { cursor = clip.samples.count }
    }

    @MainActor func set(_ gain: SIMD2<Float>, covered: Bool, trigger: Bool, quick: Bool) {
        func encode(_ f: Float) -> UInt64 { UInt64(min(1, max(0, f)) * 65535) }
        let count = (command.load(ordering: .relaxed) >> 34) &+ (trigger ? 1 : 0)
        var word = (count << 34) | (encode(gain.y) << 16) | encode(gain.x)
        if covered { word |= 1 << 32 }
        if quick { word |= 1 << 33 }
        command.store(word, ordering: .relaxed)
    }

    func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, count: Int) {
        let word = command.load(ordering: .relaxed)
        let goal = SIMD2(Float(word & 65535), Float((word >> 16) & 65535)) / 65535
        let loops = clip.cue.loops
        if word >> 34 != applied >> 34 {
            cursor = 0
            filtered = 0
            if !loops { gain = goal }
        }
        applied = word
        if !loops && cursor >= clip.samples.count { return }
        if goal == .zero && gain == .zero {
            if !loops { cursor = clip.samples.count }
            return
        }
        // A drawn curtain attenuates high frequencies as well as loudness.
        let cutoff: Float = word & (1 << 32) == 0 ? 1 : 0.18
        let fast = word & (1 << 33) != 0
        let rate: Float = fast || !loops ? 0.003 : 0.00029
        var position = cursor, level = gain, low = filtered, coefficient = tone
        clip.samples.withUnsafeBufferPointer { samples in
            for i in 0..<count {
                if position == samples.count {
                    if !loops { break }
                    position = 0
                }
                level += (goal - level) * rate
                coefficient += (cutoff - coefficient) * 0.0006
                low += (samples[position] - low) * coefficient
                left[i] += low * level.x
                right[i] += low * level.y
                position += 1
            }
        }
        gain = abs(level.x - goal.x) + abs(level.y - goal.y) < 0.00001 ? goal : level
        tone = coefficient
        filtered = low
        cursor = position
    }
}

final class SoundBank: Sendable {
    private let voices: [SoundVoice]
    let missing: Set<SoundCue>

    init(_ clips: [SoundClip]) {
        voices = clips.filter { !$0.samples.isEmpty }.map(SoundVoice.init)
        missing = Set(SoundCue.allCases).subtracting(voices.map { $0.clip.cue })
    }

    static func load() -> SoundBank {
        SoundBank(SoundCue.allCases.compactMap { try? SoundClip.bundled($0) })
    }

    @MainActor func apply(_ mix: SoundMix, preferences: SoundPreferences,
                          solo: SoundCue? = nil, trigger: SoundCue? = nil, quick: Bool = false) {
        for voice in voices {
            let cue = voice.clip.cue
            let gains = mix.gains(cue, preferences: preferences, solo: solo)
            let covered = solo == nil && mix.sources[cue]?.covered == true
            voice.set(gains, covered: covered, trigger: trigger == cue && gains != .zero, quick: quick)
        }
    }

    /// The device and the offline checks share this rendering path.
    func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, count: Int) {
        left.update(repeating: 0, count: count)
        right.update(repeating: 0, count: count)
        for voice in voices { voice.render(left: left, right: right, count: count) }
        // Preserve the quiet mix. A soft knee catches coincident transients
        // with no lookahead, no added latency and 1 dB of peak headroom.
        func limit(_ x: Float) -> Float {
            let over = abs(x) - 0.70
            guard over > 0 else { return x }
            return copysignf(0.70 + 0.19 * over / (0.19 + over), x)
        }
        for i in 0..<count {
            left[i] = limit(left[i])
            right[i] = limit(right[i])
        }
    }

    func source(format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frames, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard buffers.count == 2,
                  let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self)
            else { return kAudio_ParamError }
            self.render(left: left, right: right, count: Int(frames))
            return noErr
        }
    }
}
