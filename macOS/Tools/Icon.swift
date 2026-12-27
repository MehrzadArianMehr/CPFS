// Original vector artwork for this port. No files from the Windows brand or assets directory.
import AppKit

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func icon(pixels: Int) -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: scale, y: -scale)
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
    }
    func fill(_ shape: CGPath, _ colors: [CGColor], shadow: CGFloat = 0, diagonal: Bool = false) {
        let b = shape.boundingBox
        if shadow > 0 {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -shadow * 0.6 * scale), blur: shadow * scale,
                          color: rgb(0x00193f, 0.35))
            ctx.addPath(shape)
            ctx.setFillColor(colors.last!)
            ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: diagonal ? b.minX : b.midX, y: b.minY),
                               end: CGPoint(x: diagonal ? b.maxX : b.midX, y: b.maxY), options: [])
        ctx.restoreGState()
    }
    let tile = rect(98, 96, 828, 828, 190)
    fill(tile, [rgb(0x41e5da), rgb(0x1675ed), rgb(0x193994)], shadow: 22, diagonal: true)
    ctx.addPath(tile)
    ctx.setStrokeColor(rgb(0xffffff, 0.32))
    ctx.setLineWidth(4)
    ctx.strokePath()

    let back = CGMutablePath()
    back.move(to: CGPoint(x: 222, y: 334))
    back.addQuadCurve(to: CGPoint(x: 278, y: 278), control: CGPoint(x: 222, y: 278))
    back.addLine(to: CGPoint(x: 405, y: 278))
    back.addCurve(to: CGPoint(x: 512, y: 342), control1: CGPoint(x: 458, y: 278), control2: CGPoint(x: 449, y: 342))
    back.addLine(to: CGPoint(x: 748, y: 342))
    back.addQuadCurve(to: CGPoint(x: 802, y: 398), control: CGPoint(x: 802, y: 342))
    back.addLine(to: CGPoint(x: 802, y: 654))
    back.addLine(to: CGPoint(x: 222, y: 654))
    back.closeSubpath()
    fill(back, [rgb(0xaffff6), rgb(0x28c7c9), rgb(0x167acc)], shadow: 30)
    fill(rect(251, 375, 522, 248, 32), [rgb(0xebffff), rgb(0x60bdec)])
    fill(rect(209, 409, 606, 335, 65), [rgb(0xffffff), rgb(0xe4f6ff)], shadow: 26)

    func arrow(_ points: [(CGFloat, CGFloat)], color: UInt32) {
        ctx.setLineWidth(40)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        ctx.setStrokeColor(rgb(color))
        ctx.move(to: CGPoint(x: points[0].0, y: points[0].1))
        for p in points.dropFirst() { ctx.addLine(to: CGPoint(x: p.0, y: p.1)) }
        ctx.strokePath()
    }
    arrow([(376, 520), (643, 520)], color: 0x1166db)
    arrow([(588, 465), (643, 520), (588, 575)], color: 0x1166db)
    arrow([(648, 632), (381, 632)], color: 0x069f9e)
    arrow([(436, 577), (381, 632), (436, 687)], color: 0x069f9e)
    let bitmap = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return bitmap.representation(using: .png, properties: [:])!
}

let target = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        let file = target.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        try icon(pixels: size * scale).write(to: file)
    }
}
