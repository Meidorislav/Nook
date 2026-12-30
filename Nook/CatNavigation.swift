import Foundation
import simd

/// A temporary destination, in world meters at paw level. The support
/// identifies the editable object even when a duvet raises the landing.
struct CatSpot: Equatable, Sendable {
    let position: SIMD3<Float>
    let support: UUID?
    let kind: ItemKind?
    let yaw: Float
    let scale: Float

    fileprivate var floor: Bool { kind == nil || kind == .rug }
    fileprivate var xz: SIMD2<Float> { [position.x, position.z] }
}

struct CatStep: Equatable, Sendable {
    let target: CatSpot
    /// Add 4 · jump · t · (1 − t) to the linearly interpolated paw height.
    let jump: Float
}

/// An immutable visibility graph for a single committed room and cat.
/// Collision tests happen on layout changes, never on a display tick.
struct CatNavigation {
    private let windows: [RoomItem]
    var hasWindow: Bool { !windows.isEmpty }

    func facesWindow(_ spot: CatSpot, excluding closed: Set<UUID> = []) -> Bool {
        let forward = SIMD2(sin(spot.yaw), cos(spot.yaw))
        return windows.contains { window in
            guard !closed.contains(window.id) else { return false }
            let direction = SIMD2(window.position.x, window.position.z) - spot.xz
            return simd_dot(forward, direction) > 0.67 * simd_length(direction)
        }
    }

    let home: CatSpot
    let spots: [CatSpot]
    private let nodes: [CatSpot]
    private let edges: [[Edge]]
    private let rugs: [Bounds]

    private struct Edge {
        let index: Int
        let cost, jump: Float
    }

    /// Keep a full-width ledge where possible. Shorten it to avoid cutting
    /// through a desk, monitor or another prop in an existing layout.
    static func shelfDepth(for window: RoomItem, in layout: RoomLayout) -> Float {
        let left = window.wall == .left
        var depth: Float = 0.52
        for item in layout.items where !item.kind.mounted {
            let box = Bounds(item, pose: layout.pose(of: item))
            let u = left ? 1 : 0
            guard abs(box.center[u] - window.offset) <= window.width / 2 + RoomLayout.trim + box.half[u],
                  box.bottom < window.sill, box.top > window.sill - 0.065 else { continue }
            let clearance = RoomLayout.halfSize + box.center[1-u] - box.half[1-u]
            depth = min(depth, clearance - 0.01)
        }
        return max(window.depth, depth)
    }

    func floorHeight(at point: SIMD3<Float>) -> Float {
        let xz = SIMD2(point.x, point.z)
        return rugs.first { $0.contains(xz) }?.top ?? 0
    }

    init(layout: RoomLayout, cat: RoomItem) {
        windows = layout.items.filter { $0.kind == .window }
        let room = Terrain(layout, cat: cat)
        rugs = room.rugs
        let pose = layout.pose(of: cat)
        let ground = room.ground([pose.x, pose.z])
        let start = CatSpot(position: [pose.x, max(ground.position.y, pose.y), pose.z],
                            support: cat.parentID ?? ground.support,
                            kind: layout.item(cat.parentID)?.kind ?? ground.kind,
                            yaw: Float(pose.turns) * .pi / 2, scale: 1)
        home = start
        let candidates = room.destinations(layout: layout, home: start)
        let points = [start] + candidates + room.waypoints(for: [start] + candidates)
        nodes = points
        var graph = [[Edge]](repeating: [], count: points.count)
        for i in points.indices {
            for j in 0..<i {
                let a = points[i], b = points[j]
                guard let arc = room.connection(a, b) else { continue }
                let cost = simd_distance(a.position, b.position) + 0.06 + arc
                graph[i].append(Edge(index: j, cost: cost, jump: arc))
                graph[j].append(Edge(index: i, cost: cost, jump: arc))
            }
        }
        edges = graph
        var seen: Set<Int> = [0]
        var pending = [0]
        while let source = pending.popLast() {
            for edge in graph[source] where seen.insert(edge.index).inserted { pending.append(edge.index) }
        }
        spots = candidates.indices.compactMap { seen.contains($0 + 1) ? candidates[$0] : nil }
    }

