import AVFoundation
import Foundation
import Testing
@testable import Nook

struct SoundTests {
    private let window = RoomItem(kind: .window, curtains: true)

    @Test(arguments: SoundCue.allCases)
    func bundledSource(_ cue: SoundCue) throws {
        let samples = try SoundClip.bundled(cue).samples
        let peak = samples.reduce(Float.zero) { max($0, abs($1)) }
        #expect(peak > 0.02 && peak < 1)
        if cue == .clock { #expect(samples.count == 2 * SoundClip.rate) }
        if cue.loops {
            let seam = abs(samples[0] - samples[samples.count - 1])
            #expect(seam < 0.05)
        }
    }

    @Test func initialSilenceAndIndependentFaders() throws {
        let mix = SoundMix(sky: .preset(.rainyNight), layout: RoomLayout(items: [window]),
                           switches: RoomSwitches(), orbit: .room, catPosition: .zero, catAction: .sleeping)
        var preferences = SoundPreferences()
        #expect(!preferences.enabled)
        for cue in SoundCue.allCases { #expect(mix.gains(cue, preferences: preferences) == .zero) }
        preferences.enabled = true
        let wet = mix.gains(.rain, preferences: preferences)
        let cat = mix.gains(.purr, preferences: preferences)
        #expect(wet.x > wet.y && wet.y > 0 && cat.x > 0)
        preferences[.rain] = -1
        preferences[.vinyl] = 4
        preferences[.purr] = 0.39
        let saved = try JSONEncoder().encode(preferences)
        let restored = try JSONDecoder().decode(SoundPreferences.self, from: saved)
        #expect(restored == preferences)
        #expect(restored[.vinyl] == 1)
        #expect(mix.gains(.rain, preferences: restored) == .zero)
        #expect(mix.gains(.purr, preferences: restored) == cat / 2)
        preferences.volume = 0
        #expect(mix.gains(.purr, preferences: preferences, solo: .purr) == .zero)
    }

    @Test func attachmentsCameraAndMovingSourcesAffectTheMix() {
        let deck = RoomItem(kind: .turntable, x: 1.1)
        let layout = RoomLayout(items: [window, deck])
        var state = RoomSwitches()
        var orbit = OrbitCamera.room
        var position = SIMD3<Float>(1, 0, 0)
        var prefs = SoundPreferences()
        prefs.enabled = true
        func sample(_ sky: Atmosphere, action: CatAction = .idle) -> SoundMix {
            SoundMix(sky: sky, layout: layout, switches: state, orbit: orbit,
                     catPosition: position, catAction: action)
        }
        let clear = sample(Atmosphere())
        #expect(clear.gains(.rain, preferences: prefs) == .zero)
        #expect(clear.gains(.birds, preferences: prefs).x > 0)
        #expect(clear.gains(.city, preferences: prefs) == .zero)
        #expect(clear.gains(.vinyl, preferences: prefs) == .zero)
        #expect(clear.gains(.purr, preferences: prefs).y > clear.gains(.purr, preferences: prefs).x)
        state.activate(deck)
        position.x = -1
        let sky = Atmosphere.preset(.rainyNight)
        let wet = sample(sky)
        #expect(wet.gains(.vinyl, preferences: prefs).y > wet.gains(.vinyl, preferences: prefs).x)
        #expect(wet.gains(.purr, preferences: prefs).x > wet.gains(.purr, preferences: prefs).y)
        #expect(wet.gains(.birds, preferences: prefs) == .zero)
        #expect(sample(sky, action: .jumping).gains(.purr, preferences: prefs) == .zero)
        state.activate(window, window: .curtains)
        let closed = sample(sky)
        #expect(closed.sources[.rain]?.covered == true)
        #expect(closed.gains(.rain, preferences: prefs).x < wet.gains(.rain, preferences: prefs).x)
        orbit.azimuth = 0.31
        let turned = sample(sky)
        #expect(turned.gains(.purr, preferences: prefs) != closed.gains(.purr, preferences: prefs))
        prefs.spatial = false
        let centered = turned.gains(.purr, preferences: prefs)
        #expect(centered.x == centered.y)
        let empty = SoundMix(sky: sky, layout: RoomLayout(items: []), switches: state,
                             orbit: orbit, catPosition: nil, catAction: nil)
        for cue in SoundCue.allCases where cue != .clock {
            #expect(empty.gains(cue, preferences: prefs) == .zero)
        }
    }

    @Test func thunderHasDelayAndDoesNotNeedFlashingLights() {
        var clock = ThunderClock()
        func tick(sky: Atmosphere, now: TimeInterval) -> Bool { clock.advance(sky: sky, now: now) }
        var storm = Atmosphere(weather: .storm)
        #expect(!tick(sky: storm, now: 0))
        storm.flash = 0.6
        #expect(!tick(sky: storm, now: 3))
        #expect(!tick(sky: storm, now: 3.8))
        #expect(tick(sky: storm, now: 3.9))
        #expect(!tick(sky: storm, now: 4))
        #expect(!tick(sky: Atmosphere(), now: 5))
        storm.flash = 0
        #expect(!tick(sky: storm, now: 6))
        #expect(tick(sky: storm, now: 13))
        #expect(!tick(sky: Atmosphere(), now: 40))
    }
}

@MainActor
private final class SilentDevice: SoundOutput {
    var running = false
    var starts = 0
    var fails = false
    var onStop: () -> Void = {}
    var interrupted: (@MainActor () -> Void)?

    func start(bank: SoundBank, interrupted: @escaping @MainActor () -> Void) throws {
        starts += 1
        if fails { throw CocoaError(.coderInvalidValue) }
        running = true
        self.interrupted = interrupted
    }
    func stop() { running = false; onStop() }
}

@MainActor
struct SoundRenderTests {
    private func render(_ bank: SoundBank, frames: Int) -> [Float] {
        var left = [Float](repeating: 0, count: frames)
        var right = left
        bank.render(left: &left, right: &right, count: frames)
        return left
    }

    @Test func cleanLoopSeamsRampsAndOneShots() {
        let bank = SoundBank([SoundClip(cue: .rain, samples: [0.5, 0.5, 0.5]),
                              SoundClip(cue: .switchClick, samples: [0.4, 0.2, 0.1])])
        var prefs = SoundPreferences()
        prefs.enabled = true
        var mix = SoundMix()
        mix.place(.rain, 1, at: .zero)
        bank.apply(mix, preferences: prefs)
        let fadeIn = render(bank, frames: 48000)
        #expect(fadeIn[0] > 0 && fadeIn[0] < 0.001)
        #expect(fadeIn[47999] > 0.1 && fadeIn[47999] > fadeIn[2800])
        #expect(zip(fadeIn, fadeIn.dropFirst()).allSatisfy { abs($1 - $0) < 0.001 })
        bank.apply(SoundMix(), preferences: prefs, quick: true)
        let fadeOut = render(bank, frames: 4096)
        #expect(fadeOut[0] > 0.1 && fadeOut[4095] < 0.00001)
        mix = SoundMix()
        mix.place(.switchClick, 1, at: .zero)
        bank.apply(mix, preferences: prefs)
        #expect(render(bank, frames: 32).allSatisfy { $0 == 0 })
        bank.apply(mix, preferences: prefs, trigger: .switchClick)
        let click = render(bank, frames: 32)
        #expect(click[0] > 0.01 && click.dropFirst(3).allSatisfy { $0 == 0 })
    }

    @Test func coincidentPeaksStayBelowFullScale() {
        let bank = SoundBank(SoundCue.allCases.map { SoundClip(cue: $0, samples: [1, -1]) })
        var prefs = SoundPreferences()
        prefs.enabled = true
        prefs.volume = 1
        var mix = SoundMix()
        for cue in SoundCue.allCases {
            prefs[cue] = 1
            mix.place(cue, 1, at: .zero)
        }
        bank.apply(mix, preferences: prefs)
        let samples = render(bank, frames: 8192)
        #expect(samples.last! < -0.75)
        #expect(samples.allSatisfy { $0.isFinite && abs($0) < 0.9 })
    }

    @Test func explicitPreviewEndsOnSleepAndNeverEnablesRoomSound() async throws {
        let output = SilentDevice()
        let bank = SoundBank([SoundClip(cue: .purr, samples: [0.2])])
        let audio = RoomSound(bank: bank, output: output)
        audio.setVisible(true)
        audio.setVisible(false)
        audio.preview(.wind)
        #expect(audio.unavailable.contains(.wind))
        #expect(output.starts == 0)
        audio.preview(.purr)
        #expect(output.running && audio.previewing == .purr && !audio.preferences.enabled)
        #expect(render(bank, frames: 512).last! > 0)
        audio.setSleeping(true)
        #expect(!output.running && audio.previewing == nil)
        audio.preview(.purr)
        audio.setSleeping(false)
        #expect(!output.running)
        audio.preferences.enabled = true
        #expect(!output.running)
        audio.setVisible(true)
        #expect(output.running)
        audio.setVisible(false)
        audio.setVisible(true)
        #expect(output.running && output.starts == 2)
        let (stops, sender) = AsyncStream<Void>.makeStream()
        output.onStop = { sender.yield() }
        let timeout = Task {
            try await Task.sleep(for: .seconds(60))
            sender.finish()
        }
        defer { timeout.cancel(); sender.finish() }
        audio.preferences.enabled = false
        var iterator = stops.makeAsyncIterator()
        _ = await iterator.next()
        #expect(!output.running)
    }

    @Test func outputFailureRetriesOnReopenAndConfigurationChanges() {
        let output = SilentDevice()
        let audio = RoomSound(bank: SoundBank([SoundClip(cue: .rain, samples: [0.1])]), output: output)
        output.fails = true
        audio.preferences.enabled = true
        audio.setVisible(true)
        #expect(audio.failed && !output.running)
        output.fails = false
        audio.setVisible(false)
        audio.setVisible(true)
        #expect(output.running && !audio.failed)
        output.interrupted?()
        #expect(output.running && output.starts == 3)
        audio.setSleeping(true)
    }
}

extension SoundRenderTests {
    @Test func rainyNightUsesTheBundledStereoMix() {
        let bank = SoundBank.load()
        #expect(bank.missing.isEmpty)
        let mix = SoundMix(sky: .preset(.rainyNight), layout: .starter, switches: RoomSwitches(),
                           orbit: .room, catPosition: .zero, catAction: .sleeping)
        var preferences = SoundPreferences()
        preferences.enabled = true
        bank.apply(mix, preferences: preferences)
        var left = [Float](repeating: 0, count: SoundClip.rate)
        var right = left
        bank.render(left: &left, right: &right, count: left.count)
        func power(_ samples: [Float]) -> Float { samples.reduce(0) { $0 + $1 * $1 } }
        #expect(power(left) > power(right) && power(right) > 0)
        preferences.spatial = false
        bank.apply(mix, preferences: preferences, quick: true)
        // Let the stereo gains finish their ramp across device callbacks.
        for _ in 0..<16 { bank.render(left: &left, right: &right, count: 512) }
        bank.render(left: &left, right: &right, count: left.count)
        #expect(power(left) > 0 && left.elementsEqual(right))
    }

    @Test func outputNodePlaysInOfflineMode() throws {
        let bank = SoundBank([SoundClip(cue: .rain, samples: [0.2, 0.1, 0.3])])
        var preferences = SoundPreferences()
        preferences.enabled = true
        var mix = SoundMix()
        mix.place(.rain, 1, at: [1, 1, 0])
        bank.apply(mix, preferences: preferences)
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let count: AVAudioFrameCount = 4096
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: count)
        let node = bank.source(format: format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.start()
        defer { engine.stop() }
        let block = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
        let status = try engine.renderOffline(count, to: block)
        #expect(status == .success && block.frameLength == count)
        let channels = try #require(block.floatChannelData)
        let left = channels[0][2560], right = channels[1][2560]
        #expect(right > left && left > 0)
    }
}
