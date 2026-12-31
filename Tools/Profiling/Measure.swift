import ScreenCaptureKit

@MainActor
enum Measurements {
    static var presentations: [Double] = []
    static func usage() -> rusage_info_v6 {
        var info = rusage_info_v6()
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V6, $0)
            }
        }
        precondition(status == 0)
        return info
    }
}

extension NookApp {
    func measure() async throws {
        let start = CACurrentMediaTime()
        let args = CommandLine.arguments
        let trace = args.contains("--trace")
        let capture = args.contains("--capture")
        func log(_ text: String) {
            print(String(format: "%.3f ", CACurrentMediaTime() - start) + text)
            fflush(stdout)
        }
        func wait(_ ms: Int) async throws { try await Task.sleep(for: .milliseconds(ms)) }
        func phase(_ name: String, _ ms: Int) async throws {
            log(name)
            let count = room.submissions
            let a = Measurements.usage()
            let t = CACurrentMediaTime()
            let cpu = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
            try await wait(ms)
            let seconds = CACurrentMediaTime() - t
            let cpuSeconds = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - cpu) * 1e-9
            let b = Measurements.usage()
            let times = Measurements.presentations.filter { $0 >= t }.sorted()
            let intervals = zip(times.dropFirst(), times).map { ($0 - $1) * 1000 }.sorted()
            func p(_ q: Double) -> Double {
                intervals.isEmpty ? 0 : intervals[Int(q * Double(intervals.count - 1))]
            }
            log(String(format: "%@ n=%d fps=%.2f p50/95/99=%.2f/%.2f/%.2f CPU=%.3f%% MB=%.2f peak=%.2f energy=%.3fmW wakes=%d",
                       name, room.submissions - count, Double(times.count) / seconds, p(0.5), p(0.95), p(0.99),
                       cpuSeconds * 100 / seconds, Double(b.ri_phys_footprint) / 1e6,
                       Double(b.ri_lifetime_max_phys_footprint) / 1e6, Double(b.ri_energy_nj - a.ri_energy_nj) / seconds / 1e6,
                       Int(b.ri_interrupt_wkups - a.ri_interrupt_wkups)))
            if name == "hidden" { precondition(room.isPaused && room.submissions == count) }
        }
        func shot(_ name: String) async throws {
            let content = try await SCShareableContent.currentProcess
            guard let window = content.windows.first(where: { $0.windowID == panel.windowNumber }) else {
                throw CocoaError(.coderValueNotFound)
            }
            let c = SCStreamConfiguration()
            c.showsCursor = false
            c.ignoreShadowsSingleWindow = true
            c.width = Int(panel.frame.width * panel.backingScaleFactor)
            c.height = Int(panel.frame.height * panel.backingScaleFactor)
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: c)
            let url = URL(fileURLWithPath: name + ".png")
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: url)
        }
        controls.pinned = true
        controls.setLighting(.morning)
        controls.environment.clock.paused = capture
        controls.preferences.language = .en
        log("show")
        show()
        try await wait(trace ? 1100 : 2400)
        guard let first = Measurements.presentations.first else { throw CocoaError(.coderInvalidValue) }
        log("first=\(first-start) size=\(panel.frame.size) scale=\(panel.backingScaleFactor) drawable=\(room.drawableSize)")
        if capture { try await shot("morning") }
        if !capture {
            try await phase("clear", trace ? 2300 : 7000)
            if !trace {
                controls.fps = 30
                try await wait(400)
                try await phase("economy", 5000)
                controls.fps = 60
                controls.environment.clock.paused = true
                try await wait(900)
                try await phase("paused", 4000)
                controls.environment.clock.paused = false
            }
        }
        controls.setLighting(.rainyNight)
        controls.environment.clock.override = .downpour
        controls.environment.clock.windy = true
        var busy = RoomLayout.starter
        busy.items.removeAll { $0.kind == .poster }
        busy = try busy.adding(.window)
        for i in busy.items.indices where busy.items[i].kind == .window {
            busy.items[i].stringLights = true
            busy.items[i].curtains = true
        }
        for kind in [ItemKind.turntable, .headphones, .books, .plant] { busy = try busy.adding(kind) }
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LayoutStore(directory: directory)
        try store.save(busy)
        try controls.switchRoom(to: store)
        controls.activate(busy.items.first { $0.kind == .turntable }?.id)
        log("busy items=\(busy.items.count)")
        try await wait(1000)
        if capture { try await shot("rain"); hide(); return }
        try await phase("rain", trace ? 2300 : 7000)
        hide()
        try await wait(800)
        try await phase("hidden", trace ? 3300 : (args.contains("--long") ? 90000 : 10000))
        for _ in 1...(trace ? 1 : 5) {
            let t = CACurrentMediaTime()
            show()
            try await wait(500)
            guard let first = Measurements.presentations.first(where: { $0 >= t }) else {
                throw CocoaError(.coderValueNotFound)
            }
            log(String(format: "warm=%.2fms", (first-t)*1000))
            hide()
            try await wait(500)
        }
    }
}
