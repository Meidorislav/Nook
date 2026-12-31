import Foundation
import Metal
import RealityKit

/// One small GPU surface per opening. The shared atlas contains the original
/// transparent skyline, rooftops and wires at all three lighting anchors.
@MainActor
final class CitySurface {
    private static let width = 450, height = 266
    // Compile and paint once off the main actor. Until then keep the static
    // view up. Only a visible frame may allocate or update an animated pane.
    private(set) static var ready: Result<Pipeline, Error>?
    static let preparation = Task { @MainActor in
        ready = await Task.detached(priority: .userInitiated) { try Pipeline() }.result
    }

    // Initialization runs on the preparation task. After publication only
    // the main actor can change residency, with all GPU work on one queue.
    final class Pipeline: @unchecked Sendable {
        let queue: MTLCommandQueue
        let function: MTLComputePipelineState
        let atlas: MTLTexture

        init() throws {
            guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
                throw CocoaError(.featureUnsupported)
            }
            self.queue = queue
            let library = try device.makeLibrary(source: CityShader.source, options: nil)
            guard let sky = library.makeFunction(name: "city") else { throw CocoaError(.featureUnsupported) }
            function = try device.makeComputePipelineState(function: sky)

            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
                width: 1200, height: 360, mipmapped: false)
            descriptor.textureType = .type2DArray
            descriptor.arrayLength = 9
            descriptor.mipmapLevelCount = 3
            descriptor.usage = .shaderRead
            descriptor.storageMode = .shared
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw CocoaError(.featureUnsupported) }
            atlas = texture
            try upload()
        }

        private func upload() throws {
            let region = MTLRegionMake2D(0, 0, atlas.width, atlas.height)
            let presets: [LightingPreset] = [.morning, .sunset, .rainyNight]
            for (i, layer) in Panorama.Layer.city.enumerated() {
                for (j, preset) in presets.enumerated() {
                    let image = try Panorama.draw(layer, preset: preset, live: true)
                    guard let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else {
                        throw CocoaError(.coderInvalidValue)
                    }
                    atlas.replace(region: region, mipmapLevel: 0, slice: 3*i+j, withBytes: bytes,
                                    bytesPerRow: image.bytesPerRow, bytesPerImage: image.height * image.bytesPerRow)
                }
            }
            // Sample a softer level through wet glass. All draws use the same
            // queue, so no frame can see partially generated mipmaps.
            guard let commands = queue.makeCommandBuffer(),
                  let blit = commands.makeBlitCommandEncoder() else { throw CocoaError(.featureUnsupported) }
            blit.generateMipmaps(for: atlas)
            blit.endEncoding()
            commands.commit()
        }

        @MainActor private var pendingRelease: UUID?
        @MainActor private var volatile = false

        // Wait for earlier reads before allowing macOS to reclaim the atlas.
        // A quick reopen cancels the request even if the driver is still busy.
        @MainActor func allowEviction() {
            guard !volatile, let fence = queue.makeCommandBuffer() else { return }
            let token = UUID()
            pendingRelease = token
            fence.addCompletedHandler { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.pendingRelease == token else { return }
                    self.pendingRelease = nil
                    self.atlas.setPurgeableState(.volatile)
                    self.volatile = true
                }
            }
            fence.commit()
        }

        @MainActor func ensureResident() throws {
            pendingRelease = nil
            guard volatile else { return }
            if atlas.setPurgeableState(.nonVolatile) == .empty {
                do { try upload() }
                catch {
                    atlas.setPurgeableState(.empty)
                    throw error
                }
            }
            volatile = false
        }
    }

    /// Keep these vectors in sync with the Metal uniform block.
    struct Uniforms: Equatable {
        var light, view, weather, event, solar: SIMD4<Float>

        init(_ sky: Atmosphere, time: TimeInterval, view: SIMD2<Float>) {
            let left = view.x < 0
            let pan = view.x - (left ? -.pi / 4 : .pi / 4)
            let seconds = Float(time.truncatingRemainder(dividingBy: 4096))
            self.view = [left ? 675 : 75, seconds, -pan, (view.y - 0.48) * 0.7]
            solar = [sky.noon, sky.deep, sky.direction, 0]
            light = [sky.day, sky.gold, sky.night, sky.dusk ? 1 : 0]
            let rain: Float = switch sky.weather {
            case .rain: 0.55
            case .downpour, .storm: 1
            default: 0
            }
            let haze: Float = switch sky.weather {
            case .fog: 0.89
            case .storm, .downpour: 0.34
            case .rain, .snow: 0.23
            case .overcast: 0.18
            default: 0
            }
            weather = [rain, sky.weather == .snow ? 1 : 0, haze, sky.cloud]
            let effect: Float = switch sky.event {
            case .airplane: 1
            case .shootingStar: 2
            case .birds: 3
            case .fireworks: 4
            case .train: 5
            case .monitor, nil: 0
            }
            event = [effect, sky.eventProgress, sky.flash, sky.wind]
        }
    }

    let model: ModelEntity
    let texture: LowLevelTexture
    private let pipeline: Pipeline
    private var previous: Uniforms?

    init(mesh: MeshResource, pipeline: Pipeline) throws {
        self.pipeline = pipeline
        texture = try LowLevelTexture(descriptor: .init(pixelFormat: .rgba8Unorm_srgb,
            width: Self.width, height: Self.height, textureUsage: [.shaderRead, .shaderWrite]))
        var paint = UnlitMaterial(applyPostProcessToneMap: false)
        paint.color = .init(texture: .init(try TextureResource(from: texture)))
        model = ModelEntity(mesh: mesh, materials: [paint])
        model.name = "City"
    }

    @discardableResult
    func draw(_ sky: Atmosphere, time: TimeInterval, view: SIMD2<Float>) -> Bool {
        var params = Uniforms(sky, time: time, view: view)
        guard previous != params else { return true }
        do { try pipeline.ensureResident() } catch { return false }
        guard let commands = pipeline.queue.makeCommandBuffer(),
              let encoder = commands.makeComputeCommandEncoder() else { return false }
        let target = texture.replace(using: commands)
        encoder.setComputePipelineState(pipeline.function)
        encoder.setTexture(pipeline.atlas, index: 0)
        encoder.setTexture(target, index: 1)
        encoder.setBytes(&params, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.dispatchThreads(.init(width: Self.width, height: Self.height, depth: 1),
                                threadsPerThreadgroup: .init(width: 16, height: 8, depth: 1))
        encoder.endEncoding()
        commands.commit()
        previous = params
        return true
    }
}
