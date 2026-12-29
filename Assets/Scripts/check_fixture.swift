import Foundation
import RealityKit

/// Exercise the imported hierarchy and materials without starting the menu-bar app.
@main
struct CheckFixture {
    @MainActor static func main() async throws {
        let file = URL(fileURLWithPath: "Assets/Fixtures/Gauge.usdz")
        let gauge = try await Entity(contentsOf: file)
        guard let meter = gauge.findEntity(named: "Meter"),
              let axle = gauge.findEntity(named: "Axle"),
              let hinge = gauge.findEntity(named: "Hinge"),
              let pointer = hinge.findEntity(named: "Pointer") else {
            fatalError("Missing or flattened gauge hierarchy")
        }

        let tolerance: Float = 0.001
        let board = meter.visualBounds(relativeTo: nil)
        precondition(abs(board.min.y) < tolerance && abs(board.max.y - 1) < tolerance)
        precondition(abs(board.extents.y - 1) < tolerance)
        precondition(material(on: meter)?.baseColor.texture != nil)
        precondition(material(on: meter)?.metallic.scale == 0)
        precondition(material(on: axle)?.metallic.scale == 1)
        precondition(material(on: pointer)?.metallic.scale == 1)

        let center = SIMD3<Float>(0, 0.65, 0.065)
        let rest = pointer.visualBounds(relativeTo: nil)
        precondition(abs(rest.max.x - 0.35) < tolerance)
        // The parent carries Blender's conversion. Local -Y is world +Z.
        for degree in stride(from: 0, through: 90, by: 15) {
            let angle = Float(degree) * .pi / 180
            hinge.orientation = simd_quatf(angle: angle, axis: [0, -1, 0])
            let expected = center + SIMD3<Float>(cos(angle), sin(angle), 0) * 0.35
            let tip = pointer.convert(position: [0.35, 0, 0], to: nil)
            precondition(distance(expected, tip) < tolerance)
            precondition(distance(center, axle.position(relativeTo: nil)) < tolerance)
            precondition(distance(center, hinge.position(relativeTo: nil)) < tolerance)
        }
        let raised = pointer.visualBounds(relativeTo: nil)
        precondition(abs(raised.max.x - 0.036) < tolerance && abs(raised.max.y - 1) < tolerance)
        print("Meter height \(board.extents.y) m. Pointer from X \(rest.max.x) m to Y \(raised.max.y) m.")
    }

    @MainActor private static func material(on entity: Entity) -> PhysicallyBasedMaterial? {
        if let model = entity.components[ModelComponent.self] {
            return model.materials.first as? PhysicallyBasedMaterial
        }
        for child in entity.children {
            if let result = material(on: child) { return result }
        }
        return nil
    }
}
