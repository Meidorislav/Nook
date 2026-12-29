import Foundation

enum Wall: String, Codable, CaseIterable {
    case left, right
}

enum ItemKind: String, Codable, CaseIterable {
    case desk, chair, plant, bed, nightstand, rug, window

    var title: String { rawValue.capitalized }

    private var size: (width: Float, depth: Float, height: Float) {
        switch self {
        case .desk:       (1.72, 0.75, 1.41)
        case .chair:      (0.64, 0.64, 1.04)
        case .plant:      (0.52, 0.52, 1.43)
        case .bed:        (1.32, 2.04, 0.78)
        case .nightstand: (0.50, 0.50, 1.06)
        case .rug:        (1.70, 1.24, 0.02)
        case .window:     (2.50, 0.09, 1.48)
        }
    }

    /// Uniform art direction scale shared by the mesh, lights and footprint.
    var scale: Float {
        switch self {
        case .desk: 1.19
        case .chair: 1.13
        case .plant: 1.28
        case .bed: 1.08
        case .nightstand: 1.09
        case .rug: 1.15
        case .window: 1
        }
    }

    var width: Float { size.width * scale }
    var depth: Float { size.depth * scale }
    var height: Float { size.height * scale }

    init(from decoder: Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        guard let kind = Self(rawValue: name) else { throw LayoutError.missingItem(name) }
        self = kind
    }
}

struct RoomItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: ItemKind
    var x: Float = 0
    var z: Float = 0
    /// Quarter turns from +Z towards +X. Windows use wall coordinates instead.
    var turns = 0
    var wall: Wall = .left
    var offset: Float = 0.53
    var sill: Float = 0.90

    private var swapped: Bool { kind != .window && !turns.isMultiple(of: 2) }
    var width: Float { swapped ? kind.depth : kind.width }
    var depth: Float { swapped ? kind.width : kind.depth }
}

enum LayoutError: LocalizedError, Equatable {
    case unsupportedVersion(Int)
    case missingItem(String)
    case damagedFile
    case invalidItem
    case outsideFloor
    case outsideWall
    case windowOverlap
    case blockedFrame
    case overlap
    case noSpace

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version): "Room version \(version) is unsupported. Saved file preserved."
        case .missingItem(let name): "Missing item “\(name)”. Saved file preserved."
        case .damagedFile: "Cannot read the saved room. Saved file preserved."
        case .invalidItem: "Invalid item or duplicate ID."
        case .outsideFloor: "Keep the whole item on the floor."
        case .outsideWall: "Keep the frame inside the wall."
        case .windowOverlap: "Leave space between windows."
        case .blockedFrame: "Leave space for the window frame."
        case .overlap: "Leave a gap between items."
        case .noSpace: "Make more space before adding this item."
        }
    }
}

struct RoomLayout: Codable, Equatable {
    static let halfSize: Float = 2.10
    static let wallHeight: Float = 2.65
    static let trim: Float = 0.09
    static let schemaVersion = 1

    static let starter = RoomLayout(items: [
        RoomItem(kind: .desk, x: -1.51, z: 0.67, turns: 1),
        RoomItem(kind: .chair, x: -0.59, z: 1.20, turns: 3),
        RoomItem(kind: .plant, x: -1.52, z: -1.26),
        RoomItem(kind: .bed, x: 0.18, z: -1.19, turns: 1),
        RoomItem(kind: .nightstand, x: 1.71, z: -1.42),
        RoomItem(kind: .rug, x: 0.89, z: 0.99, turns: 1),
        RoomItem(kind: .window)
    ])

    let version: Int
    var items: [RoomItem]

    init(items: [RoomItem]) {
        version = Self.schemaVersion
        self.items = items
    }

    func validate() throws {
        guard version == Self.schemaVersion else { throw LayoutError.unsupportedVersion(version) }
        var identifiers = Set<UUID>()
        for (index, item) in items.enumerated() {
            guard identifiers.insert(item.id).inserted, (0..<4).contains(item.turns),
                  item.x.isFinite, item.z.isFinite, item.offset.isFinite, item.sill.isFinite
            else { throw LayoutError.invalidItem }
            if let error = Self.placementError(for: item, among: items[..<index]) {
                throw error
            }
        }
    }

