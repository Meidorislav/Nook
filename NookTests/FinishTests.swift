import Metal
import Testing
@testable import Nook

struct FinishTests {
    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func glowTracksHighlightsAndPreservesCoverageAcrossResizes() throws {
        let gpu = try #require(MTLCreateSystemDefaultDevice())
        let pass = try #require(try FinishPass(device: gpu))
        let queue = try #require(gpu.makeCommandQueue())
        typealias Pixel = SIMD4<UInt8> // BGRA
        let dim = Pixel(25, 30, 50, 255)
        let bright = Pixel(90, 225, 255, 255)

        func render(_ width: Int, _ preset: LightingPreset, lamp: Bool) throws -> [Pixel] {
            let height = 97
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb,
                width: width, height: height, mipmapped: false)
            descriptor.usage = [.renderTarget, .shaderRead]
            descriptor.storageMode = .shared
            let source = try #require(gpu.makeTexture(descriptor: descriptor))
            let output = try #require(gpu.makeTexture(descriptor: descriptor))
            var pixels = [Pixel](repeating: dim, count: width * height)
            for y in 0..<height {
                if lamp {
                    for x in 96..<160 { pixels[y * width + x] = bright }
                }
                pixels[y * width + 160] = Pixel(30, 70, 125, 128)
                pixels[y * width + 161] = .zero
            }
            let region = MTLRegionMake2D(0, 0, width, height)
            let stride = width * MemoryLayout<Pixel>.stride
            source.replace(region: region, mipmapLevel: 0, withBytes: pixels, bytesPerRow: stride)
            let commands = try #require(queue.makeCommandBuffer())
            try #require(pass.encode(commands, source: source, destination: output, preset: preset))
            commands.commit()
            commands.waitUntilCompleted()
            try #require(commands.status == .completed)
            output.getBytes(&pixels, bytesPerRow: stride, from: region, mipmapLevel: 0)
            return Array(pixels[(48 * width)..<(49 * width)])
        }

        let morning = try render(480, .morning, lamp: true)
        let night = try render(480, .rainyNight, lamp: true)
        #expect(morning[92].z > dim.z) // Outside the one-pixel softening kernel.
        #expect(night[92].z > morning[92].z)
        #expect(night[92].z > night[92].x)
        #expect(night[48] == dim)
        #expect(night[160].w == 128)
        #expect(night[161] == .zero)
        let off = try render(480, .rainyNight, lamp: false)
        #expect(off[92] == dim)
        let resized = try render(961, .sunset, lamp: true)
        #expect(resized[92].z > dim.z)
        #expect(resized[161] == .zero)
    }
}
