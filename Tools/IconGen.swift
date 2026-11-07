import AppKit

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()

let inset: CGFloat = 46
let rect = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let rounded = NSBezierPath(roundedRect: rect, xRadius: 228, yRadius: 228)

let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
shadow.shadowOffset = NSSize(width: 0, height: -24)
shadow.shadowBlurRadius = 60
shadow.set()

let gradient = NSGradient(
    colors: [
        NSColor(hex: 0x7C5CFC),
        NSColor(hex: 0xFF5FA2),
        NSColor(hex: 0x38C6F4)
    ],
    atLocations: [0.0, 0.56, 1.0],
    colorSpace: .sRGB
)!
gradient.draw(in: rounded, angle: -42)

NSGraphicsContext.current?.saveGraphicsState()
rounded.addClip()
let highlight = NSGradient(colors: [
    NSColor.white.withAlphaComponent(0.24),
    NSColor.white.withAlphaComponent(0.0)
])!
highlight.draw(in: NSRect(x: inset, y: size * 0.50, width: size - inset * 2, height: size * 0.50), angle: 90)
NSGraphicsContext.current?.restoreGraphicsState()

let ringShadow = NSShadow()
ringShadow.shadowColor = NSColor.black.withAlphaComponent(0.20)
ringShadow.shadowOffset = NSSize(width: 0, height: -10)
ringShadow.shadowBlurRadius = 24
ringShadow.set()

let center = NSPoint(x: size / 2, y: size / 2)
let ring = NSBezierPath()
ring.appendArc(withCenter: center, radius: 258, startAngle: -38, endAngle: 298, clockwise: false)
ring.lineWidth = 62
ring.lineCapStyle = .round
NSColor.white.withAlphaComponent(0.96).setStroke()
ring.stroke()

let sparkle = NSBezierPath()
let c = NSPoint(x: size * 0.705, y: size * 0.715)
let outer: CGFloat = 105
let inner: CGFloat = 28
for i in 0..<8 {
    let angle = CGFloat(i) * .pi / 4
    let radius = i % 2 == 0 ? outer : inner
    let point = NSPoint(x: c.x + cos(angle) * radius, y: c.y + sin(angle) * radius)
    if i == 0 { sparkle.move(to: point) } else { sparkle.line(to: point) }
}
sparkle.close()
NSColor.white.setFill()
sparkle.fill()

let dot = NSBezierPath(ovalIn: NSRect(x: size * 0.275, y: size * 0.275, width: 46, height: 46))
NSColor.white.withAlphaComponent(0.78).setFill()
dot.fill()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write(Data("Icon generation failed\n".utf8))
    exit(1)
}

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
do {
    try png.write(to: URL(fileURLWithPath: output))
    print("Icona generata: \(output)")
} catch {
    FileHandle.standardError.write(Data("Scrittura icona fallita: \(error)\n".utf8))
    exit(1)
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}
