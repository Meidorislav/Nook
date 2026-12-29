import CoreGraphics
import Foundation
import RealityKit

/// Three aperture-sized planes. Only the UVs move, so the panorama never
/// extends around the edge of a cutaway wall. Both walls share one texture set.
@MainActor
final class City {
    let root = Entity()
    private static let pane = MeshResource.generatePlane(width: ItemKind.window.width, height: ItemKind.window.height)
    private static let textures = Result {
        try Panorama.Layer.city.map { layer in
            let image = try Panorama.draw(layer)
            return try TextureResource(image: image, options: .init(semantic: .color))
        }
    }
    private var layers: [(model: ModelEntity, rate: Float)] = []
    private var rain: ModelEntity?

    init() throws {
        for (index, texture) in try Self.textures.get().enumerated() {
            var paint = UnlitMaterial(applyPostProcessToneMap: false)
            paint.color = .init(tint: .init(white: 0.85, alpha: 1), texture: .init(texture))
            if index > 0 { paint.blending = .transparent(opacity: .init(floatLiteral: 1)) }
            let model = ModelEntity(mesh: Self.pane, materials: [paint])
            model.position.z = Float(index) * 0.002
            layers.append((model, Panorama.Layer.city[index].rawValue))
            root.addChild(model)
        }
        update(azimuth: -.pi / 4, elevation: 0.48)
    }

    /// The orbit stays inside the corner. Negative angles face the left wall,
    /// positive ones the right. The closer power lines travel furthest.
    func update(azimuth: Float, elevation: Float) {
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

    /// Static mask for testing the glass boundary before animated weather.
    func setRainPreview(_ visible: Bool) throws {
        guard visible else {
            rain?.removeFromParent()
            return
        }
        if rain == nil {
            let image = try Panorama.draw(.rain)
            let texture = try TextureResource(image: image, options: .init(semantic: .color))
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

private struct Panorama {
    /// Horizontal parallax in texture pixels per radian.
    enum Layer: Float {
        case sky = 34, rooftops = 69, wires = 116, rain = 0
        static let city: [Layer] = [.sky, .rooftops, .wires]
    }
    let canvas: CGContext

    static func draw(_ layer: Layer) throws -> CGImage {
        guard let context = CGContext(data: nil, width: layer == .rain ? 450 : 1200,
                                      height: layer == .rain ? 266 : 360, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.coderInvalidValue) }
        let scene = Panorama(canvas: context)
        switch layer {
        case .sky: scene.sky()
        case .rooftops: scene.rooftops()
        case .wires: scene.wires()
        case .rain: scene.rain()
        }
        guard let image = context.makeImage() else { throw CocoaError(.coderInvalidValue) }
        return image
    }

    private func rain() {
        canvas.setAlpha(0.35)
        box(0, 0, 450, 266, 0x3761AD)
        canvas.setLineCap(.round)
        for i in 0..<72 {
            let x = CGFloat((i * 193 + i * i * 7) % 450)
            let y = CGFloat((i * 83 + i * i * 3) % 266)
            let length = CGFloat(6 + (i * 13) % 28)
            canvas.setAlpha(0.55)
            line(x, y, x + length * 0.27, y + length, 2, 0xD5F9FF)
            canvas.setAlpha(0.9)
            line(x, y, x + 1, y + 3, 3, 0xF5FFFF)
        }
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
        let stops = [0x10269F, 0x2764FF, 0x8BDBFF, 0xFFEACD].map(color)
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: stops as CFArray, locations: nil) {
            canvas.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 360), end: CGPoint(x: 0, y: 70),
                                      options: [.drawsAfterEndLocation])
        }
        for (x, y, size) in [(114, 267, 0.88), (275, 228, 1.22), (460, 254, 0.85),
                             (554, 202, 0.66), (735, 245, 1.04), (863, 234, 1.11),
                             (1010, 194, 0.82), (1117, 264, 0.8)] {
            cloud(CGFloat(x), CGFloat(y), size)
        }
        for i in 0..<38 {
            let x = CGFloat(i * 32)
            let h = CGFloat(103 + (i * 43) % 46)
            box(x, 0, 32, h, 0xABCAF8)
            box(x, 0, 11, h, 0xD5EDFF)
        }
        building(x: 128, height: 196, width: 66)
        line(163, 205, 163, 265, 4, 0x5778BC)
        line(163, 211, 144, 246, 2, 0x5778BC)
        line(163, 211, 177, 235, 2, 0x5778BC)
        box(147, 252, 32, 4, 0x5778BC)
        box(155, 238, 16, 4, 0x5778BC)
        box(161, 264, 4, 5, 0xFF754B)
        building(x: 397, height: 177, width: 71)
        building(x: 706, height: 203, width: 64)
        building(x: 791, height: 195, width: 78)
        building(x: 1084, height: 162, width: 58)
        tower()
    }

    private func cloud(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
        canvas.saveGState()
        canvas.translateBy(x: x, y: y)
        canvas.scaleBy(x: size, y: size)
        canvas.setShadow(offset: .zero, blur: 9, color: color(0xDBF5FF))
        canvas.setFillColor(color(0xC6DCFF))
        canvas.fillEllipse(in: CGRect(x: -61, y: -7, width: 122, height: 15))
        for (dx, dy, r) in [(-37, 4, 10), (-19, 13, 14), (3, 21, 21), (26, 10, 15), (39, 3, 9)] {
            canvas.setFillColor(color(0xFFF9E6))
            canvas.fillEllipse(in: CGRect(x: dx - r, y: dy - r, width: 2*r, height: 2*r))
        }
        canvas.restoreGState()
    }

    private func tower() {
        let center: CGFloat = 1047
        let red = 0xFC3E29, white = 0xFFF3DC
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
    }

    private func building(x: CGFloat, height: CGFloat, width: CGFloat) {
        let side = floor(width * 0.31)
        let blue = Int(x).isMultiple(of: 2) ? 0x3157AC : 0x4972CE
        box(x + side, height, 24, 11, blue)
        box(x, 0, width, height, blue)
        box(x, 0, side, height, 0xE0EEFF)
        for y in stride(from: height - 19, through: 0, by: -18) {
            box(x + 4, y, side - 8, 8, 0xB9CCF1)
            for u in stride(from: x + side + 6, through: x + width - 12, by: 16) {
                let lit = (Int(u) + Int(y)) % 5 < 3
                box(u, y, 10, 7, lit ? 0xFFE6A5 : 0x869FE2)
            }
        }
    }

    private func rooftops() {
        var x: CGFloat = -4
        for (index, height) in [159, 108, 128, 115, 152, 167, 130, 103, 140, 158, 133,
                                163, 138, 161, 133, 119, 108, 137, 160, 112].enumerated() {
            let width = CGFloat(57 + (index * 17) % 16)
            building(x: x, height: CGFloat(height), width: width)
            x += width - 2
        }
    }

    private func wires() {
        var previous: CGFloat = -80
        for x: CGFloat in [257, 594, 973, 1319] {
            for y: CGFloat in [154, 171] {
                canvas.setStrokeColor(color(0x555685))
                canvas.setLineWidth(2)
                canvas.move(to: CGPoint(x: previous, y: y))
                canvas.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: (x + previous) / 2, y: y - 55))
                canvas.strokePath()
                box(x - 18, y - 3, 36, 6, 0x535575)
                box(x - 18, y - 3, 4, 6, 0xFFDF93)
            }
            box(x - 5, 0, 10, 182, 0x535575)
            box(x - 5, 0, 3, 182, 0xD2B587)
            previous = x
        }
    }
}
