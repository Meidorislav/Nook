import Foundation
import Testing
@testable import Nook

struct LayoutTests {
    @Test func starterAndCatalogHaveValidPlacements() throws {
        let room = RoomLayout.starter
        try room.validate()
        #expect(Set(room.items.map(\.kind)) == Set(ItemKind.allCases).subtracting([.headphones, .turntable]))
        for kind in ItemKind.allCases {
            var base = RoomLayout(items: [])
            if !kind.floorItem && !kind.mounted {
                #expect(throws: LayoutError.support) { try base.adding(kind) }
                if [.mattress, .pillow, .duvet].contains(kind) {
                    base = try base.adding(.bed)
                    if kind != .mattress { base = try base.adding(.mattress) }
                } else {
                    base = try base.adding(.desk)
                }
            }
            let placed = try base.adding(kind)
            try placed.validate()
            #expect(placed.items.last?.kind == kind)
        }
        let furnished = try room.adding(.chair)
        #expect(furnished.items.filter { $0.kind == .chair }.count == 2)
        try furnished.validate()
    }

    @Test func rotationChangesBoundsAndTouchingSolidsAreRejected() throws {
        var desk = RoomItem(kind: .desk, x: 1.5)
        #expect(throws: LayoutError.outsideFloor) { try RoomLayout(items: [desk]).validate() }
        desk.turns = 1
        #expect(desk.width == ItemKind.desk.depth && desk.depth == ItemKind.desk.width)
        try RoomLayout(items: [desk]).validate()
        let chair = RoomItem(kind: .chair)
        let touching = RoomItem(kind: .chair, z: chair.depth)
        #expect(throws: LayoutError.overlap) { try RoomLayout(items: [chair, touching]).validate() }
        try RoomLayout(items: [chair, RoomItem(kind: .rug)]).validate()
        #expect(throws: LayoutError.overlap) {
            try RoomLayout(items: [RoomItem(kind: .rug), RoomItem(kind: .rug)]).validate()
        }
    }

    @Test func malformedPlacementsCannotCommit() throws {
        let chair = RoomItem(kind: .chair)
        var history = LayoutHistory(.starter)
        for items in [[chair, chair], [RoomItem(kind: .chair, turns: 4)],
                      [RoomItem(kind: .rug, x: .nan)], [RoomItem(kind: .window, sill: .infinity)]] {
            #expect(throws: LayoutError.invalidItem) { try history.commit(RoomLayout(items: items)) }
        }
        #expect(history.current == .starter && !history.canUndo)
    }

    @Test func windowTrimAndFurnitureClearanceApplyOnEitherWall() throws {
        for wall in Wall.allCases {
            let window = RoomItem(kind: .window, wall: wall, offset: -0.76, sill: 1.08)
            try RoomLayout(items: [window]).validate()
            for invalid in [RoomItem(kind: .window, wall: wall, offset: -0.77),
                            RoomItem(kind: .window, wall: wall, sill: 1.09),
                            RoomItem(kind: .window, wall: wall, sill: 0.08)] {
                #expect(throws: LayoutError.outsideWall) { try RoomLayout(items: [invalid]).validate() }
            }
            let plant = RoomItem(kind: .plant, x: wall == .left ? -1.76 : 0, z: wall == .right ? -1.76 : 0)
            for pair in [[window, plant], [plant, window]] {
                #expect(throws: LayoutError.blockedFrame) { try RoomLayout(items: pair).validate() }
            }
            let bed = RoomItem(kind: .bed, x: wall == .left ? -1.38 : 0, z: wall == .right ? -0.99 : 0)
            try RoomLayout(items: [window, bed]).validate()
        }
    }

    @Test func moveRemoveRestoreAndBranchWindowEdits() throws {
        var history = LayoutHistory(.starter)
        let both = try history.current.adding(.window)
        try history.commit(both)
        #expect(both.items.last?.wall == .right)
        // The mounted print keeps its place beside the second window.
        #expect(both.items.last?.offset == -0.75)
        #expect(both.items.dropLast().contains { $0.kind == .poster })
        #expect(throws: LayoutError.noSpace) { try both.adding(.window) }
        var moved = both
        moved.items[moved.items.count - 1].wall = .left
        #expect(throws: LayoutError.windowOverlap) { try history.commit(moved) }
        #expect(history.current == both)
        moved.items.removeAll { $0.kind == .window && $0.id != both.items.last?.id }
        try history.commit(moved)
        let closed = RoomLayout(items: moved.items.filter { $0.kind != .window })
        try history.commit(closed)
        history.undo()
        #expect(history.current == moved)
        try history.commit(moved)
        #expect(history.canRedo)
        history.redo()
        #expect(history.current == closed)
        history.undo()
        history.undo()
        #expect(history.current == both)
        try history.commit(.starter)
        #expect(!history.canRedo)
    }

    private func withStore(_ body: (LayoutStore, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(LayoutStore(directory: directory), directory.appendingPathComponent("room.json"))
    }

    @Test func relaunchRecoveryAndSubsequentSave() throws {
        try withStore { store, primary in
            #expect(try store.load() == .starter)
            let first = try RoomLayout.starter.adding(.window)
            try store.save(first)
            let latest = try first.adding(.chair)
            try store.save(latest)
            let relaunched = LayoutStore(directory: store.directory)
            #expect(try relaunched.load() == latest)
            let broken = Data("{".utf8)
            try broken.write(to: primary)
            #expect(throws: LayoutError.damagedFile) { try relaunched.save(.starter) }
            #expect(try relaunched.load() == first)
            try relaunched.save(latest)
            #expect(try relaunched.load() == latest)
            let files = try FileManager.default.contentsOfDirectory(at: store.directory, includingPropertiesForKeys: nil)
            let damaged = try #require(files.first { $0.lastPathComponent.hasPrefix("room.damaged-") })
            #expect(try Data(contentsOf: damaged) == broken)
        }
    }

    @Test func damagedBackupIsRebuiltFromValidPrimary() throws {
        try withStore { store, primary in
            try store.save(.starter)
            let broken = Data("invalid backup".utf8)
            try broken.write(to: store.directory.appendingPathComponent("room.backup.json"))
            let both = try RoomLayout.starter.adding(.window)
            try store.save(both)
            #expect(try store.load() == both)
            let files = try FileManager.default.contentsOfDirectory(at: store.directory, includingPropertiesForKeys: nil)
            let damaged = try #require(files.first { $0.lastPathComponent.hasPrefix("room.damaged-") })
            #expect(try Data(contentsOf: damaged) == broken)
            try FileManager.default.removeItem(at: primary)
            #expect(try store.load() == .starter)
        }
    }

    @Test func unsupportedFilesArePreservedEvenWithValidBackup() throws {
        try withStore { store, primary in
            try store.save(.starter)
            let json = String(decoding: try Data(contentsOf: primary), as: UTF8.self)
            let unknown = json.replacingOccurrences(of: "\"desk\"", with: "\"hammock\"")
            for (record, error) in [
                (#"{"version":3,"newFormat":[]}"#, LayoutError.unsupportedVersion(3)),
                (unknown, LayoutError.missingItem("hammock"))
            ] {
                let bytes = Data(record.utf8)
                try bytes.write(to: primary)
                #expect(throws: error) { try store.load() }
                #expect(throws: error) { try store.save(.starter) }
                #expect(try Data(contentsOf: primary) == bytes)
            }
        }
    }

    @Test func unrecoverableFileAndInvalidEditsNeverOverwriteData() throws {
        try withStore { store, primary in
            try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
            let broken = Data("unreadable".utf8)
            try broken.write(to: primary)
            #expect(throws: LayoutError.damagedFile) { try store.load() }
            #expect(throws: LayoutError.damagedFile) { try store.save(.starter) }
            #expect(throws: LayoutError.outsideFloor) {
                try store.save(RoomLayout(items: [RoomItem(kind: .desk, x: 10)]))
            }
            #expect(try Data(contentsOf: primary) == broken)
        }
    }
}
