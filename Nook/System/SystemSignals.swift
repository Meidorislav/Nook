import AppKit
import CoreAudio
import IOKit.ps

/// These are the only signal values stored in the user's preferences.
struct IntegrationOptions: Codable, Equatable, Sendable {
    var foreground = false
    var audio = false
    var cpu = false
    var power = false
    var idle = false
    var focus = false
    var idleMinutes = 5
}

/// A missing value leaves the corresponding manual scene control in charge.
struct SystemState: Equatable, Sendable {
    var foreground: ForegroundKind?
    var audio: Bool?
    var cpu: Float?
    var power: PowerKind?
    var idle: Bool?
    var focus: Bool?
}

enum ForegroundKind: Equatable, Sendable {
    case editor, browser, other

    static func classify(_ identifier: String) -> Self {
        let id = identifier.lowercased()
        switch id {
        case "com.apple.dt.xcode", "com.microsoft.vscode", "com.microsoft.vscodeinsiders",
             "com.vscodium", "com.todesktop.230313mzl4w4u92", "dev.zed.zed", "dev.zed.zed-preview",
             "com.sublimetext.4", "com.sublimetext.3", "com.google.android.studio", "com.panic.nova":
            return .editor
        case "com.apple.safari", "com.apple.safaritechnologypreview", "com.google.chrome",
             "com.google.chrome.canary", "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition",
             "org.chromium.chromium", "com.brave.browser", "com.microsoft.edgemac", "company.thebrowser.browser",
             "com.operasoftware.opera", "com.vivaldi.vivaldi", "app.zen-browser.zen":
            return .browser
        default:
            return id.hasPrefix("com.jetbrains.") && !id.hasPrefix("com.jetbrains.toolbox") ? .editor : .other
        }
    }

    @MainActor static func current() -> Self? {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current,
              !app.isTerminated, let id = app.bundleIdentifier else { return nil }
        return classify(id)
    }
}

enum PowerKind: Equatable, Sendable {
    case external, battery, low

    static func classify(source: String, current: Int?, maximum: Int?) -> Self? {
        if source == kIOPSACPowerValue { return .external }
        guard source == kIOPSBatteryPowerValue else { return nil }
        guard let current, let maximum, maximum > 0, current >= 0, current <= maximum else { return .battery }
        return Double(current) / Double(maximum) <= 0.2 ? .low : .battery
    }

    static func current() -> Self? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? else { return nil }
        let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] ?? []
        let battery = sources.lazy.compactMap {
            IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
        }.first { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }
        return classify(source: source, current: battery?[kIOPSCurrentCapacityKey] as? Int,
                        maximum: battery?[kIOPSMaxCapacityKey] as? Int)
    }
}

struct CPUTicks: Sendable {
    let user, system, idle, nice: UInt32

    static func current() -> Self? {
        var ticks = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: ticks) / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &ticks) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, count >= 4 else { return nil }
        let values = ticks.cpu_ticks
        return CPUTicks(user: values.0, system: values.1, idle: values.2, nice: values.3)
    }

    func utilization(since previous: Self, smoothing old: Float?) -> Float? {
        guard user >= previous.user, system >= previous.system, idle >= previous.idle,
              nice >= previous.nice else { return nil }
        let busy = UInt64(user - previous.user) + UInt64(system - previous.system) + UInt64(nice - previous.nice)
        let total = busy + UInt64(idle - previous.idle)
        guard total > 0 else { return nil }
        let sample = Float(busy) / Float(total)
        guard let old else { return sample }
        return old + 0.35 * (sample - old)
    }
}

enum PlayerActivity {
    static func supports(_ bundle: String) -> Bool {
        switch bundle.lowercased() {
        case "com.apple.music", "com.spotify.client", "org.videolan.vlc", "com.colliderli.iina",
             "com.apple.podcasts", "com.apple.quicktimeplayerx", "com.tidal.desktop", "com.foobar2000.mac":
            true
        default:
            false
        }
    }

    /// Check only a known player's output-running bit. No audio taps, streams or metadata.
    static func current() -> Bool? {
        guard let processes = try? AudioHardwareSystem.shared.processes else { return nil }
        var available = processes.isEmpty
        for process in processes {
            guard let id = try? process.bundleID else { continue }
            available = true
            guard supports(id), let pid = try? process.pid, pid != getpid() else { continue }
            guard let playing = try? process.isRunningOutput else { return nil }
            if playing { return true }
        }
        return available ? false : nil
    }
}

enum IdleTime {
    static func seconds() -> TimeInterval? {
        guard let event = CGEventType(rawValue: UInt32.max) else { return nil }
        let seconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: event)
        return seconds.isFinite && seconds >= 0 && seconds <= ProcessInfo.processInfo.systemUptime ? seconds : nil
    }
}
