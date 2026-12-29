import Foundation
import simd

enum PanelPlacement {
    /// AppKit screen coordinates increase upward and can be negative on secondary displays.
    static func frame(anchor: CGRect, visible: CGRect, size: CGSize) -> CGRect {
        let margin: CGFloat = 6
        let bounds = visible.insetBy(dx: margin, dy: margin)
        let width = min(size.width, bounds.width)
        let height = min(size.height, bounds.height)
        let x = min(max(anchor.midX - width / 2, bounds.minX), bounds.maxX - width)
        let y = min(max(anchor.minY - margin - height, bounds.minY), bounds.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

struct OrbitCamera {
    static let room = OrbitCamera(azimuth: 0.88, elevation: 0.45, scale: 5.94, target: [0, 1.27, 0])

    var azimuth: Float = .pi / 4
    var elevation: Float = 32 * .pi / 180
    /// Vertical span in meters. Set the orthographic camera's scaleDirection to vertical.
    var scale: Float = 3.8
    var target = SIMD3<Float>(0, 0.65, 0)

    private var backward: SIMD3<Float> {
        SIMD3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
    }

    var position: SIMD3<Float> { target + backward * 8 }

    /// Keep a small margin around the cutaway at steeper viewing angles.
    var fittedSpan: Float {
        let span = 2.82 * cos(elevation) + 4.48 * (sin(azimuth) + cos(azimuth)) * sin(elevation)
        return max(Self.room.scale, span + 0.26)
    }

    /// The point and viewport use the same units, with the origin at top left.
    func pick(point: CGPoint, viewport: CGSize, boxes: [HitBox]) -> String? {
        guard scale > 0, CGRect(origin: .zero, size: viewport).contains(point) else { return nil }

        let origin = rayOrigin(point, viewport)
        let back = backward
        var nearest = Float.infinity
        var name: String?
        for box in boxes {
            if let distance = box.entryDistance(from: origin, along: -back), distance < nearest {
                nearest = distance
                name = box.name
            }
        }
        return name
    }

    private func rayOrigin(_ point: CGPoint, _ viewport: CGSize) -> SIMD3<Float> {
        // Orthographic rays share a direction. The pointer offsets the origin along the camera plane.
        let right = SIMD3<Float>(cos(azimuth), 0, -sin(azimuth))
        let up = simd_cross(backward, right)
        let x = Float((point.x - viewport.width / 2) / viewport.height) * scale
        let y = Float((viewport.height / 2 - point.y) / viewport.height) * scale
        return position + right * x + up * y
    }

    /// Keep the original grab point, even when the pointer is above the floor.
    func dragged(_ item: RoomItem, from start: CGPoint, to end: CGPoint, viewport: CGSize) -> RoomItem {
        let back = backward
        let first = rayOrigin(start, viewport)
        let last = rayOrigin(end, viewport)
        let delta = last - first
        func snap(_ value: Float) -> Float { (value * 20).rounded() / 20 }
        var result = item
        if !item.kind.mounted {
            let translation = delta - back * (delta.y / back.y)
            result.x = snap(item.x + translation.x)
            result.z = snap(item.z + translation.z)
            return result
        }

        // The first wall along the ray owns the pointer. On transfer center the
        // frame horizontally under the pointer and preserve its vertical grip.
        func hit(_ p: SIMD3<Float>) -> (wall: Wall, offset: Float, y: Float) {
            let x = (p.x + RoomLayout.halfSize) / back.x
            let z = (p.z + RoomLayout.halfSize) / back.z
            let location = p - back * min(x, z)
            return (x < z ? .left : .right, x < z ? location.z : location.x, location.y)
        }
        let a = hit(first), b = hit(last)
        let limit = RoomLayout.halfSize - item.width / 2 - item.kind.margin
        let offset = a.wall == b.wall ? item.offset + b.offset - a.offset : b.offset
        result.wall = b.wall
        result.offset = min(limit, max(-limit, snap(offset)))
        result.sill = snap(item.sill + b.y - a.y)
        return result
    }
}

struct HitBox {
    let name: String
    let min: SIMD3<Float>
    let max: SIMD3<Float>

    /// Intersect the ray's valid distance intervals across the three axis-aligned slabs.
    fileprivate func entryDistance(from origin: SIMD3<Float>, along direction: SIMD3<Float>) -> Float? {
        var entry: Float = 0
        var exit = Float.infinity
        for axis in 0..<3 {
            if abs(direction[axis]) < 1e-6 {
                guard origin[axis] >= min[axis], origin[axis] <= max[axis] else { return nil }
                continue
            }
            let a = (min[axis] - origin[axis]) / direction[axis]
            let b = (max[axis] - origin[axis]) / direction[axis]
            entry = Swift.max(entry, Swift.min(a, b))
            exit = Swift.min(exit, Swift.max(a, b))
            if entry > exit { return nil }
        }
        return entry
    }
}

extension RoomItem {
    var position: SIMD3<Float> {
        guard kind.mounted else { return [x, 0, z] }
        let y = sill + kind.height / 2
        let edge = -RoomLayout.halfSize
        return wall == .left ? [edge, y, offset] : [offset, y, edge]
    }

    var angle: Float {
        let quarterTurns = kind.mounted ? (wall == .left ? 1 : 0) : turns
        return Float(quarterTurns) * .pi / 2
    }

    var hitBox: HitBox {
        let window = kind.mounted
        let center = position + SIMD3<Float>(0, window ? 0 : kind.height / 2, 0)
        let size = window && wall == .left ? SIMD3(depth, kind.height, width) : SIMD3(width, kind.height, depth)
        return HitBox(name: id.uuidString, min: center - size / 2, max: center + size / 2)
    }
}

extension RoomLayout {
    /// The renderer and hit tests consume the same transforms. A scaled
    /// mesh never scales its children's offsets or their dimensions.
    func transform(_ item: RoomItem) -> (position: SIMD3<Float>, angle: Float) {
        if item.kind.mounted { return (item.position, item.angle) }
        let p = pose(of: item)
        return ([p.x, p.y, p.z], Float(p.turns) * .pi / 2)
    }

    var hitBoxes: [HitBox] {
        items.flatMap { item -> [HitBox] in
            if item.kind.mounted { return [item.hitBox] }
            let p = pose(of: item)
            let k = item.kind
            func box(_ x: Float, _ y: Float, _ z: Float, _ w: Float, _ h: Float, _ d: Float) -> HitBox {
                let offset = Pose.rotate(x, z, turns: p.turns)
                let center = SIMD3(p.x + offset.x, p.y + y, p.z + offset.y)
                let half = (p.turns.isMultiple(of: 2) ? SIMD3(w, h, d) : SIMD3(d, h, w)) / 2
                return HitBox(name: item.id.uuidString, min: center - half, max: center + half)
            }
            // Leave the bay open to pick the computer through the legs.
            if k == .desk {
                var parts = [box(0, k.height - 0.05, 0, k.width, 0.10, k.depth)]
                for x: Float in [-0.76, 0.76] {
                    for z: Float in [-0.28, 0.28] {
                        parts.append(box(x*k.scale, 0.41, z*k.scale, 0.09, 0.82, 0.19))
                    }
                }
                return parts
            }
            if k == .monitor {
                return [box(0, 0.37*k.scale, 0, k.width, 0.54*k.scale, 0.09),
                        box(0, 0.08, 0, 0.38, 0.16, k.depth)]
            }
            return [box(0, k.height / 2, 0, k.width, k.height, k.depth)]
        }
    }
}

extension OrbitCamera {
    /// Project the original grip onto each compatible support. Test the
    /// uppermost surface first, so a mouse can land on its mat or the desk.
    func dragged(_ item: RoomItem, in layout: RoomLayout, from start: CGPoint,
                 to end: CGPoint, viewport: CGSize) -> RoomItem {
        let group = layout.subtree(item.id)
        let supports = layout.items.filter { !group.contains($0.id) && item.kind.fits(on: $0.kind) }
        if item.parentID == nil && supports.isEmpty {
            return dragged(item, from: start, to: end, viewport: viewport)
        }

        let initial = layout.pose(of: item)
        let delta = rayOrigin(end, viewport) - rayOrigin(start, viewport)
        func target(_ support: RoomItem?) -> RoomItem {
            let frame = support.map { layout.pose(of: $0) } ?? Pose(x: 0, y: 0, z: 0, turns: 0)
            let height = frame.y + (item.kind == .tower ? 0 : support?.kind.height ?? 0)
            let translation = delta - backward * ((delta.y + initial.y - height) / backward.y)
            let local = Pose.rotate(initial.x + translation.x - frame.x,
                                    initial.z + translation.z - frame.z, turns: -frame.turns)
            var next = item
            next.parentID = support?.id
            let step: Float = support == nil ? 20 : 100
            next.x = (local.x * step).rounded() / step
            next.z = (local.y * step).rounded() / step
            return next
        }
        let highest = supports.sorted {
            layout.pose(of: $0).y + $0.kind.height > layout.pose(of: $1).y + $1.kind.height
        }
        for support in highest {
            var next = target(support)
            let dx = support.kind.width / 2, dz = support.kind.depth / 2
            guard abs(next.x) <= dx, abs(next.z) <= dz else { continue }
            if next.kind == .mattress || next.kind == .duvet {
                next.x = 0
                next.z = next.kind == .duvet ? (next.turns == 0 ? 0.33 : -0.33) * next.kind.scale : 0
            } else {
                // Reach edges even when the remaining gap is smaller than the grid.
                let mx = max(0, dx - next.width / 2), mz = max(0, dz - next.depth / 2)
                next.x = min(mx, max(-mx, next.x))
                next.z = min(mz, max(-mz, next.z))
            }
            if support.kind == .deskMat && (try? next.checkFit(on: support.kind)) == nil { continue }
            return next
        }
        return target(nil)
    }
}
