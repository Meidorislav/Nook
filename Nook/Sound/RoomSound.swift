import AVFoundation
import Combine

@MainActor
protocol SoundOutput: AnyObject {
    func start(bank: SoundBank, interrupted: @escaping @MainActor () -> Void) throws
    func stop()
}

/// Lazily create an output-only graph. Do not initialize a device, load
/// samples or subscribe to device changes until audio is requested.
@MainActor
private final class SpeakerOutput: SoundOutput {
    private var engine: AVAudioEngine?
    private var observer: NSObjectProtocol?

    func start(bank: SoundBank, interrupted: @escaping @MainActor () -> Void) throws {
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: Double(SoundClip.rate), channels: 2)!
        let source = bank.source(format: format)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        try engine.start()
        self.engine = engine
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                                          object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.engine === engine, !engine.isRunning else { return }
                self.stop()
                interrupted()
            }
        }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.stop()
        engine = nil
    }
}

@MainActor
final class RoomSound: ObservableObject {
    @Published private(set) var previewing: SoundCue?
    @Published private(set) var unavailable: Set<SoundCue> = []
    @Published private(set) var failed = false
    var preferences = SoundPreferences() {
        didSet {
            if oldValue.enabled && !preferences.enabled || preferences.master == 0 { stopPreview() }
            if oldValue != preferences { reconcile() }
        }
    }

    private let output: SoundOutput
    private var bank: SoundBank?
    private var loading = false
    private var started = false
    private var visible = false
    private var sleeping = false
    private var audition: Task<Void, Never>?
    private var fade: Task<Void, Never>?
    private var thunder = ThunderClock()
    private var mix = SoundMix()
    private var nextUpdate: TimeInterval = 0
    private var lastSwitch: SIMD3<Float>?

    init(bank: SoundBank? = nil, output: SoundOutput? = nil) {
        self.bank = bank
        self.output = output ?? SpeakerOutput()
        if let bank { unavailable = bank.missing }
    }

    private var audible: Bool {
        !sleeping && preferences.master > 0 && (previewing != nil || (visible && preferences.enabled))
    }

    func setVisible(_ value: Bool) {
        guard visible != value else { return }
        visible = value
        if !value {
            mix = SoundMix()
            lastSwitch = nil
            thunder = ThunderClock()
        }
        reconcile()
    }

    func setSleeping(_ value: Bool) {
        guard sleeping != value else { return }
        sleeping = value
        if value {
            mix = SoundMix()
            lastSwitch = nil
            thunder = ThunderClock()
            stopPreview()
        }
        reconcile()
    }

    /// Solo is explicit and time-limited, including when room sound is off.
    func preview(_ cue: SoundCue) {
        if previewing == cue { stopPreview(); return }
        guard !sleeping, preferences.master > 0, !unavailable.contains(cue) else { return }
        audition?.cancel()
        previewing = cue
        reconcile(trigger: cue)
        audition = Task { [weak self] in
            try? await Task.sleep(for: .seconds(cue == .switchClick ? 1 : 6))
            if !Task.isCancelled { self?.stopPreview() }
        }
    }

    func stopPreview() {
        guard previewing != nil else { return }
        audition?.cancel()
        audition = nil
        previewing = nil
        reconcile()
    }

    func click(at point: SIMD3<Float>) {
        guard visible, audible, started, previewing == nil else { return }
        lastSwitch = point
        mix.place(.switchClick, 1, at: point)
        bank?.apply(mix, preferences: preferences, trigger: .switchClick)
    }

    func update(sky: Atmosphere, layout: RoomLayout, switches: RoomSwitches, orbit: OrbitCamera,
                catPosition: SIMD3<Float>?, catAction: CatAction?) {
        guard visible, audible, previewing == nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= nextUpdate else { return }
        nextUpdate = now + 0.05
        mix = SoundMix(sky: sky, layout: layout, switches: switches, orbit: orbit,
                       catPosition: catPosition, catAction: catAction)
        if let lastSwitch { mix.place(.switchClick, 1, at: lastSwitch) }
        let roll = thunder.advance(sky: sky, now: now)
        bank?.apply(mix, preferences: preferences, trigger: roll ? .thunder : nil)
    }

    private func reconcile(trigger: SoundCue? = nil) {
        nextUpdate = 0
        fade?.cancel()
        fade = nil
        guard audible else {
            thunder = ThunderClock()
            guard started else { return }
            bank?.apply(SoundMix(), preferences: preferences, quick: true)
            if sleeping { stop(); return }
            // Let the device render the short mute ramp before stopping.
            fade = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(90))
                if !Task.isCancelled { self?.stop() }
            }
            return
        }
        guard let bank else {
            if loading { return }
            loading = true
            Task { [weak self] in
                let decoded = await Task.detached(priority: .userInitiated) { SoundBank.load() }.value
                guard let self else { return }
                self.loading = false
                self.bank = decoded
                self.unavailable = decoded.missing
                self.reconcile(trigger: self.previewing)
            }
            return
        }
        guard unavailable.count < SoundCue.allCases.count else { return }
        bank.apply(mix, preferences: preferences, solo: previewing, trigger: trigger, quick: true)
        guard !started else { return }
        do {
            try output.start(bank: bank) { [weak self] in
                self?.started = false
                self?.reconcile()
            }
            started = true
            if failed { failed = false }
        } catch {
            failed = true
        }
    }

    private func stop() {
        output.stop()
        started = false
    }
}
