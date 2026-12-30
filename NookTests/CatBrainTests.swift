import Foundation
import simd
import Testing
@testable import Nook

struct CatBrainTests {
    private func brain(_ room: RoomLayout = .starter) throws -> CatBrain {
        let cat = try #require(room.items.first { $0.kind == .cat })
        return CatBrain(navigation: CatNavigation(layout: room, cat: cat), seed: 782)
    }

    @Test func identicalSeedsReproduceTheWholeBehaviorCycle() throws {
        var a = try brain(), b = a
        var seen = Set<CatAction>()
        for i in 0..<12000 {
            let wet = (200..<520).contains(i)
            let sky = wet ? Atmosphere(weather: .rain) : Atmosphere()
            if i == 1250 { a.request(.greet); b.request(.greet) }
            a.tick(0.05, sky: sky)
            b.tick(0.05, sky: sky)
            guard a.frame == b.frame && a.position == b.position else {
                Issue.record("Divergence at frame \(i)")
                return
            }
            seen.insert(a.frame.action)
        }
        #expect(seen == Set(CatAction.allCases))
    }

    @Test func aGreetingCannotInterruptTheNextJump() throws {
        var cat = try brain()
        cat.request(.greet)
        for _ in 0..<100 { cat.tick(0.04, sky: Atmosphere(), attention: [0.8, 0.3]) }
        cat.request(.visit(.chair))
        var jumped = false
        for _ in 0..<300 {
            cat.tick(0.04, sky: Atmosphere(), attention: [0.8, 0.3])
            if cat.frame.action == .jumping { jumped = true }
            if cat.spot.kind == .chair { break }
        }
        #expect(jumped && cat.spot.kind == .chair)
        #expect(cat.frame.action == .sitting)
        #expect(cat.position == cat.spot.position)
    }

    @Test func aNewRequestWaitsForLandingAndPausedTimeDoesNotAdvance() throws {
        var cat = try brain()
        cat.request(.visit(.bed))
        for _ in 0..<400 {
            cat.tick(0.025, sky: Atmosphere())
            if cat.frame.action == .jumping && cat.frame.progress > 0.38 { break }
        }
        #expect(cat.frame.action == .jumping)
        let air = cat.position
        cat.request(.greet)
        cat.tick(0, sky: Atmosphere())
        #expect(cat.frame.action == .jumping && cat.position == air)
        for _ in 0..<70 where cat.frame.action == .jumping { cat.tick(0.025, sky: Atmosphere()) }
        #expect(cat.spot.kind == .bed)
        #expect(cat.frame.action == .reactingToUser)
        #expect(cat.position == cat.spot.position)
        cat.request(.nap)
        for _ in 0..<400 where cat.frame.action != .sleeping { cat.tick(0.025, sky: Atmosphere()) }
        #expect(cat.position == cat.navigation.home.position)
        #expect(cat.frame.action == .sleeping)
    }

    @Test func rainAttractsACatToAClearWindowAndNightKeepsItAsleep() throws {
        let item = RoomItem(kind: .cat)
        let layout = RoomLayout(items: [item, RoomItem(kind: .window)])
        var cat = try brain(layout)
        let dark = Atmosphere(day: 0, night: 1, deep: 1)
        for _ in 0..<1500 { cat.tick(0.05, sky: dark) }
        #expect(cat.frame.action == .sleeping)
        for _ in 0..<400 where cat.frame.action != .lookingOutside {
            cat.tick(0.05, sky: Atmosphere(weather: .downpour))
        }
        #expect(cat.frame.action == .lookingOutside && cat.spot.kind == .window)
        var closed = try brain(RoomLayout(items: [item]))
        for _ in 0..<100 { closed.tick(0.05, sky: Atmosphere(weather: .rain)) }
        #expect(closed.frame.action == .sleeping)
        for _ in 0..<8 { closed.tick(0.05, sky: Atmosphere(), attention: [0.28, 0.12]) }
        #expect(closed.frame.action == .reactingToUser)
        #expect(closed.frame.look.x > 0)
    }
}
