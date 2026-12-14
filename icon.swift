// Draws the app icon: a blue rounded square with a white "M" and an orange down arrow.
// Usage: swift icon.swift out.png
import AppKit

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Apple's icon grid: an 824pt rounded square centred on a 1024 canvas.
let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = .black.withAlphaComponent(0.3)
shadow.shadowBlurRadius = 20
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
NSColor.black.setFill()
tile.fill()
NSGraphicsContext.restoreGraphicsState()
NSGradient(starting: NSColor(srgbRed: 0.29, green: 0.47, blue: 1.0, alpha: 1),
           ending: NSColor(srgbRed: 0.12, green: 0.16, blue: 0.42, alpha: 1))!.draw(in: tile, angle: -90)

let base = NSFont.systemFont(ofSize: 430, weight: .heavy)
let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded)!, size: 430)!
let m = NSAttributedString(string: "M", attributes: [.font: font, .foregroundColor: NSColor.white])
let mSize = m.size()

let arrowW: CGFloat = 190, shaftW: CGFloat = 76, headH: CGFloat = 140, arrowH: CGFloat = 320, gap: CGFloat = 36
let left = (1024 - mSize.width - gap - arrowW) / 2
let baseline: CGFloat = 512 - font.capHeight / 2
m.draw(at: NSPoint(x: left, y: baseline + font.descender))

let ax = left + mSize.width + gap, ay = baseline
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: ax + (arrowW - shaftW) / 2, y: ay + arrowH))
arrow.line(to: NSPoint(x: ax + (arrowW + shaftW) / 2, y: ay + arrowH))
arrow.line(to: NSPoint(x: ax + (arrowW + shaftW) / 2, y: ay + headH))
arrow.line(to: NSPoint(x: ax + arrowW, y: ay + headH))
arrow.line(to: NSPoint(x: ax + arrowW / 2, y: ay))
arrow.line(to: NSPoint(x: ax, y: ay + headH))
arrow.line(to: NSPoint(x: ax + (arrowW - shaftW) / 2, y: ay + headH))
arrow.close()
arrow.lineJoinStyle = .round
arrow.lineWidth = 24
NSColor(srgbRed: 1.0, green: 0.65, blue: 0.34, alpha: 1).set()
arrow.fill()
arrow.stroke()

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
