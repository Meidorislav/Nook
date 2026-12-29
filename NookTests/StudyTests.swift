import Metal
import RealityKit
import Testing
@testable import Nook

struct StudyTests {
    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func furnitureFitsItsPlacementBounds() throws {
        for kind in ItemKind.allCases where kind != .window {
            let item = try Study.make(kind, daylight: 1)
            let model = try #require(item.components[ModelComponent.self])
            #expect(model.materials.count == 1)
            #expect(item.name == kind.title)
            #expect(item.position == .zero)
            let bounds = item.visualBounds(relativeTo: nil)
            let epsilon: Float = 0.0001
            #expect(abs(bounds.min.y) < epsilon)
            #expect(abs(bounds.max.y - kind.height) < epsilon)
            #expect(bounds.min.x >= -kind.width / 2 - epsilon)
            #expect(bounds.max.x <= kind.width / 2 + epsilon)
            #expect(bounds.min.z >= -kind.depth / 2 - epsilon)
            #expect(bounds.max.z <= kind.depth / 2 + epsilon)
        }
    }

    @Test func daylightChangesSurfacesWithoutChangingThePaletteRow() {
        let palette: [UInt8] = [24, 45, 122, 255]
        for surface: StudyTexture.Surface in [.desk, .nightstand, .rug, .mattress] {
            let day = StudyTexture.bake(palette: palette, surface: surface, daylight: 1)
            let shade = StudyTexture.bake(palette: palette, surface: surface, daylight: 0)
            #expect(day.count == StudyTexture.width * (surface.rows + 1) * 4)
            #expect(day.prefix(palette.count).elementsEqual(palette))
            #expect(shade.prefix(palette.count).elementsEqual(palette))
            #expect(day.reduce(0) { $0 + Int($1) } > shade.reduce(0) { $0 + Int($1) })
        }
    }
}
