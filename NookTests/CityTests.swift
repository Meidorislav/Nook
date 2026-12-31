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

    @Test func animationReplacesTheStaticLayersInsideEachMovableOpening() async throws {
        await CitySurface.preparation.value
        let a = try City(preset: .rainyNight)
        let b = try City(preset: .rainyNight)
        a.animate(.preset(.rainyNight), time: 0)
        #expect(a.root.children.count == 1)
        #expect(b.root.children.count == 4)
        let pane = try #require(a.root.children.first)
        a.update(azimuth: 1.27, elevation: 0.91)
        a.animate(.preset(.sunset), time: 0)
        #expect(a.root.children.first === pane)
        let bounds = a.root.visualBounds(relativeTo: a.root)
        #expect(abs(bounds.extents.x - ItemKind.window.width) < 0.001)
        #expect(abs(bounds.extents.y - ItemKind.window.height) < 0.001)
        #expect(bounds.extents.z < 0.001)
    }

    @Test func purgedCityAtlasRestoresAllSlicesBeforeDrawing() async throws {
        let pipeline = try CitySurface.Pipeline()
        func checksum() throws -> UInt64 {
            let fence = try #require(pipeline.queue.makeCommandBuffer())
            fence.commit()
            fence.waitUntilCompleted()
            let atlas = pipeline.atlas
            var total: UInt64 = 0
            for slice in 0..<atlas.arrayLength {
                for level in 0..<atlas.mipmapLevelCount {
                    let width = atlas.width >> level, height = atlas.height >> level
                    var pixels = [UInt32](repeating: 0, count: width * height)
                    atlas.getBytes(&pixels, bytesPerRow: width * 4, bytesPerImage: pixels.count * 4,
                                   from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: level, slice: slice)
                    total += pixels.reduce(UInt64(0)) { $0 + UInt64($1) }
                }
            }
            return total
        }
        let original = try checksum()
        #expect(original > 0)
        pipeline.allowEviction()
        for _ in 0..<200 {
            if pipeline.atlas.setPurgeableState(.keepCurrent) == .volatile { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let old = pipeline.atlas.setPurgeableState(.empty)
        #expect(old == .volatile || old == .empty)
        try pipeline.ensureResident()
        #expect(try checksum() == original)
        pipeline.allowEviction()
        try pipeline.ensureResident()
        #expect(pipeline.atlas.setPurgeableState(.keepCurrent) == .nonVolatile)
    }

    @Test func metalSkyReactsToTimeWeatherEventsAndCamera() async throws {
        await CitySurface.preparation.value
        let pipeline = try #require(CitySurface.ready).get()
        let mesh = MeshResource.generatePlane(width: ItemKind.window.width, height: ItemKind.window.height)
        let surface = try CitySurface(mesh: mesh, pipeline: pipeline)
        let queue = pipeline.queue
        typealias Pixel = SIMD4<UInt8>

        // Read a rendered pane on the same queue, after the compute pass.
        func render(_ sky: Atmosphere, _ time: Double = 4, side: Float = -1) throws -> [Pixel] {
            #expect(surface.draw(sky, time: time, view: [side * .pi / 4, 0.48]))
            let image = surface.texture.read()
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: image.pixelFormat,
                width: image.width, height: image.height, mipmapped: false)
            descriptor.storageMode = .shared
            let output = try #require(queue.device.makeTexture(descriptor: descriptor))
            let commands = try #require(queue.makeCommandBuffer())
            let blit = try #require(commands.makeBlitCommandEncoder())
            blit.copy(from: image, to: output)
            blit.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            try #require(commands.status == .completed)
            var pixels = [Pixel](repeating: .zero, count: image.width * image.height)
            output.getBytes(&pixels, bytesPerRow: image.width * 4,
                            from: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0)
            return pixels
        }

        let night = Atmosphere.preset(.rainyNight)
        let rain = try render(night)
        #expect(rain.allSatisfy { $0.w == 255 })
        #expect(try render(night, 5) != rain)
        #expect(try render(night) == rain)
        #expect(try render(night, side: 1) != rain)

        let clear = try render(Atmosphere())
        let dawn = try render(Atmosphere(day: 0, gold: 1))
        #expect(try render(.preset(.sunset)) != dawn)
        #expect(try render(Atmosphere(noon: 1)) != clear)
        let flash = Atmosphere(weather: .storm, cloud: 1, flash: 0.7)
        #expect(try render(flash) != render(Atmosphere(weather: .storm, cloud: 1)))
        for weather in WeatherKind.allCases where weather != .clear {
            let frame = try render(Atmosphere(weather: weather, cloud: weather.cover))
            #expect(frame != clear)
        }
        for event in SkyEvent.allCases where event != .monitor {
            let frame = try render(Atmosphere(event: event, eventProgress: 0.5))
            #expect(frame != clear)
        }
    }
}
