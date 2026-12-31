import Foundation
import simd

/// A cat owns only transient world positions. Its saved placement is the
/// sleeping spot, never a waypoint written back into the room document.
struct CatBrain {
    enum Request: Equatable {
        case greet, play, roam, nap, visit(ItemKind)
    }

    let navigation: CatNavigation
    private(set) var spot: CatSpot
    private(set) var position: SIMD3<Float>
    private(set) var yaw: Float
    private(set) var scale: Float
    private(set) var frame = CatFrame()
    private(set) var ground: Float
    private var seed: UInt64
    private var duration: Float = 10
    private var steps: [CatStep] = []
    private var queued: Request?
    private var arrival: CatAction = .idle
    private var goalYaw: Float
    private var firstNap = true
    private var curiosity: Float = 0
    private var cooldown: Float = 0
    var roaming = true
    private var wet = false
    var closedWindows: Set<UUID> = []
    private func visibleSill(_ spot: CatSpot) -> Bool {
        spot.kind == .window && spot.support.map { !closedWindows.contains($0) } == true
    }
    private var turning = false
    private var noticed = false

    init(navigation: CatNavigation, seed: UInt64) {
        self.navigation = navigation
        self.seed = seed
        let home = navigation.home
        spot = home
        position = home.position
        ground = home.position.y
        yaw = home.yaw
        goalYaw = yaw
        scale = home.scale
    }

