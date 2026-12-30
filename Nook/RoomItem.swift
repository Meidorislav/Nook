import Foundation

enum Wall: String, Codable, CaseIterable {
    case left, right
}

enum ItemKind: String, Codable, CaseIterable {
    case desk, chair, plant, bed, nightstand, rug, window

    case cat, poster, monitor, tower, deskLamp, keyboard, mouse, deskMat, mug
    case bedsideLamp, mattress, pillow, duvet, books, headphones, succulent, turntable

    var title: String {
        switch self {
        case .cat: "Cat"
        case .tower: "PC tower"
        case .deskLamp: "Desk lamp"
        case .deskMat: "Desk mat"
        case .bedsideLamp: "Bedside lamp"
        case .books: "Book"
        case .bed: "Bed frame"
        default: rawValue.capitalized
        }
    }

    var mounted: Bool { self == .window || self == .poster }
    var margin: Float { self == .window ? RoomLayout.trim : 0.02 }
    var floorItem: Bool {
        [.cat, .desk, .chair, .plant, .bed, .rug, .nightstand, .tower, .pillow, .books,
         .headphones, .succulent, .mug, .bedsideLamp, .turntable].contains(self)
    }

    func fits(on support: ItemKind) -> Bool {
        switch support {
        case .rug: self == .cat
        case .desk, .nightstand:
            [.monitor, .deskLamp, .deskMat, .keyboard, .mouse, .mug, .bedsideLamp,
             .books, .headphones, .succulent, .turntable].contains(self) || ((self == .tower || self == .cat) && support == .desk)
        case .deskMat: [.keyboard, .mouse, .mug, .books, .headphones, .succulent].contains(self)
        case .bed: self == .mattress
        case .mattress: self == .duvet || self == .pillow
        case .books: self == .books
        default: false
        }
    }

    private var size: (width: Float, depth: Float, height: Float) {
        switch self {
        case .cat:        (0.96, 0.70, 0.38)
        case .desk:       (1.72, 0.75, 0.77)
        case .chair:      (0.64, 0.64, 1.04)
        case .plant:      (0.52, 0.52, 1.43)
        case .bed:        (1.32, 2.04, 0.33)
        case .nightstand: (0.50, 0.50, 0.61)
        case .rug:        (1.70, 1.24, 0.02)
        case .window:     (2.50, 0.09, 1.48)
        case .poster:     (1.11, 0.018, 1.32)
        case .monitor:    (0.94, 0.18, 0.64)
        case .tower:      (0.32, 0.56, 0.60)
        case .deskLamp:   (0.34, 0.18, 0.60)
        case .keyboard:   (0.46, 0.16, 0.038)
        case .mouse:      (0.10, 0.14, 0.055)
        case .deskMat:    (0.81, 0.29, 0.008)
        case .mug:        (0.20, 0.14, 0.155)
        case .bedsideLamp: (0.286, 0.286, 0.45)
        case .mattress:   (1.15, 1.88, 0.20)
        case .pillow:     (0.92, 0.54, 0.25)
        case .duvet:      (1.32, 1.38, 0.17)
        case .books:      (0.30, 0.21, 0.045)
        case .headphones: (0.234, 0.18, 0.30)
        case .turntable:  (0.41, 0.33, 0.12)
        case .succulent:  (0.20, 0.20, 0.245)
        }
    }

    /// Uniform art direction scale shared by the mesh, lights and footprint.
    var scale: Float {
        switch self {
        case .desk, .monitor, .tower, .deskLamp, .keyboard, .mouse, .deskMat, .mug: 1.19
        case .chair: 1.13
        case .plant: 1.28
        case .bed, .mattress, .pillow, .duvet: 1.08
        case .nightstand, .bedsideLamp: 1.09
        case .rug: 1.15
        case .cat, .window, .poster, .books, .headphones, .succulent, .turntable: 1
        }
    }

    var width: Float { size.width * scale }
    var depth: Float { size.depth * scale }
    var height: Float { size.height * scale }

    init(from decoder: Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        guard let kind = Self(rawValue: name) else { throw LayoutError.missingItem(name) }
        self = kind
    }
}

struct RoomItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: ItemKind
    var x: Float = 0
    var z: Float = 0
    /// Quarter turns from +Z towards +X. Windows use wall coordinates instead.
    var turns = 0
    var wall: Wall = .left
    var offset: Float = 0.53
    var sill: Float = 0.90

    /// X, Z and quarter turns are relative to the parent when present.
    var parentID: UUID?
    var coat: CatCoat?
    var curtains: Bool?
    var stringLights: Bool?

    private var swapped: Bool { !kind.mounted && !turns.isMultiple(of: 2) }
    var width: Float { swapped ? kind.depth : kind.width }
    var depth: Float { swapped ? kind.width : kind.depth }
}

enum LayoutError: LocalizedError, Equatable {
    case unsupportedVersion(Int)
    case missingItem(String)
    case damagedFile
    case invalidItem
    case outsideFloor
    case outsideWall
    case windowOverlap
    case blockedFrame
    case overlap
    case noSpace
    case support
    case outsideSupport
    case mountedOverlap

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version): "Room version \(version) is unsupported. Saved file preserved."
        case .missingItem(let name): "Missing item “\(name)”. Saved file preserved."
        case .damagedFile: "Cannot read the saved room. Saved file preserved."
        case .invalidItem: "Invalid item or duplicate ID."
        case .outsideFloor: "Keep the whole item on the floor."
        case .outsideWall: "Keep the frame inside the wall."
        case .windowOverlap: "Leave space between windows."
        case .blockedFrame: "Leave space for the window frame."
        case .overlap: "Leave a gap between items."
        case .support: "Choose a suitable surface for this item."
        case .outsideSupport: "Keep the item inside its support."
        case .mountedOverlap: "Keep the poster clear of other wall items."
        case .noSpace: "Make more space before adding this item."
        }
    }
}
