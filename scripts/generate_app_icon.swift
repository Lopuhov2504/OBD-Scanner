import AppKit
import CoreGraphics

let size = 1024
let width = CGFloat(size)
let space = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                    bytesPerRow: size * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}
let center = CGPoint(x: 512, y: 505)
let bg = CGGradient(colorsSpace: space,
    colors: [color(0.26, 0.055, 0.025), color(0.055, 0.043, 0.047)] as CFArray,
    locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 800, y: 1024), end: CGPoint(x: 200, y: 110),
                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
let radius: CGFloat = 336
let start: CGFloat = 225 * .pi / 180
let finish: CGFloat = -45 * .pi / 180
let active: CGFloat = 44 * .pi / 180
func arc(_ end: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: true)
    return path
}
ctx.setLineCap(.round)
ctx.setLineWidth(69)
ctx.setStrokeColor(color(0.19, 0.15, 0.15))
ctx.addPath(arc(finish))
ctx.strokePath()
let activePath = arc(active)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 45, color: color(1, 0.17, 0.08, 0.8))
ctx.setStrokeColor(color(1, 0.22, 0.07))
ctx.addPath(activePath)
ctx.strokePath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(activePath)
ctx.replacePathWithStrokedPath()
ctx.clip()
let arcGradient = CGGradient(colorsSpace: space,
    colors: [color(1, 0.12, 0.22), color(1, 0.48, 0.12)] as CFArray,
    locations: [0, 1])!
ctx.drawLinearGradient(arcGradient, start: CGPoint(x: 170, y: 210),
    end: CGPoint(x: 820, y: 860), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
ctx.restoreGState()
// Rounded white A, matching the reference's gauge motif.
ctx.setStrokeColor(color(1, 1, 1))
ctx.setLineWidth(51)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.move(to: CGPoint(x: 379, y: 352))
ctx.addLine(to: CGPoint(x: 512, y: 705))
ctx.addLine(to: CGPoint(x: 645, y: 352))
ctx.strokePath()
ctx.move(to: CGPoint(x: 429, y: 458))
ctx.addLine(to: CGPoint(x: 595, y: 458))
ctx.strokePath()
let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Assets.xcassets/AppIcon.appiconset/AppIcon.png"
try FileManager.default.createDirectory(at: URL(fileURLWithPath: output).deletingLastPathComponent(), withIntermediateDirectories: true)
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Generated 1024x1024 red-orange A app icon")
