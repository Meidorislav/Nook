import Testing
@testable import Nook

struct FrameClockTests {
    @Test func noFramesBeforeShowingOrAfterHiding() {
        var clock = FrameClock()
        #expect(clock.step(at: 0) == nil)
        clock.setRunning(true)
        #expect(clock.step(at: 1) == 0)
        clock.setRunning(false)
        #expect(clock.step(at: 2) == nil)
    }

    @Test func reopeningDoesNotReplayElapsedTime() {
        var clock = FrameClock()
        clock.setRunning(true)
        _ = clock.step(at: 0)
        clock.setRunning(true)
        #expect(clock.step(at: 0.02) == 0.02)
        clock.setRunning(false)
        clock.setRunning(true)
        #expect(clock.step(at: 86_400) == 0)
    }

    @Test func aStallOrClockReversalCannotAdvanceAnUnboundedStep() {
        var clock = FrameClock()
        clock.setRunning(true)
        _ = clock.step(at: 1)
        #expect(clock.step(at: 2) == 0.1)
        #expect(clock.step(at: 1.99) == 0)
    }
}
