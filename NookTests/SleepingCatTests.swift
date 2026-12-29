import Metal
import RealityKit
import Testing
@testable import Nook

@MainActor
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct SleepingCatTests {
    @Test func poseFitsTheSameFootprintInEveryLight() throws {
        let kind = ItemKind.cat
        for light: Float in [1, 0.55, 0] {
            let cat = try SleepingCat.make(daylight: light)
            #expect(cat.name == kind.title)
            #expect(cat.children.isEmpty)
            let model = try #require(cat.model)
            #expect(model.materials.count == 1)
            let fur = try #require(model.materials.first as? UnlitMaterial)
            #expect(fur.color.texture != nil)

            for turns in 0..<4 {
                let item = RoomItem(kind: kind, turns: turns)
                cat.orientation = simd_quatf(angle: Float(turns) * .pi / 2, axis: [0, 1, 0])
                let bounds = cat.visualBounds(relativeTo: nil)
                #expect(simd_distance(bounds.extents, [item.width, kind.height, item.depth]) < 0.0001)
                #expect(simd_distance(bounds.center, [0, kind.height / 2, 0]) < 0.0001)
            }
        }
    }

    @Test func furAndFacialDetailsHaveFiniteArea() throws {
        let cat = try SleepingCat.make(daylight: 1)
        let model = try #require(cat.model)
        for mesh in model.mesh.contents.models {
            for part in mesh.parts {
                let vertices = Array(part.positions)
                let indices = Array(try #require(part.triangleIndices))
                let areas = stride(from: 0, to: indices.count, by: 3).map { i in
                    let a = vertices[Int(indices[i])]
                    let b = vertices[Int(indices[i+1])]
                    let c = vertices[Int(indices[i+2])]
                    return simd_length_squared(simd_cross(b-a, c-a))
                }
                #expect(!areas.isEmpty)
                #expect(areas.allSatisfy { $0.isFinite && $0 > 1e-18 })
            }
        }
    }
}
