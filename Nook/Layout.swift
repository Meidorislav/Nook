import Foundation

struct RoomLayout: Codable, Equatable {
    static let halfSize: Float = 2.10
    static let wallHeight: Float = 2.65
    static let trim: Float = 0.09
    static let schemaVersion = 2
    private static let epsilon: Float = 0.00001

    static let starter: RoomLayout = {
        var layout = furnished([
            RoomItem(kind: .desk, x: -1.51, z: 0.67, turns: 1),
            RoomItem(kind: .chair, x: -0.59, z: 1.20, turns: 3),
            RoomItem(kind: .plant, x: -1.52, z: -1.26),
            RoomItem(kind: .bed, x: 0.18, z: -1.19, turns: 1),
            RoomItem(kind: .nightstand, x: 1.71, z: -1.42),
            RoomItem(kind: .rug, x: 0.89, z: 0.99, turns: 1),
            RoomItem(kind: .window)
        ])
        if let desk = layout.items.first(where: { $0.kind == .desk }) {
            layout.items += [
                RoomItem(kind: .succulent, x: 0.72, z: -0.22, parentID: desk.id),
                RoomItem(kind: .books, x: 0.74, z: 0.19, parentID: desk.id)
            ]
        }
        if let rug = layout.items.first(where: { $0.kind == .rug }) {
            layout.items.append(RoomItem(kind: .cat, turns: 3, parentID: rug.id))
        }
        return layout
    }()

    let version: Int
    var items: [RoomItem]

    init(items: [RoomItem]) {
        version = Self.schemaVersion
        self.items = items
    }

    /// Split the original meshes in their own local coordinate systems.
    /// Keep all existing IDs, quarter turns, openings and world positions.
    private static func furnished(_ roots: [RoomItem]) -> RoomLayout {
        var result = RoomLayout(items: roots)
        for parent in roots {
            func child(_ kind: ItemKind, _ x: Float, _ z: Float, on id: UUID? = nil) -> RoomItem {
                RoomItem(kind: kind, x: x * parent.kind.scale, z: z * parent.kind.scale,
                         parentID: id ?? parent.id)
            }
            switch parent.kind {
            case .desk:
                let mat = child(.deskMat, 0, 0.15)
                result.items += [
                    child(.monitor, -0.01, -0.17), child(.deskLamp, -0.68, -0.24),
                    child(.tower, 0.54, 0), child(.mug, -0.56, 0.22), mat,
                    child(.keyboard, -0.095, 0.005, on: mat.id), child(.mouse, 0.265, -0.015, on: mat.id)
                ]
            case .bed:
                let mattress = child(.mattress, 0, 0)
                result.items += [mattress, child(.pillow, 0, -0.65, on: mattress.id),
                                 child(.duvet, 0, 0.33, on: mattress.id)]
            case .nightstand:
                result.items.append(child(.bedsideLamp, 0, -0.08))
            default: break
            }
        }
        if !roots.contains(where: { $0.kind == .window && $0.wall == .right }) {
            let print = RoomItem(kind: .poster, wall: .right, offset: 1.18, sill: 1.01)
            let decorated = RoomLayout(items: result.items + [print])
            if (try? decorated.validate()) != nil { return decorated }
        }
        return result
    }

    func upgraded() throws -> RoomLayout {
        if version == Self.schemaVersion { return self }
        guard version == 1 else { throw LayoutError.unsupportedVersion(version) }
        let legacy: [ItemKind] = [.desk, .chair, .plant, .bed, .rug, .nightstand, .window]
        guard items.allSatisfy({ legacy.contains($0.kind) && $0.parentID == nil }) else {
            throw LayoutError.damagedFile
        }
        return Self.furnished(items)
    }

    func item(_ id: UUID?) -> RoomItem? { items.first { $0.id == id } }

    func subtree(_ id: UUID) -> Set<UUID> {
        var ids: Set<UUID> = [id]
        var pending = [id]
        while let current = pending.popLast() {
            for child in items where child.parentID == current && ids.insert(child.id).inserted {
                pending.append(child.id)
            }
        }
        return ids
    }

    func replacing(_ item: RoomItem) -> RoomLayout {
        RoomLayout(items: items.map { $0.id == item.id ? item : $0 })
    }

    /// Place children in the parent's unscaled local axes. The PC sits in
    /// the bay beneath the desk instead of on its work surface.
    func pose(of item: RoomItem) -> Pose {
        var pose = Pose(x: item.x, y: 0, z: item.z, turns: item.turns)
        var child = item
        while let parent = self.item(child.parentID) {
            let delta = Pose.rotate(pose.x, pose.z, turns: parent.turns)
            pose.x = parent.x + delta.x
            pose.z = parent.z + delta.y
            pose.turns = (pose.turns + parent.turns) % 4
            if child.kind != .tower { pose.y += parent.kind.height }
            child = parent
        }
        return pose
    }

