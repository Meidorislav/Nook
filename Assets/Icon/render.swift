// Run from the repository root with "xcrun swift Assets/Icon/render.swift".
// All geometry is in a 1024 pt canvas. Re-render small sizes with fewer facets.
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
typealias Point = (CGFloat, CGFloat)

func color(_ hex: Int, alpha: CGFloat = 1) -> CGColor {
    let rgb = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255 }
    return CGColor(colorSpace: space, components: rgb + [alpha])!
}

func polygon(_ points: [Point]) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
    path.closeSubpath()
    return path
}

func render(_ pixels: Int) -> CGImage {
    let tiny = pixels <= 32
    let fine = pixels >= 128
    func surface(_ size: Int) -> CGContext {
        CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                  bytesPerRow: size * 4, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
    // Supersample small sizes to keep the roof and ear edges smooth.
    let extent = max(256, pixels)
    let scale = CGFloat(extent) / 1024
    let canvas = surface(extent)
    canvas.translateBy(x: 0, y: CGFloat(extent))
    canvas.scaleBy(x: scale, y: -scale)

    func fill(_ shape: CGPath, _ hex: Int, alpha: CGFloat = 1) {
        canvas.addPath(shape)
        canvas.setFillColor(color(hex, alpha: alpha))
        canvas.fillPath()
    }

    func facet(_ hex: Int, _ points: Point...) {
        fill(polygon(points), hex)
    }

    func gradient(_ shape: CGPath, _ colors: [Int], from a: Point, to b: Point) {
        canvas.saveGState()
        canvas.addPath(shape)
        canvas.clip()
        let ramp = CGGradient(colorsSpace: space, colors: colors.map { color($0) } as CFArray, locations: nil)!
        canvas.drawLinearGradient(ramp, start: CGPoint(x: a.0, y: a.1), end: CGPoint(x: b.0, y: b.1),
                                  options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        canvas.restoreGState()
    }

    func shadow(_ shape: CGPath, offset: CGFloat, blur: CGFloat, alpha: CGFloat) {
        canvas.saveGState()
        canvas.setShadow(offset: .init(width: 0, height: -offset * scale), blur: blur * scale,
                         color: color(0x191129, alpha: alpha))
        fill(shape, 0x251A40)
        canvas.restoreGState()
    }

    // Continuous corners, with an inset for the rim.
    func tile(_ inset: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let r = 92 + inset, start: CGFloat = 350
        path.move(to: CGPoint(x: start, y: r))
        for index in 0..<4 {
            let rotate = CGAffineTransform(translationX: 512, y: 512)
                .rotated(by: .pi / 2 * CGFloat(index)).translatedBy(x: -512, y: -512)
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y).applying(rotate) }
            let end = 1024 - r
            path.addLine(to: pt(1024 - start, r))
            path.addCurve(to: pt(end, start), control1: pt(end - 50, r), control2: pt(end, r + 50))
        }
        path.closeSubpath()
        return path
    }

    shadow(tile(0), offset: 19, blur: 30, alpha: 0.26)
    gradient(tile(0), [0xB6CEFF, 0x7373D8, 0x17134E], from: (512, 92), to: (512, 932))
    gradient(tile(5), [0x858DF8, 0x4C49B6, 0x252469], from: (405, 95), to: (605, 918))

    // Beveled wooden roof and sill.
    let house = polygon([(153, 430), (164, 408), (486, 173), (512, 164), (538, 173), (860, 408),
                         (871, 430), (865, 452), (842, 475), (823, 472), (823, 765), (808, 798),
                         (774, 814), (250, 814), (216, 798), (201, 765), (201, 472), (182, 475), (159, 452)])
    shadow(house, offset: 28, blur: 43, alpha: 0.63)
    gradient(house, [0xFFF9CD, 0xFFE599, 0xFFB559], from: (340, 220), to: (600, 805))
    facet(0xE98235, (201, 472), (271, 420), (271, 753), (232, 763), (201, 765))
    facet(0xFFA84B, (748, 421), (823, 472), (823, 765), (792, 763), (748, 753))
    facet(0xFFF0B7, (201, 765), (263, 714), (761, 714), (823, 765))
    if !tiny {
        facet(0xFFFDEF, (153, 430), (164, 408), (486, 173), (512, 164), (512, 182))
        facet(0xFFD476, (512, 164), (538, 173), (860, 408), (871, 430), (512, 182))
        facet(0xC4522C, (201, 472), (271, 420), (271, 467), (201, 510))
        facet(0xF18A38, (748, 421), (823, 472), (823, 507), (748, 463))
        facet(0xC5612A, (216, 798), (808, 798), (774, 814), (250, 814))
    }

    // A window onto the morning skyline.
    canvas.saveGState()
    let opening = polygon([(260, 429), (512, 245), (764, 429), (764, 659), (260, 659)])
    canvas.addPath(opening)
    canvas.clip()
    gradient(opening, [0x3261DF, 0x6CBFFF, 0xBBEEFF], from: (490, 260), to: (512, 545))
    if !tiny {
        facet(0xFFFEEC, (292, 393), (375, 370), (390, 350), (420, 341), (444, 352), (460, 374),
              (510, 386), (466, 390), (336, 396))
        facet(0xDCF5FF, (519, 426), (556, 421), (567, 406), (584, 400), (611, 412), (619, 423),
              (698, 429), (612, 431))
        if fine {
            facet(0x5782DC, (262, 628), (262, 429), (313, 429), (313, 463), (359, 463), (359, 452),
                  (420, 452), (420, 415), (445, 415), (445, 461), (470, 461), (470, 445), (528, 445),
                  (528, 494), (720, 494), (720, 446), (758, 446), (758, 429), (764, 429), (764, 644))
            facet(0x4156B5, (313, 553), (313, 467), (365, 467), (365, 439), (402, 439), (402, 555))
        }
        facet(0xFFEDB9, (500, 247), (524, 247), (524, 483), (500, 483))
        facet(0xE69647, (514, 247), (524, 247), (524, 483), (514, 483))
        facet(0xF65732, (638, 362), (647, 362), (652, 397), (683, 501), (601, 501), (633, 397))
        facet(0xFFF4BB, (630, 381), (654, 381), (654, 395), (630, 395))
        facet(0xFFF4BB, (624, 426), (660, 426), (666, 442), (618, 442))
        facet(0xF34B31, (618, 409), (666, 409), (666, 421), (618, 421))
    }
    canvas.restoreGState()

    // Warm bounce light on the ledge, under the sleeping tabby.
    facet(0xE2A04C, (260, 662), (760, 662), (755, 711), (268, 711))
    facet(0xFFF7D6, (258, 707), (270, 669), (336, 661), (369, 679), (350, 720), (271, 720))
    let body = polygon([(395, 600), (459, 493), (546, 438), (633, 449), (720, 491),
                        (765, 557), (778, 636), (742, 688), (667, 720), (366, 719)])
    shadow(body, offset: 13, blur: 21, alpha: 0.48)
    gradient(body, [0xFFDEA0, 0xFF9438, 0xC14224], from: (550, 439), to: (675, 709))
    facet(0xFFB337, (459, 493), (546, 438), (614, 534))
    facet(0xFF8829, (459, 493), (614, 534), (479, 622))
    facet(0xFF9C24, (614, 534), (720, 491), (765, 557), (687, 612))
    facet(0xE56020, (614, 534), (687, 612), (479, 622))
    facet(0xC84320, (479, 622), (687, 612), (582, 718), (446, 718))
    if !tiny {
        facet(0xD94B1A, (531, 448), (559, 439), (578, 493), (552, 474))
        facet(0xD54E19, (604, 446), (643, 454), (636, 483), (621, 512))
        facet(0xC94721, (693, 478), (720, 491), (677, 533), (683, 508))
    }

    // Tail curls forward in the sunlight.
    let tail = polygon([(761, 551), (799, 619), (794, 683), (748, 739), (671, 768),
                        (572, 769), (529, 746), (518, 716), (542, 691), (659, 675), (725, 641)])
    shadow(tail, offset: 8, blur: 13, alpha: 0.31)
    gradient(tail, [0xFFCC58, 0xF67521, 0xA73726], from: (639, 671), to: (673, 772))
    facet(0xFF991E, (761, 551), (799, 619), (740, 691), (725, 641))
    facet(0xE65C1A, (799, 619), (794, 683), (748, 739), (740, 691))
    facet(0xFFB72D, (725, 641), (740, 691), (655, 722), (659, 675))
    if !tiny {
        facet(0xC8461E, (671, 669), (696, 656), (698, 703), (682, 725))
        facet(0xC8461E, (607, 682), (627, 680), (636, 717), (619, 740))
    }
    facet(0xFFF3C5, (572, 769), (529, 746), (518, 716), (542, 691), (587, 685), (603, 726))
    facet(0xF7AB55, (572, 769), (529, 746), (518, 716), (566, 731), (603, 726))

    // Head, ears, white muzzle and paws.
    let head = polygon([(237, 587), (260, 533), (242, 415), (345, 479), (397, 470),
                        (432, 474), (530, 405), (515, 534), (532, 598), (503, 664),
                        (437, 701), (338, 712), (261, 675)])
    shadow(head, offset: 12, blur: 24, alpha: 0.52)
    gradient(head, [0xFFEB89, 0xFF9425, 0xE76416], from: (278, 455), to: (469, 685))
    facet(0xF86922, (242, 415), (345, 479), (260, 533))
    facet(0xCB401F, (266, 458), (320, 493), (275, 521))
    facet(0xFFD768, (432, 474), (530, 405), (515, 534))
    facet(0xCC371C, (506, 449), (496, 524), (451, 488))
    facet(0xF88023, (451, 488), (515, 534), (532, 598), (427, 632))
    facet(0xDA4819, (427, 632), (532, 598), (503, 664), (437, 701))
    facet(0xFFBD33, (260, 533), (345, 479), (355, 580), (237, 587))
    facet(0xFFF7D6, (237, 587), (304, 626), (360, 613), (398, 628), (477, 607), (503, 664), (437, 701), (338, 712), (261, 675))
    facet(0xFFC372, (261, 675), (338, 687), (436, 674), (503, 664), (437, 701), (338, 712))
    if !tiny {
        facet(0xE4501A, (325, 487), (345, 479), (360, 529))
        facet(0xD94713, (368, 475), (399, 470), (377, 538))
        facet(0xDF4A19, (419, 473), (442, 479), (406, 517))
    }
    if tiny {
        facet(0x301733, (249, 536), (300, 555), (342, 539), (333, 585), (291, 596), (256, 578))
        facet(0x301733, (389, 540), (438, 554), (486, 535), (477, 580), (433, 595), (393, 581))
    } else {
        facet(0x391731, (256, 554), (290, 571), (331, 562), (325, 582), (292, 591), (263, 578))
        facet(0x391731, (393, 561), (435, 570), (476, 550), (469, 575), (434, 590), (401, 582))
    }
    facet(0x562035, (341, 613), (380, 613), (359, 641))
    if fine {
        facet(0xFFF8D6, (289, 628), (195, 606), (292, 619))
        facet(0xFFF8D6, (289, 640), (195, 652), (292, 632))
        facet(0xFFF8D6, (444, 618), (554, 589), (443, 628))
        facet(0xFFF8D6, (447, 632), (561, 646), (446, 640))
        facet(0xB44320, (523, 567), (485, 581), (527, 587))
        facet(0xB44320, (518, 627), (495, 617), (526, 611))
    }
    facet(0xEB9A50, (366, 701), (410, 661), (467, 653), (501, 697), (402, 717))
    facet(0xFFFBDF, (392, 689), (420, 655), (468, 651), (505, 662), (523, 687), (513, 716), (403, 717))
    facet(0xF5A752, (403, 717), (464, 698), (523, 687), (513, 716))
    let image = canvas.makeImage()!
    if extent == pixels { return image }
    let output = surface(pixels)
    output.interpolationQuality = .high
    output.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    return output.makeImage()!
}

let files = FileManager.default
let directory = URL(fileURLWithPath: ".build/icon/Nook.iconset", isDirectory: true)
try files.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for multiplier in [1, 2] {
        let image = render(size * multiplier)
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
        let name = "icon_\(size)x\(size)" + (multiplier == 2 ? "@2x" : "") + ".png"
        try png.write(to: directory.appendingPathComponent(name))
    }
}

let pack = Process()
pack.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
pack.arguments = ["-c", "icns", directory.path, "-o", "Nook/Resources/Nook.icns"]
try pack.run()
pack.waitUntilExit()
exit(pack.terminationStatus)
