import Foundation
import simd

/// Durable preferences. Temporary power and Focus responses live in RoomSwitches.
struct DisplayOptions: Codable, Equatable, Sendable {
    var theme: RoomTheme = .classic
    var pcLight: PCLight = .cyan
    var shadows = true
    var effects = true
}

enum RoomTheme: String, CaseIterable, Codable, Sendable {
    case classic, coastal, sakura

    typealias RGB = SIMD3<Float>

    var floor: RGB {
        switch self {
        case .classic: [177, 86, 33]
        case .coastal: [195, 141, 88]
        case .sakura: [144, 71, 58]
        }
    }

    func plaster(_ wall: Wall) -> RGB {
        switch self {
        case .classic: wall == .left ? [164, 100, 67] : [187, 120, 74]
        case .coastal: wall == .left ? [71, 148, 161] : [150, 191, 181]
        case .sakura: wall == .left ? [173, 95, 119] : [220, 147, 147]
        }
    }

    func trim(_ color: RGB) -> RGB {
        switch self {
        case .classic: color
        case .coastal: color * [1.01, 1.23, 1.37] + [0, 0, 24]
        case .sakura: color * [0.85, 0.72, 0.97] + [0, 2, 31]
        }
    }

    var rug: (border: RGB, field: RGB) {
        switch self {
        case .classic: ([184, 48, 36], [241, 184, 121])
        case .coastal: ([22, 107, 136], [239, 213, 158])
        case .sakura: ([150, 43, 86], [241, 167, 162])
        }
    }

    var worktop: RGB {
        switch self {
        case .classic: [225, 119, 33]
        case .coastal: [232, 161, 83]
        case .sakura: [166, 84, 58]
        }
    }

    var quiltBounce: RGB {
        switch self {
        case .classic: [0.04, 0.36, 0.11]
        case .coastal: [0.33, 0.25, 0.09]
        case .sakura: [0.36, 0.17, 0.16]
        }
    }

    /// Re-dye the fabric before baking. Preserve seams, facet shading and
    /// light direction without caching a duplicate mesh for each theme.
    func material(_ base: RGB, kind: ItemKind) -> RGB {
        guard self != .classic else { return base }
        switch kind {
        case .duvet:
            let dye: RGB = self == .coastal ? [255, 142, 65] : [164, 133, 239]
            let seam = max(0, base.x - 24) * 0.54
            return dye * (base.y / 205) + RGB(repeating: seam)
        case .chair where base.z > 170:
            let dye: RGB = self == .coastal ? [39, 142, 153] : [204, 76, 119]
            return base.x > 100 ? dye + [38, 42, 34] : dye
        case .desk, .nightstand, .bed:
            guard base.x > base.z else { return base }
            let tone: RGB = self == .coastal ? [1.01, 1.24, 1.45] : [0.76, 0.64, 0.90]
            return base * tone + (self == .coastal ? [0, 3, 25] : [2, 1, 21])
        default: return base
        }
    }
}

enum PCLight: String, CaseIterable, Codable, Sendable {
    case cyan, amber, violet, mint, off

    typealias RGB = SIMD3<Float>

    var spill: RGB {
        switch self {
        case .cyan: [0, 72, 81]
        case .amber: [110, 50, 2]
        case .violet: [74, 21, 132]
        case .mint: [5, 97, 49]
        case .off: .zero
        }
    }

    func tint(_ base: RGB) -> RGB {
        // Original rings are cyan. Carry the original brightness gradient
        // onto each channel, including the hub and edges of the blades.
        switch self {
        case .cyan: base
        case .amber: [base.z * 1.09, base.y * 0.70, base.x * 0.75]
        case .violet: [base.z * 0.82, base.x * 1.27, base.y * 1.11]
        case .mint: [base.x, base.y * 1.13, base.z * 0.69]
        case .off: RGB(0.82, 0.89, 1.18) * (base.z * 0.26)
        }
    }
}