    /// Dijkstra on a small room graph. Each extra transfer costs a little
    /// distance to favor long clear strides over a zigzag of equivalent length.
    func route(from: CatSpot, to: CatSpot) -> [CatStep]? {
        func index(_ spot: CatSpot) -> Int? {
            nodes.firstIndex { $0.support == spot.support && $0.position == spot.position }
        }
        guard let start = index(from), let finish = index(to) else { return nil }
        var cost = [Float](repeating: .infinity, count: nodes.count)
        var previous = [Int](repeating: -1, count: nodes.count)
        var lifts = [Float](repeating: 0, count: nodes.count)
        var visited = [Bool](repeating: false, count: nodes.count)
        cost[start] = 0
        while !visited[finish] {
            var next: Int?
            var best = Float.infinity
            for i in nodes.indices where !visited[i] && cost[i] < best {
                next = i
                best = cost[i]
            }
            guard let i = next else { return nil }
            visited[i] = true
            for edge in edges[i] where best + edge.cost < cost[edge.index] {
                cost[edge.index] = best + edge.cost
                previous[edge.index] = i
                lifts[edge.index] = edge.jump
            }
        }
        var result: [CatStep] = []
        var i = finish
        while i != start {
            let node = nodes[i], p = previous[i]
            let direction = node.xz - nodes[p].xz
            let target = node.floor && i != finish
                ? CatSpot(position: node.position, support: node.support, kind: node.kind,
                          yaw: atan2(direction.x, direction.y), scale: node.scale)
                : node
            result.append(CatStep(target: target, jump: lifts[i]))
            i = p
        }
        return result.reversed()
    }
}

private struct Bounds {
    let id: UUID
    let center, half: SIMD2<Float>
    let bottom, top: Float

    init(_ item: RoomItem, pose: Pose, offset: Float = 0, size: SIMD2<Float>? = nil,
         bottom: Float? = nil, top: Float? = nil) {
        id = item.id
        center = SIMD2(pose.x, pose.z) + Pose.rotate(0, offset, turns: pose.turns)
        let span = size ?? [item.kind.width, item.kind.depth]
        half = (pose.turns.isMultiple(of: 2) ? span : SIMD2(span.y, span.x)) / 2
        self.bottom = bottom ?? pose.y
        self.top = top ?? pose.y + item.kind.height
    }

    func contains(_ point: SIMD2<Float>, inset: Float = 0) -> Bool {
        simd_reduce_max(abs(point - center) - half) <= inset
    }

    /// Exact time interval during which a swept rectangle intersects this box.
    /// This also catches thin props between two consecutive animation frames.
    func crossing(_ start: SIMD2<Float>, _ delta: SIMD2<Float>, radius: SIMD2<Float>) -> ClosedRange<Float>? {
        let p = center - start, r = half + radius
        var enter: Float = 0, exit: Float = 1
        for i in 0...1 {
            if abs(delta[i]) < 0.00001 {
                if abs(p[i]) > r[i] { return nil }
            } else {
                let a = (p[i] - r[i]) / delta[i], b = (p[i] + r[i]) / delta[i]
                enter = max(enter, min(a, b))
                exit = min(exit, max(a, b))
                if enter > exit { return nil }
            }
        }
        return enter...exit
    }
}

private struct Terrain {
    typealias Point = SIMD2<Float>
    private let walkRadius: Float = 0.38
    private let headroom: Float = 0.74
    private var solids: [Bounds] = []
    private var barriers: [Bounds] = []
    private(set) var rugs: [Bounds] = []
    private var shelves: [UUID: Float] = [:]

