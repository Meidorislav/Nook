import Foundation

extension RoomLayout {
    /// Try the center and the free edges around each occupied rectangle.
    /// This also finds narrow gaps that would fall between grid lines.
    private func fit(_ item: RoomItem, on parent: RoomItem?) -> RoomItem? {
        var next = item
        next.parentID = parent?.id
        let occupants = items.filter { $0.id != item.id && $0.parentID == next.parentID && !$0.kind.mounted }
        let existing = self.item(item.id) != nil
        func available() -> Bool {
            let layout = existing ? replacing(next) : RoomLayout(items: items + [next])
            return (try? layout.validate()) != nil
        }
        let w = parent?.kind.width ?? Self.halfSize * 2
        let d = parent?.kind.depth ?? Self.halfSize * 2
        for turn in 0..<4 {
            next.turns = (item.turns + turn) % 4
            if next.kind == .duvet {
                next.x = 0
                next.z = (next.turns == 0 ? 0.33 : -0.33) * next.kind.scale
                if available() { return next }
                continue
            }
            let limitX = (w - next.width) / 2
            let limitZ = (d - next.depth) / 2
            guard limitX >= 0, limitZ >= 0 else { continue }
            var xs: Set<Float> = [0, -limitX, limitX]
            var zs: Set<Float> = [0, -limitZ, limitZ]
            for sibling in occupants {
                let dx = (sibling.width + next.width) / 2 + 0.015
                let dz = (sibling.depth + next.depth) / 2 + 0.015
                xs.formUnion([sibling.x - dx, sibling.x + dx])
                zs.formUnion([sibling.z - dz, sibling.z + dz])
            }
            let points = xs.filter { abs($0) <= limitX }.flatMap { x in
                zs.filter { abs($0) <= limitZ }.map { z in SIMD2<Float>(x, z) }
            }
            for p in points.sorted(by: Self.nearer) {
                next.x = p.x
                next.z = p.y
                if available() { return next }
            }
            if next.kind != .mattress && (turn == 1 || next.width == next.depth) { break }
        }
        return nil
    }

    private static func nearer(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Bool {
        let l = a.x * a.x + a.y * a.y
        let r = b.x * b.x + b.y * b.y
        if l == r { return a.x == b.x ? a.y < b.y : a.x < b.x }
        return l < r
    }

    func transferring(_ item: RoomItem, to parent: RoomItem?) throws -> RoomItem {
        if let parent {
            guard item.kind.fits(on: parent.kind), !subtree(item.id).contains(parent.id) else {
                throw LayoutError.support
            }
        } else if !item.kind.floorItem { throw LayoutError.support }
        guard let next = fit(item, on: parent) else { throw LayoutError.noSpace }
        return next
    }

    func mounted(_ item: RoomItem, on wall: Wall) throws -> RoomItem {
        var next = item
        next.wall = wall
        let limit = Self.halfSize - item.width / 2 - item.kind.margin
        var offsets = (-32...32).map { Float($0) / 20 }.filter { abs($0) <= limit }
        offsets += [item.offset, -limit, limit]
        offsets.sort { abs($0 - item.offset) < abs($1 - item.offset) }
        let existing = self.item(item.id) != nil
        var reason: Error = LayoutError.noSpace
        for offset in offsets {
            next.offset = offset
            let candidate = existing ? replacing(next) : RoomLayout(items: items + [next])
            do {
                try candidate.validate()
                return next
            } catch { reason = error }
        }
        throw reason
    }

    func adding(_ kind: ItemKind, preferred: UUID? = nil) throws -> RoomLayout {
        try validate()
        var candidate = RoomItem(kind: kind)
        if kind.mounted {
            if kind == .poster { candidate.offset = 1.18; candidate.sill = 1.01 }
            for wall in Wall.allCases {
                if let valid = try? mounted(candidate, on: wall) { return RoomLayout(items: items + [valid]) }
            }
        } else {
            var supports = items.filter { kind.fits(on: $0.kind) }
            if let preferred, let index = supports.firstIndex(where: { $0.id == preferred }) {
                supports.insert(supports.remove(at: index), at: 0)
            }
            for support in supports {
                if let valid = fit(candidate, on: support) { return RoomLayout(items: items + [valid]) }
            }
            if kind.floorItem, let valid = fit(candidate, on: nil) { return RoomLayout(items: items + [valid]) }
            if supports.isEmpty && !kind.floorItem { throw LayoutError.support }
        }
        throw LayoutError.noSpace
    }
}
