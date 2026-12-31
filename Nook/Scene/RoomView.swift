@preconcurrency import QuartzCore
import Combine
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
    private var renderedSwitches: RoomSwitches?
    private var renderedLayout: RoomLayout?

    func applyGraphics() {
        renderer?.cameraSettings.antialiasing = controls?.preferences.antialiasing == false ? .none : .multisample4X
    }
    private let camera = Entity()
    private var orbit = OrbitCamera.room
    private var zoom: Float = 1
    private var clock = FrameClock()
    private var dragOrigin: CGPoint?
    private var dragStart = OrbitCamera()
    private var dragged = false
    private let logger = Logger(subsystem: "com.meidorislav.Nook", category: "Rendering")
    private(set) var submissions = 0
    private var observations = Set<AnyCancellable>()
    private var refreshTask: Task<Void, Never>?
    private var settlingFrames = 0

    weak var controls: Controls? {
        didSet {
            observations.removeAll()
            guard let controls else { return }
            let workspace = NSWorkspace.shared
            let accessibility = workspace.notificationCenter
                .publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
                .map { _ in () }
            controls.objectWillChange
                .merge(with: controls.environment.objectWillChange,
                       controls.environment.weather.objectWillChange, accessibility)
                .sink { [weak self] in self?.requestFrames() }
                .store(in: &observations)
        }
    }

    // A paused simulation can still receive a new sky, camera or layout.
    // Re-arm the display link briefly for interaction and texture uploads.
    private func requestFrames() {
        guard clock.running else { return }
        refreshTask?.cancel()
        refreshTask = nil
        settlingFrames = 3
        if isPaused { isPaused = false }
    }

    private func settle(_ controls: Controls, sky: Atmosphere) {
        let environment = controls.environment
        guard environment.motionPaused, environment.clock.mode != .demo, !room.awaitingFrame else { return }
        if settlingFrames > 0 { settlingFrames -= 1; return }
        isPaused = true
        // Live solar light and thunder continue on a stationary scene.
        let storm = controls.preferences.sound.enabled && sky.weather == .storm
        guard environment.clock.mode == .live || storm else { return }
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(100))
            if !Task.isCancelled { self?.requestFrames() }
        }
    }
    private let room = RoomScene()
    private var tracking: NSTrackingArea?
    private var pointer: CGPoint?
    private var lastFollow = false
    private var followAzimuth: Float = 0
    private var manualAngle = false
    private var followZoom: Float = 0.34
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
                scene.cameraSettings.antialiasing = controls?.preferences.antialiasing == false ? .none : .multisample4X
                orbit = controls?.preferences.camera.camera ?? .room
                preferredFramesPerSecond = controls?.fps ?? 60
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
        controls?.setRunning(active)
        if active, let controls,
           renderedSwitches != controls.resolved(controls.layout) || renderedLayout != controls.layout {
            do { try refresh(controls.layout) }
            catch { controls.feedback = error.localizedDescription }
        }
        if !active {
            refreshTask?.cancel()
            refreshTask = nil
            room.pause()
            pointer = nil
        }
        clock.setRunning(active)
        if active {
            // Present a warm room without waiting for the display link to
            // restart. Do this after AppKit has finished the visibility change.
            if submissions > 0 {
                let count = submissions
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.clock.running, self.submissions == count else { return }
                    self.draw()
                }
            }
            requestFrames()
        } else {
            isPaused = true
            releaseDrawables()
            finish?.releaseTargets()
        }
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
            if !room.hasDaylight { frame.sky.flash = 0 }
            room.setEditing(controls?.editing == true)
            if let id = controls?.pet?.id {
                if room.activeCat != id { room.chooseCat(id) }
                if let p = pointer, let pet = room.cats[id] {
                    let center = orbit.project(pet.focus, viewport: bounds.size)
                    if hypot(center.x - p.x, center.y - p.y) > max(45, bounds.height * 0.63 / CGFloat(orbit.scale)) {
                        if room.hovered == id { room.hover(nil) }
                        room.attention = nil
                    }
                }
            }
            room.animate(frame.sky, time: frame.time, cpuLoad: controls?.signals.cpu,
                         roaming: controls?.preferences.roaming ?? true)
            trackPet(delta: Float(dt))
            if let controls, controls.preferences.sound.enabled, let switches = renderedSwitches {
                let cat = controls.pet.flatMap { room.cats[$0.id] }
                controls.audio.update(sky: frame.sky, layout: controls.layout, switches: switches, orbit: orbit,
                                      catPosition: cat?.focus, catAction: cat?.brain.frame.action)
            }
            let finished = controls?.preferences.glow == false ? false : try finish?.draw(renderer, deltaTime: dt, drawable: drawable,
                                            preset: controls?.lighting ?? .morning, sky: frame.sky)
            if finished != true {
                let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: drawable.texture))
                try renderer.updateAndRender(deltaTime: dt, cameraOutput: output, whenScheduled: { _ in
                    drawable.present()
                })
            }
            submissions += 1
            if let controls { settle(controls, sky: frame.sky) }
        } catch {
            setRunning(false)
            self.renderer = nil
            onFailure?(error.localizedDescription)
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { requestFrames() }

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
        let switches = controls?.resolved(layout) ?? RoomSwitches()
        try room.display(layout, orbit: orbit, preset: fallback, sky: sky,
                         switches: switches)
        requestFrames()
        renderedSwitches = switches
        renderedLayout = layout
        room.setEditing(controls?.editing == true)
    }

    func highlight(_ item: RoomItem?) {
        room.setEditing(controls?.editing == true)
        room.preview(item)
    }

    func destinations(for id: UUID) -> [ItemKind] {
        // SwiftUI can construct the paw menu before the first Metal frame.
        // Fall back to the same committed layout until the rig is available.
        guard let layout = controls?.layout, let cat = layout.item(id), cat.kind == .cat else { return [] }
        let nav = room.cats[id]?.brain.navigation ?? CatNavigation(layout: layout, cat: cat)
        return [.rug, .bed, .chair, .desk, .window].filter { kind in
            nav.home.kind == kind || nav.spots.contains { $0.kind == kind }
        }
    }

    func ask(_ request: CatBrain.Request, of id: UUID) {
        guard controls?.editing == false, let cat = room.cats[id] else { return }
        controls?.petID = id
        room.chooseCat(id)
        pointer = nil
        room.attention = request == .greet ? [orbit.azimuth, orbit.elevation * 0.7] : nil
        cat.request(request)
    }

    private func trackPet(delta: Float) {
        let following = controls?.following == true && controls?.editing == false
        let cat = following ? controls?.pet.flatMap { room.cats[$0.id] } : nil
        guard cat != nil || lastFollow else { return }
        if !lastFollow {
            followZoom = 0.34
            followAzimuth = orbit.azimuth
            manualAngle = false
        }
        let target = cat?.focus ?? OrbitCamera.room.target
        let span: Float = cat == nil ? 1 : followZoom
        lastFollow = true
        let instant = controls?.environment.motionPaused == true || controls?.editing == true
        let amount: Float = instant ? 1 : 1 - exp(-8 * delta)
        var angle = followAzimuth
        if let yaw = cat?.brain.chairYaw, !manualAngle, !instant {
            if sin(yaw) < -0.5 { angle = 0.31 }
            if cos(yaw) < -0.5 { angle = 1.26 }
        }
        orbit.azimuth += (angle - orbit.azimuth) * (instant ? 1 : 1 - exp(-4 * delta))
        if abs(orbit.azimuth - angle) < 0.0002 { orbit.azimuth = angle }
        orbit.target += (target - orbit.target) * amount
        zoom += (span - zoom) * amount
        if simd_distance(orbit.target, target) < 0.0002 { orbit.target = target }
        if abs(zoom - span) < 0.0002 { zoom = span }
        if cat == nil && orbit.target == target && zoom == span && orbit.azimuth == angle { lastFollow = false }
        updateCamera()
    }

    func reset() {
        cancelDrag()
        lastFollow = false
        controls?.following = false
        orbit = controls?.preferences.camera.camera ?? .room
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
        let boxes = controls?.editing == true ? controls?.layout.hitBoxes ?? [] : room.viewBoxes
        return orbit.pick(point: p, viewport: bounds.size, boxes: boxes).flatMap(UUID.init)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseMoved, .mouseEnteredAndExited,
                                                         .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) { aim(at: point(event)) }
    override func mouseExited(with event: NSEvent) { aim(at: nil) }

    private func accessory(_ id: UUID?, at point: CGPoint) -> RoomSwitches.WindowControl? {
        guard let controls, let item = controls.layout.item(id) else { return nil }
        return orbit.windowControl(item, at: point, viewport: bounds.size,
                                   closed: controls.switches.closed.contains(item.id))
    }

    func aim(at point: CGPoint?) {
        requestFrames()
        pointer = point
        guard let controls, !controls.editing, controls.dialog == nil,
              dragOrigin == nil, let point, bounds.contains(point) else { room.hover(nil); return }
        let hit = pick(point)
        room.hover(hit, window: accessory(hit, at: point))
        guard controls.preferences.cursor, let id = controls.pet?.id, let cat = room.cats[id] else { return }
        let center = orbit.project(cat.focus, viewport: bounds.size)
        let dx = Float(point.x - center.x), dy = Float(point.y - center.y)
        let radius = max(45, Float(bounds.height) * 0.63 / orbit.scale)
        if hypot(dx, dy) < radius && (hit == id || hit == nil || hit == cat.brain.spot.support) {
            room.attention = [orbit.azimuth + dx / radius, min(0.55, max(-0.4, 0.16 - dy / radius))]
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        beginDrag(at: point(event), group: event.modifierFlags.contains(.option))
    }

    func beginDrag(at start: CGPoint, group: Bool = false) {
        aim(at: nil)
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
        requestFrames()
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
            if lastFollow {
                followAzimuth = orbit.azimuth
                manualAngle = true
            }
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
            else if controls?.editing == true { controls?.select(id) }
            else {
                controls?.activate(id, window: accessory(id, at: p))
                if let id, room.cats[id] != nil {
                    ask(.greet, of: id)
                    if doubleClick { controls?.following.toggle() }
                }
            }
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
        requestFrames()
        zoom = min(1.35, max(lastFollow ? 0.24 : 0.37, zoom * exp(-Float(event.magnification))))
        if controls?.following == true { followZoom = zoom }
        else { lastFollow = false }
        if !lastFollow { orbit.zoom(to: orbit.fittedSpan * zoom, around: point(event), viewport: bounds.size) }
        updateCamera()
    }
}
