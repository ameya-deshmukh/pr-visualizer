import AppKit

func color(_ hex: Int, alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

extension CGContext {
    func gradient(_ colors: [CGColor]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
    }

    func paint(_ colors: [Int], from start: CGPoint, to end: CGPoint) {
        drawLinearGradient(gradient(colors.map { color($0) }), start: start, end: end,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func glow(_ rgb: Int, _ alpha: CGFloat, at point: CGPoint, radius: CGFloat) {
        let light = gradient([color(rgb, alpha: alpha), color(rgb, alpha: 0)])
        drawRadialGradient(light, startCenter: point, startRadius: 0, endCenter: point, endRadius: radius, options: [])
    }

    func rim(_ shape: CGPath, _ rgb: Int, _ alpha: CGFloat, _ width: CGFloat) {
        setStrokeColor(color(rgb, alpha: alpha))
        setLineWidth(width)
        addPath(shape)
        strokePath()
    }
}

// The two folds share a seam with the central ribbon. Rotate one fold to make the other.
let fold = CGMutablePath()
fold.move(to: .init(x: 309, y: 288))
fold.addCurve(to: .init(x: 445, y: 234), control1: .init(x: 341, y: 251), control2: .init(x: 380, y: 234))
fold.addLine(to: .init(x: 748, y: 234))
fold.addCurve(to: .init(x: 766, y: 271), control1: .init(x: 770, y: 234), control2: .init(x: 781, y: 254))
fold.addLine(to: .init(x: 696, y: 348))
fold.addCurve(to: .init(x: 651, y: 366), control1: .init(x: 685, y: 361), control2: .init(x: 672, y: 366))
fold.addLine(to: .init(x: 438, y: 366))
fold.addCurve(to: .init(x: 432, y: 415), control1: .init(x: 403, y: 366), control2: .init(x: 399, y: 403))
fold.addCurve(to: .init(x: 309, y: 288), control1: .init(x: 382, y: 394), control2: .init(x: 301, y: 359))
fold.closeSubpath()

let ribbon = CGMutablePath()
ribbon.move(to: .init(x: 309, y: 288))
ribbon.addCurve(to: .init(x: 264, y: 400), control1: .init(x: 280, y: 321), control2: .init(x: 264, y: 358))
ribbon.addCurve(to: .init(x: 381, y: 531), control1: .init(x: 264, y: 464), control2: .init(x: 303, y: 502))
ribbon.addLine(to: .init(x: 592, y: 609))
ribbon.addCurve(to: .init(x: 715, y: 736), control1: .init(x: 642, y: 630), control2: .init(x: 723, y: 665))
ribbon.addCurve(to: .init(x: 760, y: 624), control1: .init(x: 744, y: 703), control2: .init(x: 760, y: 666))
ribbon.addCurve(to: .init(x: 643, y: 493), control1: .init(x: 760, y: 560), control2: .init(x: 721, y: 522))
ribbon.addLine(to: .init(x: 432, y: 415))
ribbon.addCurve(to: .init(x: 309, y: 288), control1: .init(x: 382, y: 394), control2: .init(x: 301, y: 359))
ribbon.closeSubpath()

func drawMark(_ canvas: CGContext, pixels: Int, fold: CGPath, ribbon: CGPath) {
    let scale = CGFloat(pixels) / 1024
    let small = pixels < 64
    canvas.translateBy(x: 0, y: CGFloat(pixels))
    canvas.scaleBy(x: scale, y: -scale)
    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tile = CGPath(roundedRect: rect, cornerWidth: 193, cornerHeight: 193, transform: nil)
    canvas.saveGState()
    canvas.setShadow(offset: .init(width: 0, height: -13 * scale), blur: 24 * scale, color: color(0, alpha: 0.32))
    canvas.addPath(tile)
    canvas.fillPath()
    canvas.restoreGState()
    canvas.addPath(tile)
    canvas.clip()
    canvas.paint([0x155965, 0x072536, 0x041322], from: .init(x: 216, y: 100), to: .init(x: 757, y: 924))
    canvas.glow(0x37ffdc, 0.22, at: .init(x: 186, y: 120), radius: 506)
    canvas.glow(0x107c95, 0.38, at: .init(x: 880, y: 913), radius: 512)
    let flip = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 1024, ty: 1024)
    if small {
        canvas.translateBy(x: 512, y: 512)
        canvas.scaleBy(x: 1.12, y: 1.12)
        canvas.translateBy(x: -512, y: -512)
    } else {
        canvas.rim(tile, 0x8bf3fb, 0.10, 32)
        canvas.rim(tile, 0xf6ffff, 0.35, 9)
        canvas.saveGState()
        canvas.setShadow(offset: .init(width: 0, height: -19 * scale), blur: 34 * scale, color: color(0x000915, alpha: 0.52))
        canvas.addPath(fold)
        canvas.addPath(ribbon)
        canvas.concatenate(flip)
        canvas.addPath(fold)
        canvas.fillPath()
        canvas.restoreGState()
    }

    for top in [true, false] {
        canvas.saveGState()
        if !top { canvas.concatenate(flip) }
        canvas.addPath(fold)
        canvas.clip()
        let colors = top ? [0x025371, 0x08c9b7, 0x53f8d5, 0xc7fff1] : [0x153a77, 0x008bc7, 0x22daed, 0xb5fcff]
        canvas.paint(colors, from: .init(x: 327, y: 387), to: .init(x: 725, y: 208))
        if !small {
            canvas.glow(top ? 0x102756 : 0x051355, 0.68, at: .init(x: 362, y: 397), radius: 152)
            canvas.glow(0xf3ffff, 0.53, at: .init(x: 490, y: 195), radius: 206)
            canvas.rim(fold, 0xe9ffff, 0.17, 22)
            canvas.rim(fold, 0xffffff, 0.57, 7)
        }
        canvas.restoreGState()
    }

    canvas.addPath(ribbon)
    canvas.clip()
    canvas.paint([0xf4ffff, 0x90ffed, 0x16d1cf, 0x03858f], from: .init(x: 547, y: 448), to: .init(x: 480, y: 600))
    canvas.glow(0x2282e8, 0.7, at: .init(x: 715, y: 730), radius: 272)
    canvas.glow(0xcaffff, 0.8, at: .init(x: 789, y: 566), radius: 230)
    if !small {
        canvas.move(to: .init(x: 309, y: 288))
        canvas.addCurve(to: .init(x: 715, y: 736), control1: .init(x: 276, y: 516), control2: .init(x: 694, y: 429))
        canvas.addLine(to: .init(x: 816, y: 720))
        canvas.addLine(to: .init(x: 800, y: 205))
        canvas.setFillColor(color(0xe2feff, alpha: 0.23))
        canvas.fillPath()
        canvas.rim(ribbon, 0xf1fffe, 0.13, 22)
        canvas.rim(ribbon, 0xfcffff, 0.58, 7)
    }
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!.cgContext
        drawMark(context, pixels: pixels, fold: fold, ribbon: ribbon)
        let filename = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try image.representation(using: .png, properties: [:])!.write(to: directory.appending(path: filename))
    }
}
