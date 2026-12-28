#if !SWIFT_PACKAGE
import AppKit
import Metal
import Testing
@testable import Nook

/// Requires the Xcode app host and a logged-in desktop with a Metal device.
@MainActor
struct PanelLifecycleTests {
    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func panelPausesAndResumes() async throws {
        let app = try #require(NSApplication.shared.delegate as? NookApp)
        let controls = app.controls
        defer {
            app.hide()
            controls.pinned = false
        }

        app.hide()
        controls.pinned = true
        app.toggle()
        #expect(controls.visible)
        try await waitForSubmission(in: app.room)
        #expect(app.room.layer?.contentsScale == app.room.window?.backingScaleFactor)
        #expect(app.room.drawableSize.width > 0)

        let center = NSWorkspace.shared.notificationCenter
        center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        #expect(app.room.isPaused)
        center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        try await waitForSubmission(in: app.room)

        app.toggle()
        #expect(!controls.visible)
        #expect(app.room.isPaused)
        let count = app.room.submissions
        try await Task.sleep(for: .milliseconds(150))
        #expect(app.room.submissions == count)

        app.show()
        try await waitForSubmission(in: app.room)
        let outside = NSPoint(x: -100_000, y: -100_000)
        app.dismissIfTransient(at: outside)
        #expect(controls.visible)
        controls.pinned = false
        app.dismissIfTransient(at: outside)
        #expect(!controls.visible)
        #expect(app.room.isPaused)
    }

    private func waitForSubmission(in view: RoomView) async throws {
        let count = view.submissions
        for _ in 0..<150 {
            if view.submissions > count { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("No new Metal submissions in three seconds")
    }
}
#endif
