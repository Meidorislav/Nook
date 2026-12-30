import Foundation
import Metal
import RealityKit
import Testing
import simd
@testable import Nook

struct CatRigTests {
    @Test func everyActionKeepsOneValidSkinnedSurface() {
        var art = CatArt()
        var count: Int?
        for action in CatAction.allCases {
            for i in 0...18 {
                let t = Float(i) / 18
                let pose = CatPose(CatFrame(action: action, elapsed: t * 5, progress: t,
                                            time: t * 5, stride: t, look: [0.4, -0.07]))
                art.pose(pose)
                if count == nil { count = art.vertices.count }
                #expect(art.vertices.count == count)
                #expect(art.vertices.count.isMultiple(of: 3))
                #expect(art.vertices.count < Int(UInt16.max))
                let valid = art.vertices.allSatisfy {
                    let p = $0.point
                    return (0...1).contains($0.uv.x) && (0...1).contains($0.uv.y)
                        && (-0.55...0.55).contains(p.x) && (-0.02...0.85).contains(p.y)
                        && (-0.85...0.65).contains(p.z)
                }
                #expect(valid, "Vertex outside dynamic mesh bounds in \(action) at \(t)")
                let faces = stride(from: 0, to: art.vertices.count, by: 3)
                #expect(faces.allSatisfy { i in
                    let a = art.vertices[i].point
                    let b = art.vertices[i+1].point
                    let c = art.vertices[i+2].point
                    return simd_length_squared(simd_cross(b-a, c-a)) > 1e-20
                })
            }
        }
    }

    @Test func breathBlinkTailAndPawContact() {
        let start = CatPose(CatFrame())
        let asleep = CatPose(CatFrame(time: 0.6))
        #expect(start.eyelid == 0 && asleep.eyelid == 0)
        #expect(start.breath != asleep.breath)
        #expect(start.tail != asleep.tail)
        let blink = CatPose(CatFrame(action: .sitting, time: 2.1))
        let open = CatPose(CatFrame(action: .sitting, time: 2.6))
        #expect(blink.eyelid < 0.01 && open.eyelid > 0.95)
        for i in 0...60 {
            let t = Float(i) / 60
            let walk = CatPose(CatFrame(action: .walking, stride: t))
            #expect(walk.feet.filter { abs($0.y) < 0.001 }.count >= 2)
        }
        let a = CatPose(CatFrame(action: .walking, stride: 0.1))
        let b = CatPose(CatFrame(action: .walking, stride: 0.3))
        #expect(abs(b.feet[0].z - a.feet[0].z + 0.2 * 0.47) < 0.0001)
        let apex = CatPose(CatFrame(action: .jumping, progress: 0.5))
        #expect(apex.feet.allSatisfy { $0.y > 0.08 })
        for phase: Float in [0, 0.18, 0.82, 1] {
            let jump = CatPose(CatFrame(action: .jumping, progress: phase))
            #expect(jump.feet.allSatisfy { abs($0.y) < 0.001 })
        }
    }

    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func coatChangesPaletteAndReusesGeometryAcrossPoses() throws {
        var textures: [TextureResource] = []
        for coat in CatCoat.allCases {
            let rig = try CatRig(coat: coat)
            let body = try #require(rig.root.findEntity(named: "Coat") as? ModelEntity)
            let base = try #require(body.model)
            let skin = try #require(base.mesh.lowLevelMesh)
            let material = try #require(base.materials.first as? UnlitMaterial)
            let texture = try #require(material.color.texture?.resource)
            #expect(!textures.contains(texture))
            textures.append(texture)
            func positions() -> [SIMD3<Float>] {
                var points: [SIMD3<Float>] = []
                skin.withUnsafeBytes(bufferIndex: 0) { bytes in
                    points = bytes.bindMemory(to: CatArt.Vertex.self).map(\.point)
                }
                return points
            }
            var previous = positions()
            for (index, action) in CatAction.allCases.enumerated() {
                rig.animate(CatFrame(action: action, progress: 0.25, time: Float(index)))
                rig.animate(CatFrame(action: action, progress: 0.75, time: Float(index) + 0.5))
                // Read through the original buffer handle. RealityKit can
                // return different Swift wrappers for the same resource.
                let current = positions()
                #expect(current.count == previous.count)
                #expect(current != previous)
                previous = current
            }
        }
    }

    @Test func sleepingPoseFitsTheSavedFootprintThroughoutBreathing() {
        var art = CatArt()
        for i in 0...24 {
            art.pose(CatPose(CatFrame(time: Float(i) / 4)))
            let top = art.vertices.map { $0.point.y }.max() ?? 0
            #expect(top > 0 && top < ItemKind.cat.height)
            for turns in 0..<4 {
                let item = RoomItem(kind: .cat, turns: turns)
                let points = art.vertices.map { Pose.rotate($0.point.x, $0.point.z, turns: turns) }
                let width = points.map { abs($0.x) }.max() ?? 0
                let depth = points.map { abs($0.y) }.max() ?? 0
                #expect(width <= item.width / 2 && depth <= item.depth / 2)
            }
        }
    }
}
