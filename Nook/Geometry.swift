import CoreGraphics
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
    static let study = OrbitCamera(azimuth: 0.96, scale: 3.48, target: [0, 0.50, 0])

    var azimuth: Float = .pi / 4
    var elevation: Float = 32 * .pi / 180
    /// Vertical span in meters. Set the orthographic camera's scaleDirection to vertical.
    var scale: Float = 3.8
    var target = SIMD3<Float>(0, 0.65, 0)

    private var backward: SIMD3<Float> {
        SIMD3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
    }

    var position: SIMD3<Float> { target + backward * 8 }

    /// The point and viewport use the same units, with the origin at top left.
    func pick(point: CGPoint, viewport: CGSize, boxes: [HitBox]) -> String? {
        guard scale > 0, CGRect(origin: .zero, size: viewport).contains(point) else { return nil }

        // Orthographic rays share a direction. The pointer offsets the origin along the camera plane.
        let back = backward
        let right = SIMD3<Float>(cos(azimuth), 0, -sin(azimuth))
        let up = simd_cross(back, right)
        let x = Float((point.x - viewport.width / 2) / viewport.height) * scale
        let y = Float((viewport.height / 2 - point.y) / viewport.height) * scale
        let origin = position + right * x + up * y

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
