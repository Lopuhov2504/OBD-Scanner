import AppKit
import CoreGraphics

let size = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = context
context.imageInterpolation = .high
let rect = CGRect(x: 0, y: 0, width: size, height: size)
let bg = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: size, height: size), xRadius: 210, yRadius: 210)
NSGradient(colors: [NSColor(calibratedRed: 0.035, green: 0.07, blue: 0.14, alpha: 1), NSColor(calibratedRed: 0.02, green: 0.025, blue: 0.06, alpha: 1)])!.draw(in: bg, angle: -45)
let glow = NSBezierPath(ovalIn: NSRect(x: 110, y: 160, width: 800, height: 800))
NSGradient(colors: [NSColor(calibratedRed: 0.0, green: 0.62, blue: 0.95, alpha: 0.28), NSColor(calibratedRed: 0.0, green: 0.2, blue: 0.5, alpha: 0.0)])!.draw(in: glow, relativeCenterPosition: NSPoint(x: 0.5, y: 0.5))
let ring = NSBezierPath(ovalIn: NSRect(x: 112, y: 112, width: 800, height: 800))
ring.lineWidth = 18
NSColor(calibratedRed: 0.12, green: 0.68, blue: 0.96, alpha: 0.9).setStroke()
ring.stroke()
let inner = NSBezierPath(ovalIn: NSRect(x: 145, y: 145, width: 734, height: 734))
inner.lineWidth = 4
NSColor(calibratedRed: 0.35, green: 0.8, blue: 1, alpha: 0.35).setStroke()
inner.stroke()
// Stylized sports car silhouette
let car = NSBezierPath()
car.move(to: NSPoint(x: 220, y: 450))
car.curve(to: NSPoint(x: 335, y: 535), controlPoint1: NSPoint(x: 245, y: 460), controlPoint2: NSPoint(x: 280, y: 515))
car.curve(to: NSPoint(x: 470, y: 635), controlPoint1: NSPoint(x: 385, y: 560), controlPoint2: NSPoint(x: 415, y: 625))
car.curve(to: NSPoint(x: 655, y: 625), controlPoint1: NSPoint(x: 525, y: 640), controlPoint2: NSPoint(x: 590, y: 635))
car.curve(to: NSPoint(x: 790, y: 520), controlPoint1: NSPoint(x: 710, y: 615), controlPoint2: NSPoint(x: 755, y: 545))
car.line(to: NSPoint(x: 850, y: 485))
car.line(to: NSPoint(x: 835, y: 425))
car.curve(to: NSPoint(x: 735, y: 385), controlPoint1: NSPoint(x: 815, y: 405), controlPoint2: NSPoint(x: 775, y: 385))
car.line(to: NSPoint(x: 315, y: 385))
car.curve(to: NSPoint(x: 220, y: 450), controlPoint1: NSPoint(x: 265, y: 385), controlPoint2: NSPoint(x: 235, y: 415))
car.close()
car.lineWidth = 17
car.lineJoinStyle = .round
NSColor(calibratedRed: 0.28, green: 0.82, blue: 1, alpha: 1).setStroke()
car.stroke()
let roof = NSBezierPath()
roof.move(to: NSPoint(x: 365, y: 525))
roof.line(to: NSPoint(x: 465, y: 610))
roof.line(to: NSPoint(x: 640, y: 605))
roof.line(to: NSPoint(x: 720, y: 525))
roof.lineWidth = 12
roof.lineJoinStyle = .round
NSColor(calibratedRed: 0.75, green: 0.9, blue: 1, alpha: 0.95).setStroke()
roof.stroke()
for x in [355, 705] {
    let wheel = NSBezierPath(ovalIn: NSRect(x: x, y: 340, width: 112, height: 112))
    wheel.lineWidth = 18
    NSColor(calibratedRed: 0.75, green: 0.88, blue: 1, alpha: 1).setStroke()
    wheel.stroke()
    let hub = NSBezierPath(ovalIn: NSRect(x: x + 34, y: 374, width: 44, height: 44))
    NSColor(calibratedRed: 0.0, green: 0.72, blue: 1, alpha: 1).setFill()
    hub.fill()
}
// OBD connection / signal motif
let signal = NSBezierPath()
signal.move(to: NSPoint(x: 410, y: 260))
signal.curve(to: NSPoint(x: 614, y: 260), controlPoint1: NSPoint(x: 465, y: 180), controlPoint2: NSPoint(x: 559, y: 180))
signal.lineWidth = 13
NSColor(calibratedRed: 0.0, green: 0.78, blue: 1, alpha: 0.9).setStroke()
signal.stroke()
let dot = NSBezierPath(ovalIn: NSRect(x: 490, y: 220, width: 44, height: 44))
NSColor.white.setFill()
dot.fill()
context.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Assets.xcassets/AppIcon.appiconset/AppIcon.png"
let data = rep.representation(using: .png, properties: [:])!
try FileManager.default.createDirectory(at: URL(fileURLWithPath: output).deletingLastPathComponent(), withIntermediateDirectories: true)
try data.write(to: URL(fileURLWithPath: output))
print("Generated 1024x1024 OBD Scanner app icon at \(output)")
