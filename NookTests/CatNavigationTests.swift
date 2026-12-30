import Foundation
import simd
import Testing
@testable import Nook

struct CatNavigationTests {
    private func graph(_ items: [RoomItem]) throws -> CatNavigation {
        let layout = RoomLayout(items: items)
        try layout.validate()
        let cat = try #require(layout.items.first { $0.kind == .cat })
        return CatNavigation(layout: layout, cat: cat)
    }

    @Test func starterVisitsTheQuiltAndSeatWithoutWalkingThroughTheChairBack() throws {
        let room = RoomLayout.starter
        let nav = try graph(room.items)
        #expect(nav.home.kind == .rug && nav.home.yaw == 0)
        #expect(nav.floorHeight(at: nav.home.position) == ItemKind.rug.height)
        #expect(nav.floorHeight(at: .zero) == 0)
        let bed = try #require(nav.spots.first { $0.kind == .bed })
        let chair = try #require(nav.spots.first { $0.kind == .chair })
        #expect(bed.position.y > ItemKind.bed.height + ItemKind.mattress.height)
        #expect(abs(chair.position.y - 0.551 * ItemKind.chair.scale) < 0.001)
        #expect(!nav.spots.contains { $0.kind == .desk || $0.kind == .window })
        let back = try #require(room.item(chair.support))
        for target in [bed, chair] {
            let path = try #require(nav.route(from: nav.home, to: target))
            #expect(path.last?.target == target)
            #expect(path.last?.jump ?? 0 > 0)
            var start = nav.home.position
            for step in path {
                let end = step.target.position
                for index in 0...100 {
                    let t = Float(index) / 100
                    let pos = start + (end - start) * t
                    let y = pos.y + step.jump * 4 * t * (1 - t)
                    let overBack = abs(pos.x - (back.x + 0.24 * back.kind.scale)) < 0.25 &&
                        abs(pos.z - back.z) < 0.40
                    #expect(!overBack || y >= back.kind.height)
                }
                start = end
            }
        }
        let repeatGraph = try graph(room.items)
        for a in [nav.home] + nav.spots {
            for b in [nav.home] + nav.spots {
                let forward = try #require(nav.route(from: a, to: b))
                #expect(forward == repeatGraph.route(from: a, to: b))
                #expect(a == b ? forward.isEmpty : forward.last?.target == b)
            }
        }
    }

    @Test func cornersAllowWalkingAroundABarrierButClosedAislesStayUnreachable() throws {
        let cat = RoomItem(kind: .cat, z: 1.52)
        let plants = (-2...2).map { RoomItem(kind: .plant, x: Float($0) * 0.83) }
        let nav = try graph([cat, plants[2]])
        let beyond = try #require(nav.spots.first { $0.position.z < -1 && $0.position.x == 0 })
        let path = try #require(nav.route(from: nav.home, to: beyond))
        #expect(path.count > 1)
        #expect(path.allSatisfy { $0.jump == 0 })
        var start = nav.home.position
        for step in path {
            let end = step.target.position
            for i in 0...32 {
                let p = start + (end - start) * (Float(i) / 32)
                #expect(max(abs(p.x), abs(p.z)) > ItemKind.plant.width / 2 + 0.32)
            }
            start = end
        }
        let closed = try graph([cat] + plants)
        #expect(!closed.spots.contains { $0.position.z < 0 })
        #expect(closed.route(from: closed.home, to: beyond) == nil)
    }

    @Test func bothSillsFollowTheOpeningsAndCheckTheWholeFlight() throws {
        let cat = RoomItem(kind: .cat, x: 0.65, z: 0.7)
        var window = RoomItem(kind: .window, wall: .left, offset: 0.45, sill: 1.02)
        let other = RoomItem(kind: .window, wall: .right, offset: -0.5, sill: 0.72)
        let nav = try graph([cat, window, other])
        for item in [window, other] {
            let ledge = try #require(nav.spots.first { $0.support == item.id })
            #expect(ledge.kind == .window && ledge.position.y == item.sill)
            let left = item.wall == .left
            #expect(ledge.yaw == (left ? -.pi / 2 : .pi))
            let path = try #require(nav.route(from: nav.home, to: ledge))
            let jump = try #require(path.last)
            #expect(jump.jump > 0)
            let start = path.dropLast().last?.target.position ?? nav.home.position
            for i in 0...100 {
                let t = Float(i) / 100
                let p = start + (ledge.position - start) * t
                let y = p.y + jump.jump * 4 * t * (1 - t)
                let depth = (left ? p.x : p.z) + RoomLayout.halfSize
                if depth < 0.70 { #expect(y + 0.001 >= item.sill) }
                #expect(y < RoomLayout.wallHeight - 0.58)
            }
        }
        let old = try #require(nav.spots.first { $0.support == window.id })
        window.wall = .right
        window.offset = -0.15
        window.sill = 0.55
        let moved = try graph([cat, window])
        #expect(moved.route(from: moved.home, to: old) == nil)
        let new = try #require(moved.spots.first { $0.support == window.id })
        #expect(new.position.z == -RoomLayout.halfSize + 0.30)
        #expect(new.position.y == window.sill)
        let removed = try graph([cat])
        #expect(removed.route(from: new, to: removed.home) == nil)
        #expect(!removed.spots.contains { $0.kind == .window })
    }

    @Test func deskAndSillRespondToOccupantsAndRotation() throws {
        let cat = RoomItem(kind: .cat, x: 1.32, z: 1.35)
        let desk = RoomItem(kind: .desk, x: -1.51, turns: 1)
        let window = RoomItem(kind: .window)
        let items = [cat, desk, window]
        let nav = try graph(items)
        let depth = CatNavigation.shelfDepth(for: window, in: RoomLayout(items: items))
        #expect(depth < 0.15 && depth >= window.depth)
        #expect(!nav.spots.contains { $0.kind == .window })
        let perch = try #require(nav.spots.first { $0.support == desk.id })
        #expect(perch.position.y == desk.kind.height)
        #expect(perch.yaw == .pi / 2)
        let screens = [-0.2, 0.2].map {
            RoomItem(kind: .monitor, x: 0, z: Float($0), parentID: desk.id)
        }
        let occupied = try graph(items + screens)
        #expect(!occupied.spots.contains { $0.support == desk.id })
        #expect(occupied.route(from: occupied.home, to: perch) == nil)
        let clear = try graph([cat, window])
        #expect(clear.spots.contains { $0.support == window.id })
    }

    @Test func rotationAndRemovingBeddingChangeLandingHeightAndPawPosition() throws {
        let cat = RoomItem(kind: .cat, x: 1.52, z: 1.52)
        var bed = RoomItem(kind: .bed)
        let mattress = RoomItem(kind: .mattress, parentID: bed.id)
        let duvet = RoomItem(kind: .duvet, z: 0.33 * ItemKind.duvet.scale, parentID: mattress.id)
        for turns in 0..<4 {
            bed.turns = turns
            let nav = try graph([cat, bed, mattress, duvet])
            let target = try #require(nav.spots.first { $0.support == bed.id })
            let offset = Pose.rotate(0, 0.36, turns: turns)
            #expect(target.position.x == offset.x && target.position.z == offset.y)
            let flat = try graph([cat, bed, mattress])
            let lower = try #require(flat.spots.first { $0.support == bed.id })
            #expect(lower.position.y < target.position.y)
            #expect(flat.route(from: target, to: flat.home) == nil)
        }
    }
}
