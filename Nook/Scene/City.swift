import Accelerate
import CoreGraphics
import Foundation
import RealityKit

/// Each wall has its own aperture and parallax. The static layers are also
/// the fallback when the optional animated Metal surface is unavailable.
@MainActor
final class City {
    let root = Entity()
    private static let pane = MeshResource.generatePlane(width: ItemKind.window.width, height: ItemKind.window.height)
    private static var textures: [LightingPreset: [TextureResource]] = [:]
    private static let glass = Result { try Panorama.texture(.rain, preset: .rainyNight) }

    private static func textures(for preset: LightingPreset) throws -> [TextureResource] {
        if let cached = textures[preset] { return cached }
        let images = try Panorama.Layer.city.map { try Panorama.texture($0, preset: preset) }
        textures[preset] = images
        return images
    }

    var isAnimated: Bool { animated != nil }

    let preset: LightingPreset
    private var layers: [(model: ModelEntity, rate: Float)] = []
    private var rain: ModelEntity?
    private var view = SIMD2<Float>(-.pi / 4, 0.48)
    private var animated: CitySurface?
    private var unavailable = false

    init(preset: LightingPreset = .morning) throws {
        self.preset = preset
        for (index, texture) in try Self.textures(for: preset).enumerated() {
            var paint = UnlitMaterial(applyPostProcessToneMap: false)
            paint.color = .init(tint: .init(white: 0.85, alpha: 1), texture: .init(texture))
            if index > 0 { paint.blending = .transparent(opacity: .init(floatLiteral: 1)) }
            let model = ModelEntity(mesh: Self.pane, materials: [paint])
            model.position.z = Float(index) * 0.002
            layers.append((model, Panorama.Layer.city[index].rawValue))
            root.addChild(model)
        }
        update(azimuth: -.pi / 4, elevation: 0.48)
        if preset == .rainyNight { try setRainPreview(true) }
    }

    /// The orbit stays inside the corner. Negative angles face the left wall,
    /// positive ones the right. The closer power lines travel furthest.
    func update(azimuth: Float, elevation: Float) {
        view = [azimuth, elevation]
        guard animated == nil else { return }
        let left = azimuth < 0
        let pan = azimuth - (left ? -.pi / 4 : .pi / 4)
        let tilt = elevation - 0.48
        // Each wall samples a 450 × 266 crop, centered in a 600 × 360 half.
        // Extra sky on every edge covers the full range of orbit angles.
        for (layer, rate) in layers {
            guard var material = layer.model?.materials.first as? UnlitMaterial else { continue }
            let x = (left ? Float(675) : 75) - rate * pan
            let y = 47 + rate * tilt * 0.7
            material.textureCoordinateTransform = .init(
                offset: [x / 1200, y / 360], scale: [450.0 / 1200, 266.0 / 360])
            layer.model?.materials = [material]
        }
    }

    /// The room drives updates. Pausing it also stops precipitation and traffic.
    func animate(_ sky: Atmosphere, time: TimeInterval, acrossCorner: Bool = false) {
        var sky = sky
        if acrossCorner {
            // Moving silhouettes cross from the left wall to the right.
            // A local burst or meteor belongs to only one part of the sky.
            let left = view.x < 0
            switch sky.event {
            case .birds, .airplane, .train:
                sky.eventProgress = sky.eventProgress * 2 - (left ? 0 : 1)
                if !(0...1).contains(sky.eventProgress) { sky.event = nil }
            case .fireworks where !left, .shootingStar where left:
                sky.event = nil
            default: break
            }
        }
        if let animated {
            animated.draw(sky, time: time, view: view)
            return
        }
        if !unavailable, let ready = CitySurface.ready {
            do {
                let surface = try CitySurface(mesh: Self.pane, pipeline: ready.get())
                guard surface.draw(sky, time: time, view: view) else { return }
                for (layer, _) in layers { layer.removeFromParent() }
                rain?.removeFromParent()
                root.addChild(surface.model)
                animated = surface
                // Other windows retain their materials independently. Once a
                // live pane is ready the full-size fallback atlas can go.
                Self.textures[preset] = nil
                layers.removeAll()
                rain = nil
                return
            } catch {
                unavailable = true
            }
        }
        _ = CitySurface.preparation
        try? setRainPreview([.rain, .downpour, .storm].contains(sky.weather))
    }