    func validate() throws {
        guard version == Self.schemaVersion else { throw LayoutError.unsupportedVersion(version) }
        var identifiers = Set<UUID>()
        for item in items {
            guard identifiers.insert(item.id).inserted, (0..<4).contains(item.turns),
                  item.x.isFinite, item.z.isFinite, item.offset.isFinite, item.sill.isFinite
            else { throw LayoutError.invalidItem }
            var seen: Set<UUID> = [item.id]
            var next = item.parentID
            while let id = next {
                guard seen.insert(id).inserted, let parent = self.item(id) else { throw LayoutError.support }
                next = parent.parentID
            }
        }

        // A rug can overlap furniture, but anything resting on it needs
        // clear floor space even when the rug is rotated or moved as a group.
        for cat in items where cat.kind == .cat && item(cat.parentID)?.kind == .rug {
            let world = pose(of: cat)
            let odd = !world.turns.isMultiple(of: 2)
            let width = odd ? cat.kind.depth : cat.kind.width
            let depth = odd ? cat.kind.width : cat.kind.depth
            for other in items where other.parentID == nil && !other.kind.mounted && other.kind != .rug {
                if abs(world.x - other.x) <= (width + other.width) / 2 + Self.epsilon,
                   abs(world.z - other.z) <= (depth + other.depth) / 2 + Self.epsilon {
                    throw LayoutError.overlap
                }
            }
        }
        let mounts = items.filter { $0.kind.mounted }
        for (index, item) in items.enumerated() {
            if item.kind.mounted {
                let margin = item.kind.margin
                guard item.parentID == nil, abs(item.offset) + item.width / 2 + margin <= Self.halfSize + Self.epsilon,
                      item.sill >= margin - Self.epsilon,
                      item.sill + item.kind.height + margin <= Self.wallHeight + Self.epsilon
                else { throw LayoutError.outsideWall }
                for other in items[..<index] where other.kind.mounted && other.wall == item.wall {
                    let gap = margin + other.kind.margin - Self.epsilon
                    if abs(item.offset - other.offset) < (item.width + other.width) / 2 + gap,
                       item.sill < other.sill + other.kind.height + gap,
                       other.sill < item.sill + item.kind.height + gap {
                        if item.kind == .window && other.kind == .window { throw LayoutError.windowOverlap }
                        throw LayoutError.mountedOverlap
                    }
                }
                continue
            }
            if let parent = self.item(item.parentID) {
                guard item.kind.fits(on: parent.kind) else { throw LayoutError.support }
                try item.checkFit(on: parent.kind)
            } else {
                guard item.kind.floorItem else { throw LayoutError.support }
                guard abs(item.x) + item.width / 2 <= Self.halfSize + Self.epsilon,
                      abs(item.z) + item.depth / 2 <= Self.halfSize + Self.epsilon else {
                    throw LayoutError.outsideFloor
                }
            }
            for other in items[..<index] where !other.kind.mounted && item.parentID == other.parentID {
                if item.parentID != nil && (item.kind == .tower) != (other.kind == .tower) { continue }
                if (item.kind == .rug) == (other.kind == .rug),
                   abs(item.x - other.x) <= (item.width + other.width) / 2 + Self.epsilon,
                   abs(item.z - other.z) <= (item.depth + other.depth) / 2 + Self.epsilon {
                    throw LayoutError.overlap
                }
            }
            let pose = pose(of: item)
            let top = pose.y + item.kind.height
            guard top <= Self.wallHeight else { throw LayoutError.outsideSupport }
            for frame in mounts {
                let left = frame.wall == .left
                let swapped = pose.turns.isMultiple(of: 2) != left
                let cross = swapped ? item.kind.depth : item.kind.width
                let span = swapped ? item.kind.width : item.kind.depth
                let nearEdge = (left ? pose.x : pose.z) - cross / 2
                if nearEdge + Self.halfSize <= frame.depth + Self.epsilon,
                   top >= frame.sill - frame.kind.margin - Self.epsilon,
                   pose.y <= frame.sill + frame.kind.height + frame.kind.margin,
                   abs((left ? pose.z : pose.x) - frame.offset) <= (span + frame.width) / 2 + frame.kind.margin {
                    throw LayoutError.blockedFrame
                }
            }
        }
    }
}

struct Pose {
    var x, y, z: Float
    var turns: Int

    static func rotate(_ x: Float, _ z: Float, turns: Int) -> SIMD2<Float> {
        switch (turns % 4 + 4) % 4 {
        case 1: [z, -x]
        case 2: [-x, -z]
        case 3: [-z, x]
        default: [x, z]
        }
    }
}

extension RoomItem {
    func checkFit(on support: ItemKind) throws {
        let tolerance: Float = 0.00001
        if kind == .duvet {
            guard turns.isMultiple(of: 2), abs(x) < tolerance,
                  abs(z - (turns == 0 ? 0.33 : -0.33) * kind.scale) < tolerance
            else { throw LayoutError.outsideSupport }
            return
        }
        let w = kind == .tower ? 1.42 * support.scale : support.width
        let d = kind == .tower ? 0.72 * support.scale : support.depth
        guard abs(x) + width / 2 <= w / 2 + tolerance, abs(z) + depth / 2 <= d / 2 + tolerance
        else { throw LayoutError.outsideSupport }
        if kind == .mattress && (abs(x) > tolerance || abs(z) > tolerance || !turns.isMultiple(of: 2)) {
            throw LayoutError.outsideSupport
        }
    }
}
