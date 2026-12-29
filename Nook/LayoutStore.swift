import Foundation

struct LayoutHistory {
    private(set) var current: RoomLayout
    private var past: [RoomLayout] = []
    private var future: [RoomLayout] = []

    init(_ layout: RoomLayout) { current = layout }
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    mutating func commit(_ layout: RoomLayout) throws {
        try layout.validate()
        guard layout != current else { return }
        past.append(current)
        if past.count > 64 { past.removeFirst() }
        future.removeAll()
        current = layout
    }

    mutating func undo() {
        guard let layout = past.popLast() else { return }
        future.append(current)
        current = layout
    }

    mutating func redo() {
        guard let layout = future.popLast() else { return }
        past.append(current)
        current = layout
    }
}

struct LayoutStore {
    let directory: URL
    private var primary: URL { directory.appendingPathComponent("room.json") }
    private var backup: URL { directory.appendingPathComponent("room.backup.json") }

    init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("Nook")) {
        self.directory = directory
    }

    private struct Header: Decodable { let version: Int }

    private func read(_ url: URL) throws -> RoomLayout? {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }

        let decoder = JSONDecoder()
        do {
            // Check the header before decoding fields a future version may have changed.
            let header = try decoder.decode(Header.self, from: data)
            guard header.version == 1 || header.version == RoomLayout.schemaVersion else {
                throw LayoutError.unsupportedVersion(header.version)
            }
            let layout = try decoder.decode(RoomLayout.self, from: data).upgraded()
            try layout.validate()
            return layout
        } catch LayoutError.missingItem(let name) {
            throw LayoutError.missingItem(name)
        } catch LayoutError.unsupportedVersion(let version) {
            throw LayoutError.unsupportedVersion(version)
        } catch {
            throw LayoutError.damagedFile
        }
    }

    private func preserveDamagedCopy(_ url: URL) throws {
        let quarantine = directory.appendingPathComponent("room.damaged-\(UUID()).json")
        try FileManager.default.moveItem(at: url, to: quarantine)
    }

    func load() throws -> RoomLayout {
        do {
            if let layout = try read(primary) { return layout }
        } catch LayoutError.damagedFile {
            guard let recovered = try read(backup) else { throw LayoutError.damagedFile }
            // Keep the exact damaged bytes for inspection before allowing further saves.
            try preserveDamagedCopy(primary)
            return recovered
        }
        return try read(backup) ?? .starter
    }

    func save(_ layout: RoomLayout) throws {
        try layout.validate()
        let previous = try read(primary)
        let encoder = JSONEncoder()
        let data = try encoder.encode(layout)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if previous != nil {
            do {
                _ = try read(backup)
            } catch LayoutError.damagedFile {
                try preserveDamagedCopy(backup)
            }
            // Keep the exact previous bytes, including pre-migration documents.
            try Data(contentsOf: primary).write(to: backup, options: .atomic)
        } else if try read(backup) == nil {
            try data.write(to: backup, options: .atomic)
        }
        try data.write(to: primary, options: .atomic)
    }
}
