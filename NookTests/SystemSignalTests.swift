import AppIntents
import Foundation
import IOKit.ps
import ServiceManagement
import Testing
@testable import Nook

struct SystemSignalTests {
    @Test func integrationsRequireIndividualOptIn() throws {
        let options = IntegrationOptions()
        #expect(!options.foreground && !options.audio && !options.cpu)
        #expect(!options.power && !options.idle && !options.focus)
        let powerOnly = IntegrationOptions(power: true)
        let data = try JSONEncoder().encode(powerOnly)
        #expect(try JSONDecoder().decode(IntegrationOptions.self, from: data) == powerOnly)
    }

    @Test func classifyLocallyAndExcludeNookFromPlayers() {
        #expect(ForegroundKind.classify("com.apple.dt.Xcode") == .editor)
        #expect(ForegroundKind.classify("com.jetbrains.intellij") == .editor)
        #expect(ForegroundKind.classify("com.jetbrains.toolbox") == .other)
        #expect(ForegroundKind.classify("org.mozilla.firefox") == .browser)
        #expect(ForegroundKind.classify("com.apple.Safari") == .browser)
        #expect(ForegroundKind.classify("com.apple.Safari.example") == .other)
        #expect(PlayerActivity.supports("com.apple.Music"))
        #expect(PlayerActivity.supports("com.spotify.client"))
        #expect(!PlayerActivity.supports("com.meidorislav.Nook"))
        #expect(!PlayerActivity.supports("com.apple.Music.example"))
    }

    @Test func cpuUsesDeltasAcrossAllTickClassesAndRejectsBadCounters() throws {
        let start = CPUTicks(user: 100, system: 12, idle: 20, nice: 0)
        let next = CPUTicks(user: 120, system: 17, idle: 90, nice: 5)
        let load = next.utilization(since: start, smoothing: nil)
        #expect(load == 0.3)
        let peak = CPUTicks(user: 176, system: 17, idle: 90, nice: 5)
        let rise = try #require(peak.utilization(since: next, smoothing: load))
        #expect(rise == 0.545)
        let resting = CPUTicks(user: 176, system: 17, idle: 150, nice: 5)
        let fall = try #require(resting.utilization(since: peak, smoothing: rise))
        #expect(fall < rise)
        #expect(next.utilization(since: next, smoothing: nil) == nil)
        #expect(start.utilization(since: peak, smoothing: nil) == nil)
    }

    @Test func acPowerDoesNotRequireActiveChargingOrABattery() {
        #expect(PowerKind.classify(source: kIOPSACPowerValue, current: 100, maximum: 100) == .external)
        #expect(PowerKind.classify(source: kIOPSACPowerValue, current: nil, maximum: nil) == .external)
        #expect(PowerKind.classify(source: kIOPSBatteryPowerValue, current: 21, maximum: 100) == .battery)
        #expect(PowerKind.classify(source: kIOPSBatteryPowerValue, current: 8, maximum: 40) == .low)
        #expect(PowerKind.classify(source: kIOPSBatteryPowerValue, current: 0, maximum: 0) == .battery)
        #expect(PowerKind.classify(source: "unknown", current: 1, maximum: 100) == nil)
    }

    @MainActor @Test func loginReadsSystemStatusAndNeverRegistersOnLaunch() {
        var current = LoginStatus.off
        var requests: [Bool] = []
        let item = LoginItem(read: { current }, change: { enabled in
            requests.append(enabled)
            current = enabled ? .approval : .off
        })
        item.refresh()
        #expect(requests.isEmpty && item.status == .off)
        item.setEnabled(true)
        #expect(item.status == .approval && !item.failed)
        item.setEnabled(true)
        current = .on
        item.refresh()
        #expect(item.status == .on)
        current = .approval
        item.refresh()
        item.setEnabled(false)
        #expect(item.status == .off && requests == [true, false])
        #expect(LoginStatus(.notFound) == .unavailable)
        #expect(LoginStatus(.notRegistered) == .off)
        #expect(LoginStatus(.enabled) == .on)
        #expect(LoginStatus(.requiresApproval) == .approval)
    }