    /// Static rain lives on the glass and stays fixed when the skyline moves.
    func setRainPreview(_ visible: Bool) throws {
        guard animated == nil else { return }
        guard visible else {
            rain?.removeFromParent()
            return
        }
        if rain == nil {
            let texture = try Self.glass.get()
            var paint = UnlitMaterial(applyPostProcessToneMap: false)
            paint.color = .init(texture: .init(texture))
            paint.blending = .transparent(opacity: .init(floatLiteral: 0.72))
            rain = ModelEntity(mesh: Self.pane, materials: [paint])
        }
        if let rain, rain.parent == nil {
            rain.position.z = 0.005
            root.addChild(rain)
        }
    }
}

struct Panorama {
    /// Horizontal parallax in texture pixels per radian.
    enum Layer: Float {
        case sky = 34, rooftops = 69, wires = 116, rain = 0
        static let city: [Layer] = [.sky, .rooftops, .wires]
    }
    let canvas: CGContext
    let preset: LightingPreset

    @MainActor static func texture(_ layer: Layer, preset: LightingPreset) throws -> TextureResource {
        let image = try draw(layer, preset: preset)
        return try TextureResource(image: image, options: .init(semantic: .color))
    }

    static func draw(_ layer: Layer, preset: LightingPreset, live: Bool = false) throws -> CGImage {
        guard let context = CGContext(data: nil, width: layer == .rain ? 450 : 1200,
                                      height: layer == .rain ? 266 : 360, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.coderInvalidValue) }
        let scene = Panorama(canvas: context, preset: preset)
        switch layer {
        case .sky:
            if !live { scene.sky() }
            scene.skyline()
        case .rooftops: scene.rooftops()
        case .wires: scene.wires()
        case .rain: scene.rain()
        }
        // Soften the distant buildings before parallax and leave the glass and wires in focus.
        if layer == .sky || layer == .rooftops {
            guard let data = context.data else { throw CocoaError(.coderInvalidValue) }
            let w = vImagePixelCount(context.width), h = vImagePixelCount(context.height)
            var source = vImage_Buffer(data: data, height: h, width: w, rowBytes: context.bytesPerRow)
            var output = try vImage_Buffer(width: context.width, height: context.height, bitsPerPixel: 32)
            defer { output.free() }
            let size: UInt32 = layer == .sky ? 5 : 3
            let status = vImageTentConvolve_ARGB8888(&source, &output, nil, 0, 0, size, size, nil,
                                                     vImage_Flags(kvImageEdgeExtend))
            guard status == kvImageNoError else { throw CocoaError(.coderInvalidValue) }
            guard let format = vImage_CGImageFormat(bitsPerComponent: 8, bitsPerPixel: 32,
                colorSpace: CGColorSpaceCreateDeviceRGB(), bitmapInfo: context.bitmapInfo) else {
                throw CocoaError(.coderInvalidValue)
            }
            return try output.createCGImage(format: format)
        }
        guard let image = context.makeImage() else { throw CocoaError(.coderInvalidValue) }
        return image
    }

    private func rain() {
        canvas.setLineCap(.round)
        // A fixed sample of rain on the glass. The thin trails catch the city
        // colors. The dark rims keep drops readable against the bright tower.
        var seed: UInt64 = 3921
        func sample(_ span: CGFloat) -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1
            return CGFloat(seed >> 40) / 16777216 * span
        }
        for i in 0..<340 {
            let x = sample(450), y = sample(266)
            let r = 0.35 + sample(1.05)
            let tint = i.isMultiple(of: 5) ? 0xFFADF4 : 0x8ABFFF
            if i < 38 {
                canvas.setAlpha(0.35)
                canvas.setStrokeColor(color(tint))
                canvas.setLineWidth(r * 0.75)
                canvas.move(to: CGPoint(x: x, y: y))
                var px = x, py = y
                for _ in 0..<6 {
                    px += sample(5) - 2
                    py += sample(17) + 2
                    canvas.addLine(to: CGPoint(x: px, y: py))
                }
                canvas.strokePath()
            } else if i < 180 {
                canvas.setAlpha(0.48)
                let length = 4 + sample(13)
                line(x, y, x + length * 0.25, y + length, r, tint)
            }
            canvas.setAlpha(0.62)
            line(x, y, x + r * 0.22, y + r, r * 2.7, 0x08124F)
            canvas.setAlpha(0.95)
            line(x, y, x + r * 0.22, y + r, r * 1.6, tint)
        }
    }

    private func tone(_ day: Int, _ evening: Int, _ night: Int) -> Int {
        switch preset {
        case .morning: day
        case .sunset: evening
        case .rainyNight: night
        }
    }

    private func halo(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ rgb: Int, _ opacity: CGFloat) {
        let tint = color(rgb)
        let stops = [tint.copy(alpha: opacity), tint.copy(alpha: opacity * 0.32), tint.copy(alpha: 0)]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: stops.compactMap { $0 } as CFArray, locations: nil) else { return }
        let center = CGPoint(x: x, y: y)
        canvas.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                  endCenter: center, endRadius: radius, options: [])
    }

    private func color(_ rgb: Int) -> CGColor {
        CGColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rgb: Int) {
        canvas.setFillColor(color(rgb))
        canvas.fill(CGRect(x: x, y: y, width: w, height: h))
    }

    private func line(_ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat, _ width: CGFloat, _ rgb: Int) {
        canvas.setStrokeColor(color(rgb))
        canvas.setLineWidth(width)
        canvas.move(to: CGPoint(x: x, y: y))
        canvas.addLine(to: CGPoint(x: u, y: v))
        canvas.strokePath()
    }

    private func sky() {
        let stops: [CGColor]
        switch preset {
        case .morning: stops = [0x152698, 0x255FFF, 0x7AC7FF, 0xFFFBDE].map(color)
        case .sunset: stops = [0x231A87, 0xC23178, 0xFF5821, 0xFFAB16].map(color)
        case .rainyNight: stops = [0x00012C, 0x06094D, 0x173493, 0x615BCA].map(color)
        }
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: stops as CFArray, locations: nil) {
            canvas.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 350), end: CGPoint(x: 0, y: 97),
                                      options: [.drawsAfterEndLocation])
        }
        for (x, y, size) in [(114, 267, 0.88), (275, 228, 1.22), (460, 254, 0.85),
                             (554, 202, 0.66), (735, 245, 1.04), (863, 234, 1.11),
                             (1010, 194, 0.82), (1117, 264, 0.8)] {
            cloud(CGFloat(x), CGFloat(y), size)
        }
        if preset == .sunset {
            halo(791, 163, 185, 0xFF7603, 1)
            halo(791, 163, 85, 0xFFE914, 1)
            canvas.setFillColor(color(0xFFFF3F))
            canvas.fillEllipse(in: CGRect(x: 763, y: 135, width: 56, height: 56))
        }
    }

    private func skyline() {
        for i in 0..<38 {
            let x = CGFloat(i * 32)
            let h = CGFloat(103 + (i * 43) % 46)
            box(x, 0, 32, h, tone(0x90B8FB, 0xC26765, 0x373E8D))
            box(x, 0, 11, h, tone(0xCCECFF, 0xE98B59, 0x455BAF))
        }
        building(x: 128, height: 196, width: 66)
        let mast = tone(0x5778BC, 0x784671, 0x0F1954)
        line(163, 205, 163, 265, 4, mast)
        line(163, 211, 144, 246, 2, mast)
        line(163, 211, 177, 235, 2, mast)
        box(147, 252, 32, 4, mast)
        box(155, 238, 16, 4, mast)
        box(161, 264, 4, 5, 0xFF754B)
        building(x: 397, height: 177, width: 71)
        building(x: 704, height: 176, width: 48)
        building(x: 825, height: 190, width: 63)
        building(x: 1084, height: 162, width: 58)
        if preset == .sunset { halo(791, 163, 94, 0xFF8008, 0.42) }
        tower()
    }

    private func cloud(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
        canvas.saveGState()
        canvas.translateBy(x: x, y: y)
        canvas.scaleBy(x: size * 0.90, y: size * 0.74)
        if preset == .rainyNight { canvas.setAlpha(0.14) }
        let glow = tone(0xDBF5FF, 0xFF7255, 0x0B1974)
        canvas.setShadow(offset: .zero, blur: 7, color: color(glow))
        canvas.setFillColor(color(tone(0xC6DCFF, 0xFFAD4D, 0x11114D)))
        canvas.fillEllipse(in: CGRect(x: -61, y: -7, width: 122, height: 15))
        for (dx, dy, r) in [(-39, 4, 10), (-20, 12, 16), (3, 18, 24), (25, 10, 16), (39, 3, 9)] {
            canvas.setFillColor(color(tone(0xFFF9E6, 0xFD6522, 0x11144C)))
            canvas.fillEllipse(in: CGRect(x: dx - r, y: dy - r, width: 2*r, height: 2*r))
        }
        canvas.setShadow(offset: .zero, blur: 0, color: nil)
        canvas.setFillColor(color(tone(0xF5F8FF, 0xFF8A28, 0x131668)))
        canvas.fillEllipse(in: CGRect(x: -61, y: -7, width: 122, height: 14))
        canvas.setFillColor(color(tone(0xDDE9FF, 0xFFAC33, 0x131668)))
        canvas.fillEllipse(in: CGRect(x: -70, y: -7, width: 144, height: 6))
        canvas.restoreGState()
    }

    private func tower() {
        let center: CGFloat = 1047
        let red = tone(0xFC3E29, 0xFA2505, 0xFF2134)
        let white = tone(0xFFF3DC, 0xFFCF31, 0xFFCD70)
        if preset != .morning {
            for y: CGFloat in [162, 211, 256] { halo(center, y, 56, 0xFF4208, 0.73) }
        }
        var half: CGFloat = 11
        for step in 0..<5 {
            let y = CGFloat(174 - step * 18)
            let next = half + CGFloat(step + 2)
            for sign: CGFloat in [-1, 1] {
                line(center + sign * half, y, center + sign * next, y - 18, 5, red)
                line(center + sign * half, y, center - sign * next, y - 18, 2.5, 0xF47D50)
            }
            box(center - next, y - 18, 2 * next, 3, red)
            half = next
        }
        for band in 0..<7 {
            let y = CGFloat(174 + band * 17)
            let width = CGFloat(19 - band * 2)
            box(center - width / 2, y, width, 17, band.isMultiple(of: 2) ? red : white)
            box(center - width / 2, y, 3, 17, band.isMultiple(of: 2) ? 0xFFA456 : white)
        }
        box(center - 16, 168, 32, 9, red)
        box(center - 16, 177, 32, 4, white)
        box(center - 11, 229, 22, 4, red)
        box(center - 2, 286, 4, 9, red)
        if preset == .rainyNight {
            for y: CGFloat in [175, 231, 294] {
                halo(center, y, 22, 0xFF3057, 0.95)
                box(center - 2, y, 4, 4, 0xFFF0C1)
            }
        }
    }

    private func building(x: CGFloat, height: CGFloat, width: CGFloat) {
        let side = floor(width * 0.31)
        let blue = Int(x).isMultiple(of: 2)
            ? tone(0x244A99, 0x481C61, 0x070D38)
            : tone(0x3C6AC8, 0x612050, 0x09174E)
        box(x + side, height, 24, 9, blue)
        box(x, 0, width, height, blue)
        box(x, 0, side, height, tone(0xD0E7FF, 0xA94C50, 0x152971))
        box(x, height - 2, width, 2, tone(0x94C9FF, 0xE68349, 0x4955B7))
        let dim = tone(0x7197D8, 0x874369, 0x17265C)
        let warm = tone(0xFFDE93, 0xFF975A, 0xFFAB54)
        for y in stride(from: height - 17, through: 0, by: -15) {
            box(x + 4, y, side - 8, 6, tone(0x9DB9EB, 0x793965, 0x0A1351))
            for u in stride(from: x + side + 5, through: x + width - 10, by: 13) {
                let pattern = (Int(u) * 7 + Int(y) * 3) % 11
                let lit = pattern < (preset == .sunset ? 3 : 6)
                let tint = preset == .rainyNight && pattern == 2 ? 0x7FC0FF : warm
                if lit && preset == .rainyNight { halo(u + 4, y + 3, 10, tint, 0.3) }
                box(u, y, 8, 6, lit ? tint : dim)
            }
        }
    }

    private func rooftops() {
        var lights: [(CGFloat, Int)] = []
        var x: CGFloat = -4
        for (index, height) in [159, 108, 128, 115, 152, 167, 130, 103, 140, 158, 133,
                                163, 138, 161, 133, 119, 108, 137, 160, 112].enumerated() {
            let width = CGFloat(57 + (index * 17) % 16)
            building(x: x, height: CGFloat(height), width: width)
            if preset == .rainyNight && [2, 5, 7, 10, 12, 14, 17].contains(index) {
                let pink = [2, 7, 10, 12, 17].contains(index)
                let tint = pink ? 0xFF17AE : 0x00BEFF
                let u = x + width / 2, y = CGFloat(height)
                lights.append((u, tint))
                halo(u, y + 15, 58, tint, 0.92)
                halo(u, y + 15, 28, tint, 1)
                box(u - 9, y, 18, 30, pink ? 0xFF76DA : 0x62F5FF)
                for k in 0..<3 {
                    box(u - 5, y + 6 + CGFloat(k * 8), 10, 3, pink ? 0xFFE9FF : 0xBAFFFF)
                }
            }
            x += width - 2
        }
        if preset == .rainyNight { reflections(lights) }
    }

    /// The lit street runs along the foot of the buildings. Short, uneven
    /// reflections stay in the same parallax layer as their neon signs.
    private func reflections(_ lights: [(CGFloat, Int)]) {
        box(0, 0, 1200, 88, 0x09174A)
        for (center, tint) in lights {
            let x = Int(center)
            let highlight = tint == 0xFF17AE ? 0xFFA9DD : 0x85F2FF
            halo(center, 76, 52, tint, 0.85)
            for i in 0..<18 {
                let w = CGFloat((i * 13 + x) % 29 + 6)
                let offset = CGFloat((i * 11 + x) % 17 - 8)
                let y = CGFloat(85 - i * 4)
                canvas.setAlpha(0.82 - CGFloat(i) * 0.04)
                box(center + offset - w / 2, y, w, 2, i.isMultiple(of: 3) ? highlight : tint)
            }
            canvas.setAlpha(1)
        }
    }

    private func wires() {
        var previous: CGFloat = -80
        for x: CGFloat in [257, 594, 973, 1319] {
            for y: CGFloat in [154, 171] {
                canvas.setStrokeColor(color(tone(0x555685, 0x5D2940, 0x02082D)))
                canvas.setLineWidth(2)
                canvas.move(to: CGPoint(x: previous, y: y))
                canvas.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: (x + previous) / 2, y: y - 55))
                canvas.strokePath()
                box(x - 18, y - 3, 36, 6, tone(0x535575, 0x472543, 0x060C2A))
                box(x - 18, y - 3, 4, 6, 0xFFDF93)
            }
            box(x - 5, 0, 10, 182, tone(0x535575, 0x472543, 0x060C2A))
            box(x - 5, 0, 3, 182, tone(0xD2B587, 0xF27230, 0x295799))
            previous = x
        }
    }
}
