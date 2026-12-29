import Metal
import RealityKit
import Testing
@testable import Nook

@MainActor
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct CityTests {
    private func offsets(_ city: City, azimuth: Float, elevation: Float) throws -> [SIMD2<Float>] {
        city.update(azimuth: azimuth, elevation: elevation)
        return try city.root.children.map { entity in
            let model = try #require(entity.components[ModelComponent.self])
            let material = try #require(model.materials.first as? UnlitMaterial)
            let transform = material.textureCoordinateTransform
            for axis in 0...1 {
                #expect(transform.offset[axis] >= 0)
                #expect(transform.offset[axis] + transform.scale[axis] <= 1)
            }
            return transform.offset
        }
    }

    @Test func parallaxUsesDistinctViewsWithoutWrappingAtOrbitLimits() throws {
        let city = try City()
        for side: Float in [-1, 1] {
            let start = try offsets(city, azimuth: side * 0.30, elevation: 0.23)
            let end = try offsets(city, azimuth: side * 1.271, elevation: 0.91)
            let travel = zip(start, end).map { simd_distance($0, $1) }
            try #require(travel.count == 3)
            #expect(travel[0] > 0)
            #expect(travel[0] < travel[1])
            #expect(travel[1] < travel[2])
        }
        let left = try offsets(city, azimuth: -.pi / 4, elevation: 0.48)
        let right = try offsets(city, azimuth: .pi / 4, elevation: 0.48)
        #expect(left != right)
    }

    @Test func rainStaysOnItsOwnGlassAsTheCameraMoves() throws {
        let left = try City()
        let right = try City()
        try left.setRainPreview(true)
        try left.setRainPreview(true)
        let start = try offsets(left, azimuth: -0.30, elevation: 0.23)
        let end = try offsets(left, azimuth: -1.27, elevation: 0.91)
        #expect(start.count == 4)
        #expect(start.last == end.last)
        #expect(right.root.children.count == 3)
        let bounds = left.root.visualBounds(relativeTo: left.root)
        #expect(abs(bounds.extents.x - ItemKind.window.width) < 0.001)
        #expect(abs(bounds.extents.y - ItemKind.window.height) < 0.001)
        #expect(bounds.min.z >= -0.00001)
        #expect(bounds.max.z <= 0.00501)
        try left.setRainPreview(false)
        #expect(left.root.children.count == 3)
    }

    @Test func presetsShareTexturesOnlyWithinTheSameLighting() throws {
        func sky(_ city: City) throws -> TextureResource {
            let model = try #require(city.root.children.first?.components[ModelComponent.self])
            let material = try #require(model.materials.first as? UnlitMaterial)
            return try #require(material.color.texture?.resource)
        }
        var skies: [TextureResource] = []
        for preset in LightingPreset.allCases {
            let left = try City(preset: preset)
            let right = try City(preset: preset)
            let texture = try sky(left)
            #expect(try sky(right) == texture)
            #expect(!skies.contains(texture))
            skies.append(texture)
            let offsetsA = try offsets(left, azimuth: -1.27, elevation: 0.91)
            let offsetsB = try offsets(right, azimuth: 0.30, elevation: 0.23)
            #expect(offsetsA.count == (preset == .rainyNight ? 4 : 3))
            #expect(offsetsA.first != offsetsB.first)
            if preset == .rainyNight {
                #expect(offsetsA.last == offsetsB.last)
                try left.setRainPreview(false)
                #expect(right.root.children.count == 4)
            }
        }
    }
}
