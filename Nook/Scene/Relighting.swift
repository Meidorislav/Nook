import CoreGraphics
import QuartzCore
import Foundation
import RealityKit
import os

extension Atmosphere {
    /// Wind, passing traffic and lightning never invalidate diffuse lightmaps.
    func needsLighting(from old: Self) -> Bool {
        let delta = max(abs(day - old.day), abs(gold - old.gold), abs(night - old.night),
                        abs(noon - old.noon), abs(deep - old.deep), abs(cloud - old.cloud))
        return delta >= 0.012 || abs(direction - old.direction) * day >= 0.01
            || (dusk != old.dusk && gold > 0) || weather != old.weather
    }
}

/// All positions and ownership indices belong to a single committed layout.
/// No entity, camera or mutable geometry crosses the actor boundary.
struct LightBake: Sendable {
    struct Caster: Sendable {
        let points: [SIMD3<Float>]
        let indices: [UInt32]
        let owner: Int
    }

    enum Receiver: Sendable {
        case floor, wall(Wall, Float), corner, poster(RoomItem)
        case furniture(Int, StudyAtlas, [RoomItem])
    }

    let layout: RoomLayout
    let switches: RoomSwitches
    let casters: [Caster]
    let receivers: [Receiver]

    func render(_ sky: Atmosphere) throws -> (Daylight, [CGImage]) {
        var light = Daylight(layout, sky: sky, switches: switches)
        for caster in casters where light.strength > 0 {
            try Task.checkCancellation()
            light.cast(caster.points, indices: caster.indices, owner: caster.owner)
        }
        let images = try receivers.map { receiver in
            try Task.checkCancellation()
            let pixels: [UInt8]
            var width = Shell.width
            switch receiver {
            case .floor: pixels = Shell.floorMesh(light).pixels
            case .wall(let wall, let depth): pixels = Shell.wallMesh(wall, light: light, depth: depth).pixels
            case .corner: pixels = Shell.cornerMesh(light).pixels
            case .poster(let item): pixels = Shell.posterMesh(light, item: item).pixels
            case .furniture(let index, let mesh, let children):
                let item = layout.items[index]
                let surface = SurfaceLight(light: light, pose: layout.pose(of: item), kind: item.kind, receiver: index)
                pixels = mesh.bake(children: children, lighting: surface).0
                width = StudyTexture.width
            }
            guard let data = CGDataProvider(data: Data(pixels) as CFData),
                  let image = CGImage(width: width, height: pixels.count / (width * 4),
                                      bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: .init(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                      provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
            else { throw CocoaError(.coderInvalidValue) }
            return image
        }
        return (light, images)
    }
}

/// One in-flight bake per room. An edit replaces the entire binding set,
/// including its pending job. Texture resources stay shared with moving parts.
@MainActor
final class Relighting {
    private var receivers: [LightBake.Receiver] = []
    private var textures: [TextureResource] = []
    private var imported: [(Int, Entity)] = []
    private var job: Task<Void, Never>?
    private var deferred = false
    var awaitingFrame: Bool { deferred || job != nil }
    private(set) var light: Daylight
    private var lastStart = -Double.infinity
    let layout: RoomLayout
    weak var motion: RoomMotion?
    var casters: [LightBake.Caster] = []

    init(layout: RoomLayout, light: Daylight) {
        self.layout = layout
        self.light = light
    }

    func bind(_ entity: Entity, _ receiver: LightBake.Receiver) throws {
        guard let material = entity.components[ModelComponent.self]?.materials.first as? UnlitMaterial,
              let texture = material.color.texture?.resource else { throw CocoaError(.coderInvalidValue) }
        receivers.append(receiver)
        textures.append(texture)
    }

    func bindImported(_ entity: Entity, index: Int) { imported.append((index, entity)) }

    func cancel() {
        deferred = false
        job?.cancel()
        job = nil
        lastStart = -Double.infinity
    }

    func update(_ sky: Atmosphere) {
        deferred = false
        guard job == nil, !light.windows.isEmpty, sky.needsLighting(from: light.sky) else { return }
        let now = CACurrentMediaTime()
        // A paused sky can still change twice inside the throttle window.
        deferred = now - lastStart < 0.13
        guard !deferred else { return }
        lastStart = now
        let input = LightBake(layout: layout, switches: light.switches, casters: casters, receivers: receivers)
        let worker = Task.detached(priority: .userInitiated) { try input.render(sky) }
        job = Task { [weak self] in
            do {
                let (light, images) = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: { worker.cancel() }
                guard let self, !Task.isCancelled else { return }
                for (texture, image) in zip(textures, images) {
                    try texture.replace(withImage: image, options: .init(semantic: .color, mipmapsMode: .none))
                }
                if !imported.isEmpty {
                    for (index, entity) in imported {
                        let item = layout.items[index]
                        let surface = SurfaceLight(light: light, pose: layout.pose(of: item), kind: item.kind, receiver: index)
                        Decor.tint(entity, sample: surface.sample([174, 174, 174], at: [0, item.kind.height / 2, 0]))
                    }
                }
                motion?.relight(light)
                self.light = light
                job = nil
            } catch {
                guard !Task.isCancelled else { return }
                Logger(subsystem: "com.meidorislav.Nook", category: "Rendering").error("Lightmap update failed: \(error)")
                self?.job = nil
            }
        }
    }
}