    init(_ layout: RoomLayout, cat: RoomItem) {
        for item in layout.items where item.id != cat.id {
            let pose = layout.pose(of: item)
            switch item.kind {
            case .rug:
                rugs.append(Bounds(item, pose: pose))
            case .window:
                let depth = CatNavigation.shelfDepth(for: item, in: layout)
                shelves[item.id] = depth
                let ledge = Self.sill(item, depth: depth)
                let mount = Pose(x: ledge.x, y: item.sill - 0.065, z: ledge.y,
                                 turns: item.wall == .left ? 1 : 0)
                solids.append(Bounds(item, pose: mount, size: [item.width + 2 * RoomLayout.trim, depth],
                                     top: item.sill))
            case .poster:
                continue
            case .chair:
                // The backrest stays solid above the cushion, even on a
                // rotated chair. A jump through it is never a valid shortcut.
                let scale = item.kind.scale
                let seat = 0.551 * scale
                solids.append(Bounds(item, pose: pose, top: seat))
                solids.append(Bounds(item, pose: pose, offset: -0.24 * scale,
                                     size: [0.46 * scale, 0.15 * scale], bottom: seat))
            case .duvet:
                // Use the center of the folded quilt, below the tallest fold.
                solids.append(Bounds(item, pose: pose, top: pose.y + 0.11 * item.kind.scale))
            default:
                solids.append(Bounds(item, pose: pose))
            }
        }
        barriers = solids.filter { $0.bottom < headroom + ItemKind.rug.height }
    }

    private static func sill(_ item: RoomItem, depth: Float) -> Point {
        let inset = depth / 2 - RoomLayout.halfSize
        return item.wall == .left ? [inset, item.offset] : [item.offset, inset]
    }

    func ground(_ point: Point) -> CatSpot {
        let rug = rugs.first { $0.contains(point) }
        return CatSpot(position: [point.x, rug?.top ?? 0, point.y], support: rug?.id,
                       kind: rug == nil ? nil : .rug, yaw: 0.7, scale: 1)
    }

    private func clear(_ point: Point, radius: Float) -> Bool {
        simd_reduce_max(abs(point)) <= RoomLayout.halfSize - radius &&
            !barriers.contains { $0.contains(point, inset: radius) }
    }

    func destinations(layout: RoomLayout, home: CatSpot) -> [CatSpot] {
        var result: [CatSpot] = []
        func addFloor(_ point: Point) {
            guard clear(point, radius: 0.385), simd_distance(point, home.xz) > 0.55,
                  !result.contains(where: { simd_distance($0.xz, point) < 0.55 }) else { return }
            result.append(ground(point))
        }

        for rug in rugs { addFloor(rug.center) }
        for z: Float in [-1.52, 0, 1.52] {
            for x: Float in [-1.52, 0, 1.52] { addFloor([x, z]) }
        }

        for item in layout.items {
            let pose = layout.pose(of: item)
            let center = Point(pose.x, pose.z)
            let yaw = Float(pose.turns) * .pi / 2
            func local(_ x: Float, _ z: Float) -> Point {
                center + Pose.rotate(x, z, turns: pose.turns)
            }
            func perch(_ p: Point, _ y: Float, _ angle: Float, _ scale: Float, _ radius: Float) -> Bool {
                guard simd_reduce_max(abs(p)) <= RoomLayout.halfSize - radius,
                      simd_distance(home.xz, p) > 0.32 || abs(home.position.y - y) > 0.1,
                      !solids.contains(where: {
                          $0.top > y + 0.001 && $0.bottom < y + headroom * scale && $0.contains(p, inset: radius)
                      }) else { return false }
                result.append(CatSpot(position: [p.x, y, p.y], support: item.id, kind: item.kind,
                                      yaw: angle, scale: scale))
                return true
            }
            switch item.kind {
            case .window:
                guard let depth = shelves[item.id], depth >= 0.49 else { continue }
                let point = Self.sill(item, depth: depth) + (item.wall == .left ? Point(0.04, 0) : Point(0, 0.04))
                let left = item.wall == .left
                for d: Float in [-0.62, 0.62] {
                    let p = point + (left ? Point(0, d) : Point(d, 0))
                    _ = perch(p, item.sill, left ? -.pi / 2 : .pi, 0.76, 0.25)
                }
            case .chair:
                _ = perch(local(0, 0.09), 0.551 * item.kind.scale, yaw, 0.76, 0.205)
            case .desk:
                let deskHeight = item.kind.height
                for x: Float in [0, -0.65, 0.65, -0.32, 0.32] {
                    let p = local(x, 0.10)
                    if perch(p, deskHeight, yaw, 0.78, 0.26) { break }
                }
            case .bed:
                let mattress = layout.items.first { $0.parentID == item.id && $0.kind == .mattress }
                let quilt = mattress.flatMap { mattress in
                    layout.items.first { $0.parentID == mattress.id && $0.kind == .duvet }
                }
                let top = item.kind.height + (mattress?.kind.height ?? 0)
                let height = top + (quilt == nil ? 0 : 0.11 * ItemKind.duvet.scale)
                let sign: Float = (quilt?.turns == 2) != (mattress?.turns == 2) ? -1 : 1
                for z: Float in [0.36, 0, 0.55, -0.36] {
                    if quilt != nil && z < 0.1 { continue }
                    if perch(local(0, z * sign), height, 0.7, 0.95, 0.36) { break }
                }
            default:
                break
            }
        }
        return result
    }