    @MainActor @Test func failedLoginRequestKeepsTheActualStatus() {
        let service = LoginItem(read: { .off }, change: { _ in throw CocoaError(.fileReadNoPermission) })
        service.setEnabled(true)
        #expect(service.status == .off && service.failed)
        let unavailable = LoginItem(read: { .unavailable }, change: { _ in Issue.record("Unavailable login item") })
        unavailable.setEnabled(true)
        #expect(unavailable.status == .unavailable)
    }

    @Test func gatedSamplingDoesNotTouchOtherProviders() async {
        let readers = SignalReaders(audio: { Issue.record("Audio is disabled"); return nil },
                                    cpu: { Issue.record("CPU is disabled"); return nil },
                                    idle: { 120 })
        let sample = await readers.sample(IntegrationOptions(idle: true))
        #expect(sample.idle == 120 && sample.cpu == nil && sample.audio == nil)
    }

    @MainActor @Test func focusResetsOnRemovalAndLateResponsesAreDiscarded() async throws {
        var readers = SignalReaders()
        readers.focus = { false }
        let monitor = SystemMonitor(readers: readers)
        let options = IntegrationOptions(focus: true)
        monitor.update(options, visible: true)
        let filter = NookFocusFilter()
        filter.dim = true
        _ = try await filter.perform()
        #expect(monitor.state.focus == true)
        await Task.yield()
        #expect(monitor.state.focus == true)
        _ = try await NookFocusFilter().perform()
        #expect(monitor.state.focus == false)
        monitor.update(options, visible: false)
        _ = try await filter.perform()
        #expect(monitor.state == SystemState())
    }

    @MainActor @Test func foregroundAndPowerStopOnHideAndRequireOptIn() {
        var reads = 0
        var readers = SignalReaders()
        readers.foreground = {
            reads += 1
            return .browser
        }
        readers.power = { .external }
        let monitor = SystemMonitor(readers: readers)
        let both = IntegrationOptions(foreground: true, power: true)
        monitor.update(both, visible: false)
        monitor.captureForeground()
        #expect(reads == 0 && monitor.state == SystemState())
        monitor.update(both, visible: true)
        #expect(monitor.state == SystemState(foreground: .browser, power: .external))
        #expect(reads == 1)
        monitor.update(IntegrationOptions(power: true), visible: true)
        monitor.captureForeground()
        #expect(reads == 1 && monitor.state == SystemState(power: .external))
        monitor.update(both, visible: false)
        #expect(monitor.state == SystemState())
    }

    @MainActor @Test func playbackAndIdleResetIndependently() async throws {
        let readers = SignalReaders(audio: { true }, cpu: { Issue.record("CPU is disabled"); return nil },
                                    idle: { 120 })
        let monitor = SystemMonitor(readers: readers)
        let both = IntegrationOptions(audio: true, idle: true, idleMinutes: 2)
        // A parallel scene bake can keep the main actor busy for several seconds.
        // Wait for publication instead of racing it with a polling timer.
        let (events, sender) = AsyncStream<SystemState>.makeStream()
        monitor.onChange = { sender.yield($0) }
        let timeout = Task {
            try await Task.sleep(for: .seconds(60))
            sender.finish()
        }
        defer { timeout.cancel(); sender.finish() }
        monitor.update(both, visible: true)
        var iterator = events.makeAsyncIterator()
        let first = await iterator.next()
        #expect(first != nil)
        #expect(monitor.state == SystemState(audio: true, idle: true))
        monitor.update(IntegrationOptions(audio: true), visible: true)
        #expect(monitor.state == SystemState(audio: true))
        monitor.update(both, visible: false)
        await Task.yield()
        #expect(monitor.state == SystemState())
    }
}
