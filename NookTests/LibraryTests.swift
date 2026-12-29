import Foundation
import Testing
@testable import Nook

@MainActor
struct LibraryTests {
    private func withLibrary(_ body: (RoomLibrary, LayoutStore, UserDefaults) throws -> Void) throws {
        let suite = "NookTests." + UUID().uuidString
        let preferences = try #require(UserDefaults(suiteName: suite))
        let directory = URL.temporaryDirectory.appendingPathComponent(suite)
        defer {
            preferences.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = LayoutStore(directory: directory)
        try body(RoomLibrary(store: store, preferences: preferences), store, preferences)
    }

    @Test func copiesPersistIndependentlyAndPreserveTheOriginal() throws {
        try withLibrary { library, root, preferences in
            let original = library.selectedID
            let layout = RoomLayout(items: [RoomItem(kind: .chair)])
            try root.save(layout)
            try library.rename(original, to: "Morning")
            let copy = try library.duplicate(layout, named: "  Evening  ")
            #expect(copy.name == "Evening")
            try library.select(copy.id) { target in
                let contents = try target.load()
                #expect(contents == layout)
            }
            #expect(library.name == "Evening")
            let changed = RoomLayout(items: [RoomItem(kind: .plant)])
            try library.current.save(changed)
            try library.rename(copy.id, to: "Garden")
            let reopened = RoomLibrary(store: root, preferences: preferences)
            #expect(reopened.name == "Garden")
            #expect(try reopened.current.load() == changed)
            try reopened.select(original) { target in
                #expect(target.directory == root.directory)
                let contents = try target.load()
                #expect(contents == layout)
            }
            #expect(reopened.name == "Morning")
        }
    }

    @Test func trashRequiresAnInactiveCopyAndRestoreRetainsTheLayout() throws {
        try withLibrary { library, root, preferences in
            let original = library.selectedID
            let copy = try library.duplicate(.starter, named: "Second")
            try library.select(copy.id) { _ in }
            for protected in [original, copy.id] {
                #expect(throws: RoomLibrary.Failure.protectedRoom) {
                    try library.setArchived(true, for: protected)
                }
            }
            try library.select(original) { _ in }
            try library.setArchived(true, for: copy.id)
            let reopened = RoomLibrary(store: root, preferences: preferences)
            #expect(throws: RoomLibrary.Failure.unavailable) {
                try reopened.select(copy.id) { _ in Issue.record("Opened an archived room") }
            }
            try reopened.setArchived(false, for: copy.id)
            try reopened.select(copy.id) { target in
                let contents = try target.load()
                #expect(contents == .starter)
            }
        }
    }

    @Test func badNamesAndFailedSavesDoNotPublishACopy() throws {
        try withLibrary { library, _, _ in
            for name in [" ", "A\nB", String(repeating: "a", count: 33)] {
                #expect(throws: RoomLibrary.Failure.invalidName) {
                    try library.duplicate(.starter, named: name)
                }
            }
            #expect(throws: RoomLibrary.Failure.duplicateName) {
                try library.duplicate(.starter, named: "  MY ROOM ")
            }
            let badLayout = RoomLayout(items: [RoomItem(kind: .chair, x: 9)])
            #expect(throws: LayoutError.outsideFloor) {
                try library.duplicate(badLayout, named: "Broken")
            }
            #expect(library.rooms.count == 1)
        }
    }

    @Test func switchingFailureNeverChangesActiveRoomOrOverwritesFutureData() throws {
        try withLibrary { library, root, preferences in
            let old = library.selectedID
            let copy = try library.duplicate(.starter, named: "Second")
            #expect(throws: RoomLibrary.Failure.unsaved) {
                try library.select(copy.id) { _ in throw RoomLibrary.Failure.unsaved }
            }
            let url = root.directory.appendingPathComponent("Layouts/\(copy.id.uuidString)/room.json")
            let future = Data(#"{"version":999}"#.utf8)
            try future.write(to: url)
            #expect(throws: LayoutError.unsupportedVersion(999)) {
                try library.select(copy.id) { _ = try $0.load() }
            }
            #expect(library.selectedID == old)
            #expect(RoomLibrary(store: root, preferences: preferences).selectedID == old)
            #expect(try Data(contentsOf: url) == future)
        }
    }

    @Test func switchingFromTheEditorResetsHistoryAndSavesToTheSelectedRoom() throws {
        try withLibrary { _, root, _ in
            let original = RoomLayout(items: [RoomItem(kind: .chair)])
            try root.save(original)
            let controls = Controls(store: root)
            let library = controls.library
            let first = library.selectedID
            defer { try? library.select(first) { _ in } }
            controls.toggleEditing()
            let copy = try library.duplicate(controls.layout, named: "Reading room")
            controls.refresh = { _ in throw CocoaError(.coderInvalidValue) }
            #expect(throws: CocoaError.self) {
                try library.select(copy.id, using: controls.switchRoom)
            }
            #expect(library.selectedID == first)
            controls.refresh = { _ in }
            try library.select(copy.id, using: controls.switchRoom)
            controls.add(.plant)
            #expect(controls.history.canUndo)
            #expect(try root.load() == original)
            #expect(Controls(store: root).layout == controls.layout)
            try library.select(first, using: controls.switchRoom)
            #expect(controls.layout == original)
            #expect(controls.selection == nil && !controls.history.canUndo)
        }
    }

    @Test func invalidOrChangedIndexStaysIntact() throws {
        try withLibrary { library, root, preferences in
            let other = RoomLibrary(store: root, preferences: preferences)
            try other.rename(other.selectedID, to: "Changed")
            #expect(throws: RoomLibrary.Failure.changedIndex) {
                try library.rename(library.selectedID, to: "New")
            }
            let url = root.directory.appendingPathComponent("Layouts/index.json")
            for bytes in [Data("{".utf8), Data(#"{"version":999,"rooms":[]}"#.utf8)] {
                try bytes.write(to: url)
                let reopened = RoomLibrary(store: root, preferences: preferences)
                #expect(reopened.warning != nil)
                #expect(throws: RoomLibrary.Failure.unreadableIndex) {
                    try reopened.duplicate(.starter, named: "New copy")
                }
                #expect(try Data(contentsOf: url) == bytes)
            }
        }
    }
}
