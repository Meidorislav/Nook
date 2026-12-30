import Foundation

enum CatAction: String, CaseIterable, Sendable {
    case idle, sleeping, walking, sitting, stretching, lookingOutside, grooming, jumping, playing, reactingToUser
}

enum CatCoat: String, Codable, CaseIterable, Sendable {
    case ginger, tuxedo, silver
}

struct CatFrame: Equatable, Sendable {
    var action: CatAction = .sleeping
    var elapsed: Float = 0
    var progress: Float = 0
    var time: Float = 0
    var stride: Float = 0
    /// Yaw and pitch in radians, relative to the cat's forward axis.
    var look: SIMD2<Float> = .zero
    var tint: SIMD3<Float> = .one
}
