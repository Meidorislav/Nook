import Foundation
import Metal
import RealityKit
import Testing
import simd
@testable import Nook

struct DisplayOptionsTests {
    @Test func preferencesSurviveEncodingWithoutTransientDimming() throws {
        let options = DisplayOptions(theme: .sakura, pcLight: .violet, shadows: false, effects: false)
        let switches = RoomSwitches(appearance: options, dimmed: true, lowPower: true)
        let data = try JSONEncoder().encode(switches.appearance)
        let restored = RoomSwitches(appearance: try JSONDecoder().decode(DisplayOptions.self, from: data))
        #expect(restored.appearance == options)
        #expect(restored.decorativeLevel == 1 && restored.lampLevel == 1)
    }

    @Test func eachThemeChangesMaterialsWithoutChangingLightingGeometry() {
        let layout = RoomLayout.starter
        var floors = Set<SIMD3<Float>>()
        var walls = Set<SIMD3<Float>>()
        var rugs = Set<[UInt8]>()
        var posters = Set<[UInt8]>()
        let reference = Daylight(layout)
        for theme in RoomTheme.allCases {
            let switches = RoomSwitches(appearance: DisplayOptions(theme: theme))
            let light = Daylight(layout, switches: switches)
            floors.insert(light.floor(x: 0.1, z: 0.25))
            walls.insert(light.plaster(.right, horizontal: 0.25, height: 0.85))
            posters.insert(Shell.posterMesh(light, item: RoomItem(kind: .poster)).pixels)
            let surface = SurfaceLight(light: light, pose: Pose(x: 0, y: 0, z: 0, turns: 0), kind: .rug, receiver: 0)
            rugs.insert(StudyTexture.bake(palette: [], surface: .rug, daylight: 1, lighting: surface))
            #expect(light.openings == reference.openings && light.lamps == reference.lamps)
        }
        #expect(floors.count == RoomTheme.allCases.count)
        #expect(walls.count == RoomTheme.allCases.count)
        #expect(rugs.count == RoomTheme.allCases.count)
        #expect(posters.count == RoomTheme.allCases.count)
    }

    @Test func disablingCastShadowsRetainsTheWindowBeam() {
        let layout = RoomLayout(items: [RoomItem(kind: .window)])
        let mask: [SIMD3<Float>] = [[-1.1, 0.30, -0.34], [-1.1, 1, -0.34],
                                     [-1.1, 1, 0.52], [-1.1, 0.30, 0.52]]
        for enabled in [true, false] {
            var light = Daylight(layout, switches: RoomSwitches(appearance: DisplayOptions(shadows: enabled)))
            light.cast(mask, indices: [0, 1, 2, 0, 2, 3], owner: 3)
            #expect(light.sunlight(at: [-0.1, 0, -0.8]) == (enabled ? 0 : 1))
            #expect(light.sunlight(at: [-0.1, 0, 1.3]) == 0)
        }
    }

    @Test func focusAndPowerResponsesPreserveTheLampSwitch() {
        let lamp = RoomItem(kind: .bedsideLamp)
        let layout = RoomLayout(items: [lamp])
        let p = SIMD3<Float>(0.1, 0, 0.4)
        func level(_ options: RoomSwitches) -> Float {
            Daylight(layout, switches: options).illuminate([90, 62, 33], at: p).x
        }
        var switches = RoomSwitches()
        let normal = level(switches)
        switches.dimmed = true
        #expect(level(switches) == normal)
        switches.lowPower = true
        let reduced = level(switches)
        switches.activate(lamp)
        #expect(level(switches) < reduced && reduced < normal)
        switches.lowPower = false
        #expect(Daylight(layout, switches: switches).lamps.isEmpty)
    }

