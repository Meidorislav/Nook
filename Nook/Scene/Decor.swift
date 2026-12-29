import AppKit
import RealityKit

/// Import authored geometry once per prototype. Keep the USD texture and
/// replace its PBR response with the same lighting convention as the room.
@MainActor
enum Decor {
    static func make(_ kind: ItemKind, daylight: Float) throws -> Entity {
        let name: String
        switch kind {
        case .books: name = "Books"
        case .headphones: name = "Headphones"
        case .succulent: name = "Succulent"
        default: throw CocoaError(.coderInvalidValue)
        }

        let model = try Entity.load(contentsOf: url(name))
        let light = CGFloat(max(0, min(1, daylight)))
        let tint = NSColor(srgbRed: 0.53 + 0.47 * light, green: 0.51 + 0.49 * light,
                           blue: 0.76 + 0.24 * light, alpha: 1)
        guard try applyMaterials(to: model, tint: tint) > 0 else { throw CocoaError(.coderInvalidValue) }
        model.name = kind.title
        return model
    }

    static func tint(_ entity: Entity, sample: SIMD3<Float>) {
        if var model = entity.components[ModelComponent.self],
           var surface = model.materials.first as? UnlitMaterial {
            let rgb = simd_clamp(sample / 184, .init(repeating: 0.35), .one)
            surface.color.tint = NSColor(srgbRed: CGFloat(rgb.x), green: CGFloat(rgb.y),
                                         blue: CGFloat(rgb.z), alpha: 1)
            model.materials = [surface]
            entity.components.set(model)
        }
        for child in entity.children { tint(child, sample: sample) }
    }

    private static func url(_ name: String) throws -> URL {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        if let file = bundle.url(forResource: name, withExtension: "usdz")
            ?? bundle.url(forResource: name, withExtension: "usdz", subdirectory: "Models") {
            return file
        }
        throw CocoaError(.fileNoSuchFile)
    }

    private static func applyMaterials(to entity: Entity, tint: NSColor) throws -> Int {
        var count = 0
        if var model = entity.components[ModelComponent.self] {
            model.materials = try model.materials.map { source in
                guard let pbr = source as? PhysicallyBasedMaterial,
                      let texture = pbr.baseColor.texture else { throw CocoaError(.coderInvalidValue) }
                var surface = UnlitMaterial(applyPostProcessToneMap: false)
                surface.color = .init(tint: tint, texture: texture)
                return surface
            }
            entity.components.set(model)
            count += model.materials.count
        }
        for child in entity.children {
            count += try applyMaterials(to: child, tint: tint)
        }
        return count
    }
}