    private static func placementError(for item: RoomItem, among others: ArraySlice<RoomItem>) -> LayoutError? {
        // Tolerate rounding at the limits of the shell, but treat touching solids as a collision.
        let epsilon: Float = 0.00001
        if item.kind == .window {
            guard abs(item.offset) + item.width / 2 + trim <= halfSize + epsilon,
                  item.sill >= trim - epsilon,
                  item.sill + item.kind.height + trim <= wallHeight + epsilon
            else { return .outsideWall }
        } else {
            guard abs(item.x) + item.width / 2 <= halfSize + epsilon,
                  abs(item.z) + item.depth / 2 <= halfSize + epsilon
            else { return .outsideFloor }
        }
        for other in others {
            if item.kind == .window && other.kind == .window {
                if item.wall == other.wall,
                   abs(item.offset - other.offset) < (item.width + other.width) / 2 + 2 * trim - epsilon {
                    return .windowOverlap
                }
            } else if item.kind == .window || other.kind == .window {
                let (frame, object) = item.kind == .window ? (item, other) : (other, item)
                let left = frame.wall == .left
                let nearEdge = left ? object.x - object.width / 2 : object.z - object.depth / 2
                let center = left ? object.z : object.x
                let span = left ? object.depth : object.width
                if nearEdge + halfSize <= frame.depth + epsilon,
                   object.kind.height >= frame.sill - trim - epsilon,
                   abs(center - frame.offset) <= (span + frame.width) / 2 + trim + epsilon {
                    return .blockedFrame
                }
            } else if (item.kind == .rug) == (other.kind == .rug),
                      abs(item.x - other.x) <= (item.width + other.width) / 2 + epsilon,
                      abs(item.z - other.z) <= (item.depth + other.depth) / 2 + epsilon {
                return .overlap
            }
        }
        return nil
    }

    func adding(_ kind: ItemKind) throws -> RoomLayout {
        try validate()
        var candidate = RoomItem(kind: kind)
        if kind == .window {
            let offsets = [candidate.offset] + Self.grid
            for wall in Wall.allCases {
                candidate.wall = wall
                for offset in offsets {
                    candidate.offset = offset
                    if Self.placementError(for: candidate, among: items[...]) == nil {
                        return RoomLayout(items: items + [candidate])
                    }
                }
            }
        } else {
            // Search outward from the center. Test only the new footprint at each position.
            for turns in 0...(kind.width == kind.depth ? 0 : 1) {
                candidate.turns = turns
                for point in Self.floorPositions {
                    candidate.x = point.x
                    candidate.z = point.z
                    if Self.placementError(for: candidate, among: items[...]) == nil {
                        return RoomLayout(items: items + [candidate])
                    }
                }
            }
        }
        throw LayoutError.noSpace
    }

    private static let grid: [Float] = {
        let spacing: Float = 0.05
        let steps = Int((halfSize / spacing).rounded())
        return (-steps...steps).map { Float($0) * spacing }
    }()

    private static let floorPositions: [(x: Float, z: Float)] = {
        let points = grid.flatMap { x in grid.map { z in (x: x, z: z) } }
        return points.sorted { a, b in
            a.x * a.x + a.z * a.z < b.x * b.x + b.z * b.z
        }
    }()
}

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
            guard header.version == RoomLayout.schemaVersion else {
                throw LayoutError.unsupportedVersion(header.version)
            }
            let layout = try decoder.decode(RoomLayout.self, from: data)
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
        if let previous {
            do {
                _ = try read(backup)
            } catch LayoutError.damagedFile {
                try preserveDamagedCopy(backup)
            }
            try encoder.encode(previous).write(to: backup, options: .atomic)
        } else if try read(backup) == nil {
            try data.write(to: backup, options: .atomic)
        }
        try data.write(to: primary, options: .atomic)
    }
}
