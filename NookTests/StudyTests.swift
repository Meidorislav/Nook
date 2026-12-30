import Metal
import RealityKit
import Testing
@testable import Nook

struct StudyTests {
    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func furnitureFitsItsPlacementBounds() throws {
        for kind in ItemKind.allCases where ![.cat, .window, .poster, .books, .headphones, .succulent].contains(kind) {
            let item = try Study.make(kind, daylight: 1)
            let model = try #require(item.components[ModelComponent.self])
            #expect(model.materials.count == 1)
            #expect(item.name == kind.title)
            #expect(item.position == .zero)
            let bounds = item.visualBounds(relativeTo: nil)
            let epsilon: Float = 0.0001
            if kind == .duvet {
                // The hems hang over the mattress but must clear the floor.
                #expect(bounds.min.y < -ItemKind.mattress.height)
                #expect(bounds.min.y + ItemKind.mattress.height + ItemKind.bed.height > 0)
            } else {
                #expect(abs(bounds.min.y) < epsilon, "Incorrect support plane for \(kind)")
            }
            #expect(abs(bounds.max.y - kind.height) < epsilon, "Incorrect height for \(kind)")
            #expect(bounds.min.x >= -kind.width / 2 - epsilon)
            #expect(bounds.max.x <= kind.width / 2 + epsilon)
            #expect(bounds.min.z >= -kind.depth / 2 - epsilon)
            #expect(bounds.max.z <= kind.depth / 2 + epsilon)

            for mesh in model.mesh.contents.models {
                for part in mesh.parts {
                    let vertices = Array(part.positions)
                    let indices = Array(try #require(part.triangleIndices))
                    var collapsed = 0
                    for i in stride(from: 0, to: indices.count, by: 3) {
                        let a = vertices[Int(indices[i])]
                        let b = vertices[Int(indices[i+1])]
                        let c = vertices[Int(indices[i+2])]
                        let normal = simd_cross(b-a, c-a)
                        if !(simd_length_squared(normal) > 1e-18) { collapsed += 1 }
                    }
                    #expect(collapsed == 0, "Degenerate triangles in \(kind)")
                }
            }
        }
    }

    @Test func daylightChangesSurfacesWithoutChangingThePaletteRow() {
        let palette: [UInt8] = [24, 45, 122, 255]
        for surface in StudyTexture.Surface.allCases {
            let day = StudyTexture.bake(palette: palette, surface: surface, daylight: 1)
            let shade = StudyTexture.bake(palette: palette, surface: surface, daylight: 0)
            #expect(day.count == StudyTexture.width * (surface.rows + 1) * 4)
            #expect(day.prefix(palette.count).elementsEqual(palette))
            #expect(shade.prefix(palette.count).elementsEqual(palette))
            #expect(day.reduce(0) { $0 + Int($1) } > shade.reduce(0) { $0 + Int($1) })
        }
    }

    @Test func contactAndLightFollowRealChildren() {
        func surface(_ items: [RoomItem]) -> [UInt8] {
            StudyTexture.bake(palette: [], surface: .desk, daylight: 1, children: items)
        }
        let empty = surface([])
        let left = surface([RoomItem(kind: .mug, x: -0.5)])
        let right = surface([RoomItem(kind: .mug, x: 0.5)])
        let x = StudyTexture.width / 4
        let z = StudyTexture.Surface.desk.rows / 2 + 1
        let a = (z * StudyTexture.width + x) * 4
        let b = (z * StudyTexture.width + x * 3) * 4
        #expect(left[a] < empty[a] && left[b] == empty[b])
        #expect(right[a] == empty[a] && right[b] < empty[b])
        let lamp = RoomItem(kind: .deskLamp, x: -0.5)
        let beam = ((z + 11) * StudyTexture.width + x + 6) * 4
        #expect(surface([lamp])[beam+1] > empty[beam+1])
        var turned = lamp
        turned.turns = 2
        #expect(surface([turned])[beam+1] < surface([lamp])[beam+1])
        #expect(surface([RoomItem(kind: .tower)]) == empty)
    }
}