    private mutating func random() -> Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Float(seed >> 40) / 16777216
    }

    private mutating func enter(_ action: CatAction) {
        frame.action = action
        frame.elapsed = 0
        frame.progress = 0
        switch action {
        case .sleeping: duration = 22 + 15 * random()
        case .idle: duration = 1.8 + random() * 1.5
        case .sitting: duration = 4 + random() * 3
        case .lookingOutside: duration = 7 + random() * 6
        case .grooming: duration = 4.5
        case .stretching: duration = 2.4
        case .reactingToUser: duration = 2.6
        case .playing: duration = 3.8
        case .walking, .jumping: break
        }
    }

    mutating func request(_ command: Request) {
        if inTransit {
            // Complete the current step, including landing, before redirecting.
            queued = command
            return
        }
        firstNap = false
        turning = false
        steps.removeAll()
        queued = nil
        switch command {
        case .greet:
            noticed = true
            cooldown = 7
            enter(.reactingToUser)
        case .play:
            if spot.kind == .window || spot.kind == .chair {
                go([navigation.home], then: .playing)
            } else {
                enter(.playing)
            }
        case .nap:
            go([navigation.home], then: .sleeping)
        case .visit(let kind):
            let options = ([navigation.home] + navigation.spots).filter { $0.kind == kind }
            let action: CatAction = kind == .window ? .lookingOutside : kind == .bed ? .sleeping : .sitting
            go(options, then: action)
        case .roam:
            let options = navigation.spots + [navigation.home]
            let start = Int(random() * Float(options.count))
            go(Array(options[start...] + options[..<start]), then: .sitting)
        }
    }

    /// Lead a landing just enough to see past the backrest during flight.
    var chairYaw: Float? {
        if spot.kind == .chair { return spot.yaw }
        if let next = steps.first?.target, next.kind == .chair { return next.yaw }
        return nil
    }

    var inTransit: Bool { frame.action == .walking || frame.action == .jumping }

    private mutating func go(_ options: [CatSpot], then action: CatAction) {
        for destination in options where simd_distance(position, destination.position) > 0.03 {
            guard let path = navigation.route(from: spot, to: destination), !path.isEmpty else { continue }
            steps = path
            arrival = visibleSill(destination) ? .lookingOutside : action
            if frame.action == .sleeping { enter(.stretching) }
            else { startStep() }
            return
        }
        if options.contains(spot) {
            goalYaw = spot.yaw
            enter(action)
        } else {
            enter(.sitting)
        }
    }

    private mutating func startStep() {
        guard let step = steps.first else {
            goalYaw = spot.yaw
            enter(arrival == .lookingOutside && spot.kind == .window && !visibleSill(spot) ? .sitting : arrival)
            return
        }
        let offset = step.target.position - position
        if abs(offset.x) + abs(offset.z) > 0.01 { goalYaw = atan2(offset.x, offset.z) }
        let distance = simd_length(offset)
        let angle = abs(atan2(sin(goalYaw - yaw), cos(goalYaw - yaw)))
        turning = angle > 0.62
        if turning {
            enter(.idle)
            duration = angle / 7
            return
        }
        if step.jump > 0 {
            enter(.jumping)
            // Calibrate flight time to the parabola's vertical acceleration.
            duration = max(0.66, sqrt(8 * step.jump / 9.81) / 0.64)
        } else {
            enter(.walking)
            duration = max(0.16, distance / 0.64)
        }
    }

    private mutating func move() {
        guard let step = steps.first else { enter(.idle); return }
        let flying = step.jump > 0
        let u = frame.progress
        let t = flying ? min(1, max(0, (u - 0.18) / 0.64)) : u
        let end = step.target
        if flying && t > 0.67 { goalYaw = end.yaw }
        let before = position
        position = spot.position + (end.position - spot.position) * t
        scale = spot.scale + (end.scale - spot.scale) * (t * t * (3 - 2*t))
        if flying {
            position.y += 4 * step.jump * t * (1 - t)
            ground = t < 0.5 ? spot.position.y : end.position.y
        } else {
            if position.y < 0.04 { position.y = navigation.floorHeight(at: position) }
            ground = position.y
            let delta = position - before
            frame.stride += simd_length(SIMD2(delta.x, delta.z)) / (0.47 * scale)
        }
        guard u >= 1 else { return }
        spot = end
        position = end.position
        ground = end.position.y
        steps.removeFirst()
        if let command = queued {
            enter(.idle)
            request(command)
        } else {
            startStep()
        }
    }

    private mutating func choose(_ sky: Atmosphere) {
        if turning {
            turning = false
            startStep()
            return
        }
        if !roaming && steps.isEmpty && frame.action != .reactingToUser {
            if frame.action == .playing || frame.action == .grooming || frame.action == .lookingOutside {
                enter(.sitting)
            } else if spot == navigation.home {
                enter(.sleeping)
            } else {
                enter(.sitting)
            }
            return
        }
        if frame.action == .sleeping {
            firstNap = false
            if sky.deep > 0.48 {
                enter(.sleeping)
            } else {
                enter(.stretching)
            }
            return
        }
        if frame.action == .stretching && !steps.isEmpty { startStep(); return }
        if sky.deep > 0.48 && frame.action != .reactingToUser {
            request(.nap)
            return
        }
        switch frame.action {
        case .stretching:
            request(.roam)
        case .reactingToUser:
            enter(spot.kind == .window || spot.kind == .chair ? .sitting : .playing)
        case .lookingOutside, .playing, .grooming:
            enter(.sitting)
        case .sitting:
            let chance = random()
            if wet && visibleSill(spot) && chance < 0.5 { enter(.lookingOutside) }
            else if chance < 0.25 { enter(.grooming) }
            else if chance < 0.42 { request(.nap) }
            else if spot.kind == .window || spot.kind == .chair { request(.roam) }
            else { enter(.idle) }
        default:
            let chance = random()
            if chance < 0.18 { enter(.grooming) }
            else if chance < 0.31 { enter(.playing) }
            else if chance < 0.42 && sky.night > 0.5 { request(.nap) }
            else { request(.roam) }
        }
    }

    /// The caller supplies only visible time. A long sleep never advances an
    /// entire jump in one frame or consumes a backlog of random decisions.
    mutating func tick(_ delta: Float, sky: Atmosphere, attention: SIMD2<Float>? = nil, autonomous: Bool = true) {
        let dt = min(0.1, max(0, delta))
        guard dt > 0 else { return }
        frame.time += dt
        frame.elapsed += dt
        frame.progress = min(1, frame.elapsed / duration)
        let raining = [.rain, .downpour, .storm].contains(sky.weather)
        if autonomous, roaming, raining, !wet, navigation.hasWindow, sky.deep < 0.48, steps.isEmpty {
            // A desk can occupy the ledge. Prefer a chair facing the window
            // in that case, without crossing its backrest to reach the glass.
            let ledges = navigation.spots.filter(visibleSill)
            let chairs = navigation.spots.filter { $0.kind == .chair && navigation.facesWindow($0, excluding: closedWindows) }
            if !ledges.isEmpty || !chairs.isEmpty {
                firstNap = false
                go(ledges + chairs, then: .lookingOutside)
            }
        }
        if frame.action == .lookingOutside && !visibleSill(spot) &&
            (spot.kind != .chair || !navigation.facesWindow(spot, excluding: closedWindows)) {
            enter(.sitting)
        }
        wet = raining
        cooldown = max(0, cooldown - dt)
        curiosity = attention == nil ? 0 : curiosity + dt
        if attention == nil { noticed = false }
        if !noticed && attention != nil && curiosity >= 0.18 && cooldown == 0 && steps.isEmpty && autonomous {
            noticed = true
            request(.greet)
        }
        if inTransit {
            move()
        } else if frame.progress >= 1 && autonomous {
            choose(sky)
        } else if firstNap && frame.action == .sleeping && sky.deep > 0.48 {
            duration = 30
        }
        let turn = atan2(sin(goalYaw - yaw), cos(goalYaw - yaw))
        let speed: Float = inTransit || turning ? 10 : 4
        yaw += min(speed * dt, max(-speed * dt, turn))
        let watching = frame.action == .reactingToUser || frame.action == .sitting || frame.action == .playing
        var gaze: SIMD2<Float> = .zero
        if watching, let attention {
            let angle = attention.x - yaw
            gaze = [min(0.83, max(-0.83, atan2(sin(angle), cos(angle)))), attention.y]
        }
        frame.look += (gaze - frame.look) * (1 - exp(-10 * dt))
    }
}
