import AppKit

// Draw the branch mark at each target pixel size to keep small icons crisp.
func drawMark(_ canvas: CGContext) {
    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tile = CGPath(roundedRect: rect, cornerWidth: 190, cornerHeight: 190, transform: nil)
    canvas.saveGState()
    canvas.setShadow(offset: CGSize(width: 0, height: -14), blur: 27,
                     color: NSColor.black.withAlphaComponent(0.27).cgColor)
    canvas.addPath(tile)
    canvas.fillPath()
    canvas.restoreGState()
    canvas.addPath(tile)
    canvas.clip()
    let colors = [
        NSColor(srgbRed: 0.50, green: 0.58, blue: 1, alpha: 1).cgColor,
        NSColor(srgbRed: 0.32, green: 0.25, blue: 0.94, alpha: 1).cgColor,
        NSColor(srgbRed: 0.19, green: 0.10, blue: 0.62, alpha: 1).cgColor
    ]
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: colors as CFArray, locations: [0, 0.54, 1])!
    canvas.drawLinearGradient(gradient, start: CGPoint(x: 240, y: 924),
                              end: CGPoint(x: 785, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    canvas.setStrokeColor(NSColor.white.withAlphaComponent(0.28).cgColor)
    canvas.addPath(tile)
    canvas.setLineWidth(14)
    canvas.strokePath()
    canvas.setLineWidth(54)
    canvas.setStrokeColor(NSColor.white.cgColor)
    canvas.move(to: CGPoint(x: 348, y: 350))
    canvas.addLine(to: CGPoint(x: 348, y: 664))
    canvas.move(to: CGPoint(x: 348, y: 350))
    canvas.addCurve(to: CGPoint(x: 678, y: 660), control1: CGPoint(x: 348, y: 580),
                    control2: CGPoint(x: 678, y: 438))
    canvas.strokePath()
    let mint = NSColor(srgbRed: 0.40, green: 1, blue: 0.83, alpha: 1).cgColor
    for (x, y, fill) in [(348, 318, NSColor.white.cgColor), (348, 704, NSColor.white.cgColor), (678, 704, mint)] {
        let dot = CGRect(x: x - 97, y: y - 97, width: 194, height: 194)
        canvas.setFillColor(fill)
        canvas.fillEllipse(in: dot)
        canvas.setFillColor(colors[1])
        canvas.fillEllipse(in: dot.insetBy(dx: 55, dy: 55))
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
        let factor = CGFloat(pixels) / 1024
        context.scaleBy(x: factor, y: factor)
        drawMark(context)
        let filename = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try image.representation(using: .png, properties: [:])!.write(to: directory.appending(path: filename))
    }
}
