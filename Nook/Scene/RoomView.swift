@preconcurrency import QuartzCore
import MetalKit
import RealityKit
import os

/// Keep the simulation clock and display link under the same visibility gate.
struct FrameClock {
    private(set) var running = false
    private var last: TimeInterval?

    mutating func setRunning(_ value: Bool) {
        running = value
        if !running { last = nil }
    }

    mutating func step(at time: TimeInterval) -> TimeInterval? {
        guard running else { return nil }
        defer { last = time }
        return min(max(time - (last ?? time), 0), 0.1)
    }
}

@MainActor
final class RoomView: MTKView, MTKViewDelegate {
    private var renderer: RealityRenderer?
    private var finish: FinishPass?
    private let camera = Entity()
    private var orbit = OrbitCamera.room
    private var zoom: Float = 1
    private var clock = FrameClock()
    private var dragOrigin: CGPoint?
    private var dragStart = OrbitCamera()
    private var dragged = false
    private let logger = Logger(subsystem: "com.meidorislav.Nook", category: "Rendering")
    private(set) var submissions = 0
    weak var controls: Controls?
    private let room = RoomScene()
    private var moving: RoomItem?
    private var candidate: RoomItem?
    var onFailure: ((String) -> Void)?

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 480, height: 440), device: MTLCreateSystemDefaultDevice())
        isPaused = true
        enableSetNeedsDisplay = false
        colorPixelFormat = .bgra8Unorm_srgb
        framebufferOnly = false
        autoResizeDrawable = true
        layer?.isOpaque = false
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("RoomView requires programmatic initialization") }

    func setRunning(_ active: Bool) {
        guard active != clock.running else { return }
        if active && renderer == nil {
            guard let device else {
                onFailure?("Metal is unavailable on this Mac.")
                return
            }
            do {
                let scene = try RealityRenderer()
                scene.cameraSettings.colorBackground = .color(NSColor.clear.cgColor)
                scene.cameraSettings.isToneMappingEnabled = false
                scene.cameraSettings.antialiasing = .multisample4X
                updateCamera()
                try refresh(controls?.layout ?? .starter)
                scene.entities.append(contentsOf: [camera, room.root])
                scene.activeCamera = camera
                renderer = scene
                finish = try? FinishPass(device: device)
                if finish == nil { logger.warning("Rendering without the optional Metal finish pass.") }
            } catch {
                onFailure?(error.localizedDescription)
                return
            }
        }
        controls?.environment.weather.setActive(active)
        if !active { room.pause() }
        clock.setRunning(active)
        isPaused = !active
        logger.info("Running \(active), total submissions \(self.submissions)")
    }

    func draw(in view: MTKView) {
        // A SwiftUI host can attach the Metal layer with zero contentsScale on the first frame.
        if let layer, let window, layer.contentsScale != window.backingScaleFactor {
            layer.contentsScale = window.backingScaleFactor
        }
        guard let renderer, let dt = clock.step(at: CACurrentMediaTime()),
              let drawable = currentDrawable else { return }
        do {
            var frame = controls?.environment.frame(delta: dt) ?? (sky: Atmosphere(), time: 0)
            if room.cities.isEmpty { frame.sky.flash = 0 }
            room.animate(frame.sky, time: frame.time)
            let finished = try finish?.draw(renderer, deltaTime: dt, drawable: drawable,
                                            preset: controls?.lighting ?? .morning, sky: frame.sky)
            if finished != true {
                let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: drawable.texture))
                try renderer.updateAndRender(deltaTime: dt, cameraOutput: output, whenScheduled: { _ in
                    drawable.present()
                })
            }
            submissions += 1
        } catch {
            setRunning(false)
            self.renderer = nil
            onFailure?(error.localizedDescription)
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    private func updateCamera() {
        orbit.scale = orbit.fittedSpan * zoom
        var lens = OrthographicCameraComponent()
        lens.near = 0.1
        lens.far = 20
        lens.scaleDirection = .vertical
        lens.scale = orbit.scale * 0.5  // RealityKit takes the half-height of the frustum.
        camera.components.set(lens)
        room.parallax(orbit)
        camera.look(at: orbit.target, from: orbit.position, relativeTo: nil)
    }

    func refresh(_ layout: RoomLayout) throws {
        let sky = controls?.environment.sample(at: Date()) ?? Atmosphere()
        let fallback: LightingPreset = sky.night > 0.5 ? .rainyNight : sky.gold > 0.5 ? .sunset : .morning
        try room.display(layout, orbit: orbit, preset: fallback, sky: sky)
    }

    func highlight(_ item: RoomItem?) { room.preview(item) }

    func reset() {
        cancelDrag()
        orbit = .room
        zoom = 1
        controls?.select(nil)
        updateCamera()
    }

    func cancelDrag() {
        if let moving { room.preview(moving) }
        moving = nil
        candidate = nil
        dragOrigin = nil
        controls?.feedback = nil
    }

    override func cancelOperation(_ sender: Any?) {
        if controls?.dialog != nil { controls?.dialog = nil }
        else if dragOrigin != nil { cancelDrag() }
        else if controls?.editing == true { controls?.toggleEditing() }
        else { window?.performClose(sender) }
    }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func point(_ event: NSEvent) -> CGPoint {
        var p = convert(event.locationInWindow, from: nil)
        if !isFlipped { p.y = bounds.height - p.y }
        return p
    }

    private func pick(_ p: CGPoint) -> UUID? {
        let boxes = controls?.layout.hitBoxes ?? []
        return orbit.pick(point: p, viewport: bounds.size, boxes: boxes).flatMap(UUID.init)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        beginDrag(at: point(event), group: event.modifierFlags.contains(.option))
    }

    func beginDrag(at start: CGPoint, group: Bool = false) {
        dragOrigin = start
        dragStart = orbit
        dragged = false
        if let controls, controls.editing {
            var picked = controls.layout.item(pick(start))
            if group {
                while let parent = controls.layout.item(picked?.parentID) { picked = parent }
            }
            controls.select(picked?.id)
            moving = picked
        }
    }

    override func mouseDragged(with event: NSEvent) {
        drag(to: point(event))
    }

    func drag(to p: CGPoint) {
        guard let start = dragOrigin else { return }
        let dx = p.x - start.x, dy = p.y - start.y
        guard dragged || hypot(dx, dy) > 3 else { return }
        dragged = true
        if let moving, let controls {
            let item = orbit.dragged(moving, in: controls.layout, from: start, to: p, viewport: bounds.size)
            guard item != candidate else { return }
            candidate = item
            do {
                try controls.replacing(item).validate()
                controls.feedback = nil
                room.preview(item)
            } catch {
                controls.feedback = error.localizedDescription
                room.preview(item, valid: false)
            }
        } else {
            orbit.azimuth = min(1.27, max(0.30, dragStart.azimuth - Float(dx) * 0.009))
            orbit.elevation = min(0.91, max(0.23, dragStart.elevation + Float(dy) * 0.007))
            updateCamera()
        }
    }

    override func mouseUp(with event: NSEvent) {
        finishDrag(at: point(event), doubleClick: event.clickCount == 2)
    }

    func finishDrag(at p: CGPoint, doubleClick: Bool = false) {
        guard dragOrigin != nil else { return }
        defer {
            dragOrigin = nil
            moving = nil
            candidate = nil
        }
        if let candidate, let moving {
            room.preview(moving)
            if bounds.contains(p) { controls?.move(candidate) }
            else { controls?.feedback = "Move canceled." }
        } else if !dragged {
            let id = moving?.id ?? pick(p)
            if id == nil && doubleClick { reset() }
            else { controls?.select(id) }
        }
    }

    override func keyDown(with event: NSEvent) {
        guard let controls, controls.editing, controls.selection != nil, dragOrigin == nil else {
            super.keyDown(with: event)
            return
        }
        switch event.keyCode {
        case 123: controls.nudge(-1, 0)
        case 124: controls.nudge(1, 0)
        case 125: controls.nudge(0, 1)
        case 126: controls.nudge(0, -1)
        default: super.keyDown(with: event)
        }
    }

    override func magnify(with event: NSEvent) {
        guard dragOrigin == nil else { return }
        zoom = min(1.35, max(0.37, zoom * exp(-Float(event.magnification))))
        updateCamera()
    }
}