    func waypoints(for goals: [CatSpot]) -> [CatSpot] {
        var points: [CatSpot] = []
        func append(_ p: Point) {
            guard clear(p, radius: walkRadius),
                  !goals.contains(where: { simd_distance_squared($0.xz, p) < 0.0004 }),
                  !points.contains(where: { simd_distance_squared($0.xz, p) < 0.0004 }) else { return }
            points.append(ground(p))
        }
        for box in barriers {
            let diagonal = box.half + walkRadius + 0.015
            for x: Float in [-1, 1] {
                for z: Float in [-1, 1] { append(box.center + diagonal * Point(x, z)) }
            }
        }
        // Include room for the ascending half of the jump before the
        // leading paws reach the furniture edge.
        for spot in goals where !spot.floor {
            for i in 0..<8 {
                let angle = Float(i) * .pi / 4
                let axis = Point(cos(angle), sin(angle))
                for distance: Float in [1.0, 1.45] { append(spot.xz + axis * distance) }
            }
        }
        return points
    }

    func connection(_ a: CatSpot, _ b: CatSpot) -> Float? {
        let delta = b.xz - a.xz
        if a.floor && b.floor {
            let radius = Point(repeating: walkRadius)
            return barriers.contains { $0.crossing(a.xz, delta, radius: radius) != nil } ? nil : 0
        }

        let distance = simd_length(delta)
        let rise = b.position.y - a.position.y
        guard distance >= 0.28, distance <= 1.65, abs(rise) < 1.15 else { return nil }

        // The airborne body tucks in. A concave parabola has its minimum
        // at an endpoint of each overlap interval. Solve for enough lift to
        // clear both, then check the resulting apex against overhead ledges.
        let axis = abs(delta / distance)
        let radius = (axis * 0.33 + Point(axis.y, axis.x) * 0.19) * max(a.scale, b.scale)
        var arc = 0.12 + 0.10 * distance + 0.18 * abs(rise)
        var ceiling: [(range: ClosedRange<Float>, height: Float)] = []
        for box in solids {
            guard let interval = box.crossing(a.xz, delta, radius: radius) else { continue }
            let low = interval.lowerBound, high = interval.upperBound
            let y0 = a.position.y + rise * low, y1 = a.position.y + rise * high
            if box.bottom > max(y0, y1) + headroom {
                ceiling.append((interval, box.bottom))
                continue
            }
            for t in [low, high] {
                let gap = box.top - (a.position.y + rise * t)
                guard gap > 0.001 else { continue }
                let lift = 4 * t * (1 - t)
                if lift < 0.001 { return nil }
                arc = max(arc, (gap + 0.025) / lift)
            }
        }
        guard arc <= 0.70 else { return nil }
        let apex = 0.5 + rise / (8 * arc)
        func height(_ t: Float) -> Float { a.position.y + rise * t + 4 * arc * t * (1 - t) + headroom }
        guard height(apex) < RoomLayout.wallHeight else { return nil }
        for (interval, bottom) in ceiling {
            if height(max(interval.lowerBound, min(interval.upperBound, apex))) > bottom { return nil }
        }
        return arc
    }
}
