import AppKit
import Combine
import IOKit.ps

/// A snapshot contains only the enabled sensors. Move potentially blocking
/// Core Audio queries off the UI thread and never queue a second sample.
struct SignalReaders: Sendable {
    var foreground: @MainActor @Sendable () -> ForegroundKind? = { ForegroundKind.current() }
    var power: @Sendable () -> PowerKind? = { PowerKind.current() }
    var focus: @Sendable () async -> Bool? = { await NookFocusFilter.dimming() }
    var audio: @Sendable () -> Bool? = { PlayerActivity.current() }
    var cpu: @Sendable () -> CPUTicks? = { CPUTicks.current() }
    var idle: @Sendable () -> TimeInterval? = { IdleTime.seconds() }

    struct Sample: Sendable {
        var audio: Bool?
        var cpu: CPUTicks?
        var idle: TimeInterval?
    }

    func sample(_ options: IntegrationOptions) async -> Sample {
        Sample(audio: options.audio ? audio() : nil,
               cpu: options.cpu ? cpu() : nil,
               idle: options.idle ? idle() : nil)
    }
}

private extension Notification.Name {
    static let nookPowerChanged = Notification.Name("Nook.powerChanged")
}

@MainActor
final class SystemMonitor: ObservableObject {
    @Published private(set) var state = SystemState()
    var onChange: (SystemState) -> Void = { _ in }

    private let readers: SignalReaders
    private var options = IntegrationOptions()
    private var observers = Set<AnyCancellable>()
    private var timer: Task<Void, Never>?
    private var filter: Task<Void, Never>?
    private var ticks: CPUTicks?
    private var lastInteraction: TimeInterval = 0
    private var localMonitor: Any?

    init(readers: SignalReaders = SignalReaders()) {
        self.readers = readers
    }

    deinit {
        timer?.cancel()
        filter?.cancel()
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }

    /// The caller sets visible to false on occlusion, display sleep and hide.
    /// Drop every reading and cancel watchers before the next visibility cycle.
    func update(_ requested: IntegrationOptions, visible: Bool) {
        let active = visible ? requested : IntegrationOptions()
        guard active != options else { return }
        options = active
        observers.removeAll()
        timer?.cancel()
        timer = nil
        filter?.cancel()
        filter = nil
        if !active.cpu { ticks = nil }
        if !active.idle { stopLocalMonitor() }

        var next = SystemState(audio: active.audio ? state.audio : nil,
                               cpu: active.cpu ? state.cpu : nil,
                               idle: active.idle ? state.idle : nil)
        if active.foreground {
            next.foreground = readers.foreground() ?? state.foreground
            let workspace = NSWorkspace.shared.notificationCenter
            workspace.publisher(for: NSWorkspace.didActivateApplicationNotification)
                .merge(with: workspace.publisher(for: NSWorkspace.didTerminateApplicationNotification))
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.captureForeground() }
                .store(in: &observers)
        }
        if active.power {
            next.power = readers.power()
            observePower()
        }
        if active.focus {
            next.focus = state.focus
            observeFocus()
        }
        if active.cpu || active.idle || active.audio {
            timer = Task { [weak self, readers] in
                while !Task.isCancelled {
                    let sample = await readers.sample(active)
                    guard !Task.isCancelled, self != nil else { return }
                    self?.receive(sample)
                    try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(150))
                }
            }
        }
        publish(next)
    }

    func captureForeground() {
        guard options.foreground, let current = readers.foreground() else { return }
        var next = state
        next.foreground = current
        publish(next)
    }

    private func publish(_ next: SystemState) {
        guard next != state else { return }
        state = next
        onChange(next)
    }

    private func observePower() {
        guard let source = IOPSNotificationCreateRunLoopSource({ _ in
            NotificationCenter.default.post(name: .nookPowerChanged, object: nil)
        }, nil)?.takeRetainedValue() else { return }
        NotificationCenter.default.publisher(for: .nookPowerChanged)
            .sink { [weak self] _ in
                guard let self, self.options.power else { return }
                var next = self.state
                next.power = self.readers.power()
                self.publish(next)
            }
            .store(in: &observers)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        AnyCancellable { CFRunLoopSourceInvalidate(source) }.store(in: &observers)
    }

    private func observeFocus() {
        NotificationCenter.default.publisher(for: NookFocusFilter.changed)
            .sink { [weak self] note in
                guard let self, self.options.focus else { return }
                self.filter?.cancel()
                var next = self.state
                next.focus = note.object as? Bool
                self.publish(next)
            }
            .store(in: &observers)
        filter = Task { [weak self, readers] in
            let dim = await readers.focus()
            guard let self, !Task.isCancelled, self.options.focus else { return }
            var next = self.state
            next.focus = dim
            self.publish(next)
        }
    }

    private func receive(_ sample: SignalReaders.Sample) {
        var next = state
        next.audio = sample.audio
        if let previous = ticks { next.cpu = sample.cpu?.utilization(since: previous, smoothing: state.cpu) }
        ticks = sample.cpu
        if options.idle {
            let threshold = TimeInterval(min(60, max(1, options.idleMinutes))) * 60
            if let elapsed = sample.idle {
                stopLocalMonitor()
                next.idle = elapsed >= threshold
            } else {
                // In a restricted session only observe activity inside Nook.
                // Pass the event through untouched without reading any fields.
                if localMonitor == nil {
                    lastInteraction = ProcessInfo.processInfo.systemUptime
                    localMonitor = NSEvent.addLocalMonitorForEvents(
                        matching: [.keyDown, .leftMouseDown, .rightMouseDown, .mouseMoved, .scrollWheel]
                    ) { [weak self] event in
                        self?.lastInteraction = ProcessInfo.processInfo.systemUptime
                        return event
                    }
                }
                next.idle = ProcessInfo.processInfo.systemUptime - lastInteraction >= threshold
            }
        }
        publish(next)
    }

    private func stopLocalMonitor() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        localMonitor = nil
    }
}
