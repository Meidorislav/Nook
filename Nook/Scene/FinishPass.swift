import MetalPerformanceShaders
import QuartzCore
import RealityKit

/// The room stays at drawable resolution. Only the highlights go through
/// the quarter-resolution blur, before SwiftUI composites the controls.
@MainActor
final class FinishPass {
    private let queue: MTLCommandQueue
    private let event: MTLEvent
    private let extract: MTLRenderPipelineState
    private let compose: MTLRenderPipelineState
    private var revision: UInt64 = 0
    private var target: MTLTexture?
    private var glow: Glow?

    private struct Glow {
        let highlights: MTLTexture
        let blurred: MTLTexture
        let filter: MPSImageGaussianBlur
    }

    init?(device: MTLDevice) throws {
        guard MPSSupportsMTLDevice(device), let queue = device.makeCommandQueue(),
              let event = device.makeEvent() else { return nil }
        self.queue = queue
        self.event = event
        let library = try device.makeLibrary(source: Self.shader, options: nil)
        func pipeline(_ fragment: String, _ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "triangle")
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            descriptor.colorAttachments[0].pixelFormat = format
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        extract = try pipeline("highlights", .rgba16Float)
        compose = try pipeline("finish", .bgra8Unorm_srgb)
    }

    private func texture(_ width: Int, _ height: Int, _ format: MTLPixelFormat) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width,
                                                                  height: height, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead, .shaderWrite]
        return queue.device.makeTexture(descriptor: descriptor)
    }

    // The queue retains textures until in-flight commands finish. Keep the
    // compiled pipelines and event timeline ready for the next presentation.
    func releaseTargets() {
        target = nil
        glow = nil
    }

    func draw(_ renderer: RealityRenderer, deltaTime: TimeInterval, drawable: CAMetalDrawable,
              preset: LightingPreset, sky: Atmosphere? = nil) throws -> Bool {
        let destination = drawable.texture
        if target?.width != destination.width || target?.height != destination.height {
            target = texture(destination.width, destination.height, destination.pixelFormat)
        }
        guard let target, let commands = queue.makeCommandBuffer() else { return false }
        // Even values release the scene texture for reuse. Odd values mark a
        // resolved RealityKit frame ready for sampling on our own queue.
        commands.encodeWaitForEvent(event, value: revision + 1)
        guard encode(commands, source: target, destination: destination, preset: preset, sky: sky) else { return false }
        commands.encodeSignalEvent(event, value: revision + 2)
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: target))
        try renderer.updateAndRender(deltaTime: deltaTime, cameraOutput: output,
            actionsBeforeRender: [.wait(for: event, value: revision)],
            actionsAfterRender: [.signal(event, value: revision + 1)])
        commands.present(drawable)
        commands.commit()
        revision += 2
        return true
    }

    func encode(_ commands: MTLCommandBuffer, source: MTLTexture, destination: MTLTexture,
                preset: LightingPreset, sky: Atmosphere? = nil) -> Bool {
        let width = (source.width + 3) / 4
        let height = (source.height + 3) / 4
        if glow?.highlights.width != width || glow?.highlights.height != height {
            guard let highlights = texture(width, height, .rgba16Float),
                  let blurred = texture(width, height, .rgba16Float) else { return false }
            let filter = MPSImageGaussianBlur(device: queue.device, sigma: max(0.5, Float(width) * 0.010))
            glow = Glow(highlights: highlights, blurred: blurred, filter: filter)
        }
        guard let glow else { return false }
        // Linear-light threshold, glow intensity and filter radius in pixels.
        let radius = min(0.90, Float(source.width) / 1200)
        let state = sky ?? .preset(preset)
        var settings = SIMD4<Float>(0.61, 0.91, 0.22, radius) * state.day
        settings += SIMD4<Float>(0.46, 0.77, 0.31, radius) * state.gold
        settings += SIMD4<Float>(0.33, 0.68, 0.44, radius) * state.night
        var flash = state.flash
        func pass(_ pipeline: MTLRenderPipelineState, into output: MTLTexture, halo: MTLTexture? = nil) -> Bool {
            let descriptor = MTLRenderPassDescriptor()
            descriptor.colorAttachments[0].texture = output
            descriptor.colorAttachments[0].loadAction = .dontCare
            descriptor.colorAttachments[0].storeAction = .store
            guard let encoder = commands.makeRenderCommandEncoder(descriptor: descriptor) else { return false }
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&settings, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            if halo != nil { encoder.setFragmentBytes(&flash, length: 4, index: 1) }
            encoder.setFragmentTexture(source, index: 0)
            encoder.setFragmentTexture(halo, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            return true
        }
        guard pass(extract, into: glow.highlights) else { return false }
        glow.filter.encode(commandBuffer: commands, sourceTexture: glow.highlights, destinationTexture: glow.blurred)
        return pass(compose, into: destination, halo: glow.blurred)
    }

    // One source for the Xcode app and the standalone SwiftPM executable.
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    vertex float4 triangle(uint id [[vertex_id]]) {
        return float4(id == 1 ? 3 : -1, id == 2 ? 3 : -1, 0, 1);
    }

    fragment half4 highlights(float4 p [[position]], texture2d<half> scene [[texture(0)]],
                              constant float4 &settings [[buffer(0)]]) {
        half3 sum = 0;
        uint2 edge = uint2(scene.get_width(), scene.get_height()) - 1;
        for (uint y = 0; y < 4; ++y) {
            for (uint x = 0; x < 4; ++x) {
                half3 c = scene.read(min(uint2(p.xy) * 4 + uint2(x,y), edge)).rgb;
                half light = dot(c, half3(0.14h, 0.43h, 0.05h)) + 0.38h * max3(c.r, c.g, c.b);
                sum += c * smoothstep(half(settings.x), half(settings.y), light);
            }
        }
        return half4(sum / 16.0h, 1.0h);
    }

    fragment half4 finish(float4 p [[position]], texture2d<half> scene [[texture(0)]],
                          texture2d<half> glow [[texture(1)]], constant float4 &settings [[buffer(0)]],
                          constant float &flash [[buffer(1)]]) {
        constexpr sampler linearSampler(coord::pixel, filter::linear, address::clamp_to_edge);
        half4 center = scene.read(uint2(p.xy));
        // Preserve the original multisample coverage at the cutaway silhouette.
        if (center.a < 1.0h) return center;
        float2 delta = float2(settings.w, -settings.w);
        half4 neighbors = scene.sample(linearSampler, p.xy + delta.xx)
                        + scene.sample(linearSampler, p.xy - delta.xx)
                        + scene.sample(linearSampler, p.xy + delta)
                        + scene.sample(linearSampler, p.xy - delta);
        half3 color = mix(center.rgb, neighbors.rgb / max(neighbors.a, 0.01h), 0.53h);
        half3 halo = glow.sample(linearSampler, p.xy * 0.25).rgb;
        color += half3(0.10h, 0.14h, 0.21h) * half(flash);
        return half4(color + (1.0h - color) * halo * half(settings.z), center.a);
    }
    """
}
