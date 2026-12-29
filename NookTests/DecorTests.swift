import Metal
import RealityKit
import Testing
@testable import Nook

@MainActor
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct DecorTests {
    @Test func importedModelsFitTheirSupports() throws {
        for kind in [ItemKind.books, .headphones, .succulent] {
            let item = try Decor.make(kind, daylight: 1)
            let bounds = item.visualBounds(relativeTo: nil)
            let size = SIMD3(kind.width, kind.height, kind.depth)
            let center = SIMD3<Float>(0, kind.height / 2, 0)
            #expect(item.name == kind.title)
            #expect(simd_distance(bounds.extents, size) < 0.001)
            #expect(simd_distance(bounds.center, center) < 0.001)

            item.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
            let turned = item.visualBounds(relativeTo: nil)
            #expect(abs(turned.min.y) < 0.001)
            #expect(abs(turned.extents.z - kind.width) < 0.001)
            #expect(abs(turned.extents.x - kind.depth) < 0.001)
        }
    }

    @Test func lightingPreservesTheImportedPalette() throws {
        for kind in [ItemKind.books, .headphones, .succulent] {
            let day = try surface(Decor.make(kind, daylight: 1))
            let shade = try surface(Decor.make(kind, daylight: 0))
            #expect(day.color.texture != nil)
            #expect(shade.color.texture != nil)
            #expect(day.color.tint != shade.color.tint)
        }
    }

    private func surface(_ root: Entity) throws -> UnlitMaterial {
        func materials(_ node: Entity) -> [any Material] {
            let local = node.components[ModelComponent.self]?.materials ?? []
            return local + node.children.flatMap { materials($0) }
        }
        let paints = materials(root)
        #expect(paints.count == 1)
        return try #require(paints.first as? UnlitMaterial)
    }
}
