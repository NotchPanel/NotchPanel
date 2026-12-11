import AppKit
import Foundation

let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)
image.lockFocus()

let background = NSBezierPath(roundedRect: NSRect(x: 48, y: 48, width: 928, height: 928), xRadius: 210, yRadius: 210)
NSColor.black.setFill()
background.fill()

NSColor.white.setFill()
NSColor.white.setStroke()

NSBezierPath(roundedRect: NSRect(x: 300, y: 392, width: 150, height: 240), xRadius: 28, yRadius: 28).fill()

let cone = NSBezierPath()
cone.move(to: NSPoint(x: 450, y: 452))
cone.line(to: NSPoint(x: 640, y: 300))
cone.line(to: NSPoint(x: 640, y: 724))
cone.line(to: NSPoint(x: 450, y: 572))
cone.close()
cone.fill()

let wave = NSBezierPath()
wave.appendArc(withCenter: NSPoint(x: 660, y: 512), radius: 130, startAngle: -42, endAngle: 42, clockwise: false)
wave.lineWidth = 34
wave.lineCapStyle = .round
wave.stroke()

let wave2 = NSBezierPath()
wave2.appendArc(withCenter: NSPoint(x: 660, y: 512), radius: 210, startAngle: -36, endAngle: 36, clockwise: false)
wave2.lineWidth = 34
wave2.lineCapStyle = .round
wave2.stroke()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:])
else {
    fputs("Could not draw the icon\n", stderr)
    exit(1)
}

let destination = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
do {
    try png.write(to: URL(fileURLWithPath: destination))
} catch {
    fputs("\(error)\n", stderr)
    exit(1)
}