    @Test func fanSpeedTracksLoadWithoutDiscontinuitiesOrCatchup() {
        var drive = FanDrive()
        var resting = FanDrive()
        let first = drive.advance(to: 8100, load: 0)
        #expect(drive.advance(to: 8100, load: 1) == first)
        #expect(resting.advance(to: 8100, load: nil) == first)
        for i in 1...60 {
            let time = 8100 + Double(i) / 60
            _ = drive.advance(to: time, load: 1)
            _ = resting.advance(to: time, load: 0.1)
        }
        let busy = drive.advance(to: 8101, load: .nan)
        let calm = resting.advance(to: 8101, load: nil)
        #expect(busy > calm + 1.3)
        #expect(drive.advance(to: 8101.016, load: nil) - busy < 0.07)
        #expect(drive.advance(to: 0, load: nil) == 0)
    }

    @Test func dimmingTheGarlandKeepsGlassAndUnlitBulbsUnchanged() {
        func sample(_ mode: Int, _ level: Float) -> [WindowWeave.Vertex] {
            var art = WindowWeave()
            art.draw(curtains: false, lights: true, travel: 0, mode: mode, sky: .preset(.rainyNight),
                     time: 0.55, brightness: level)
            return art.vertices
        }
        let dimmed = RoomSwitches(dimmed: true).decorativeLevel
        for mode in [0, 1] {
            let regular = sample(mode, 1)
            let dim = sample(mode, dimmed)
            #expect(regular.map(\.point) == dim.map(\.point))
            #expect(regular.map(\.uv) != dim.map(\.uv))
        }
        #expect(sample(2, 1) == sample(2, dimmed))
    }

    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func pcPaletteSpillAndDimmingFollowTheTower() throws {
        let pc = RoomItem(kind: .tower)
        let layout = RoomLayout(items: [pc])
        let mesh = try Study.geometry(.tower, daylight: 1).snapshot
        let p = SIMD3<Float>(0, 0.22, 0.30) * pc.kind.scale
        var colors = Set<SIMD3<Float>>()
        var palettes = Set<[UInt8]>()
        for color in PCLight.allCases {
            var switches = RoomSwitches(appearance: DisplayOptions(pcLight: color))
            let light = Daylight(layout, switches: switches)
            let surface = SurfaceLight(light: light, pose: layout.pose(of: pc), kind: .tower, receiver: 0)
            let atlas = mesh.bake(children: [], lighting: surface).0
            palettes.insert(Array(atlas.prefix(StudyTexture.width * 4)))
            let glow = light.illuminate(.zero, at: p)
            colors.insert(glow)
            switches.dimmed = true
            let focus = Daylight(layout, switches: switches)
            #expect(!focus.canReuseWalls(from: light))
            if color == .off {
                #expect(glow == Daylight(RoomLayout(items: [])).illuminate(.zero, at: p))
            } else {
                #expect(simd_length(glow) > simd_length(focus.illuminate(.zero, at: p)))
            }
        }
        #expect(colors.count == PCLight.allCases.count)
        #expect(palettes.count == PCLight.allCases.count)
    }

    @MainActor @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func browserArtworkReplacesCodeAndEffectsSwitchOmitsParticles() throws {
        let monitor = RoomItem(kind: .monitor)
        let mug = RoomItem(kind: .mug)
        let layout = RoomLayout(items: [monitor, mug, RoomItem(kind: .window)])
        var switches = RoomSwitches(appearance: DisplayOptions(effects: false))
        switches.monitors[monitor.id] = RoomSwitches.Display.browser.rawValue
        let variant = switches.variant(for: monitor)
        let browser = try Study.geometry(.monitor, daylight: 1, variant: variant)
        let screen = try browser.model(name: "Display", children: [])
        let cup = try Study.make(.mug, daylight: 1)
        let root = Entity()
        let light = Daylight(layout, switches: switches)
        let motion = try RoomMotion(layout: layout, objects: [monitor.id: screen, mug.id: cup], root: root, light: light)
        motion.relight(light)
        #expect(screen.findEntity(named: "Caret") == nil)
        #expect(cup.findEntity(named: "Steam") == nil)
        #expect(root.findEntity(named: "Sunlit dust") == nil)
        #expect(browser.faces.contains { $0.emissive && $0.color == [97, 197, 220] })
        switches.activate(monitor)
        #expect(switches.display(for: monitor) == .sunset)
    }
}
