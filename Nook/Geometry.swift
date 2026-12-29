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
        if item.kind != .window {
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
        let limit = RoomLayout.halfSize - item.width / 2 - RoomLayout.trim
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
        guard kind == .window else { return [x, 0, z] }
        let y = sill + kind.height / 2
        let edge = -RoomLayout.halfSize
        return wall == .left ? [edge, y, offset] : [offset, y, edge]
    }

    var angle: Float {
        let quarterTurns = kind == .window ? (wall == .left ? 1 : 0) : turns
        return Float(quarterTurns) * .pi / 2
    }

    var hitBox: HitBox {
        let window = kind == .window
        let center = position + SIMD3<Float>(0, window ? 0 : kind.height / 2, 0)
        let size = window && wall == .left ? SIMD3(depth, kind.height, width) : SIMD3(width, kind.height, depth)
        return HitBox(name: id.uuidString, min: center - size / 2, max: center + size / 2)
    }
}
