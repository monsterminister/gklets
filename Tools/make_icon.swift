// Draws the Nurdlets app icon (1024×1024 PNG).
// Usage: swift Tools/make_icon.swift <output.png>
import AppKit

let S: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

func c(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// --- Base shape following the macOS icon grid: 824 px squircle with a 100 px margin
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let squircle = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

// drop shadow
ctx.saveGState()
let sh = NSShadow()
sh.shadowColor = c(0x000000, 0.35)
sh.shadowBlurRadius = 28
sh.shadowOffset = NSSize(width: 0, height: -12)
sh.set()
c(0x000000).setFill()
squircle.fill()
ctx.restoreGState()

// "wallpaper": night-sky gradient
ctx.saveGState()
squircle.addClip()
NSGradient(colors: [c(0x0B1026), c(0x23195C), c(0x6D28D9), c(0xF472B6)],
           atLocations: [0, 0.45, 0.8, 1], colorSpace: .sRGB)!
    .draw(in: body, angle: -65)
// soft glow at the bottom left
NSGradient(colors: [c(0x22D3EE, 0.45), c(0x22D3EE, 0)])!
    .draw(fromCenter: NSPoint(x: 230, y: 230), radius: 0,
          toCenter: NSPoint(x: 230, y: 230), radius: 420, options: [])
// a few stars
srand48(7)
for _ in 0..<40 {
    let x = 120 + drand48() * 784, y = 560 + drand48() * 340
    let r = 1.5 + drand48() * 3
    c(0xFFFFFF, 0.25 + drand48() * 0.5).setFill()
    NSBezierPath(ovalIn: NSRect(x: x, y: y, width: r, height: r)).fill()
}

// --- glass widget (like a Nurdlet on the desktop)
let card = NSRect(x: 190, y: 250, width: 644, height: 470)
let cardPath = NSBezierPath(roundedRect: card, xRadius: 56, yRadius: 56)
ctx.saveGState()
let csh = NSShadow()
csh.shadowColor = c(0x000000, 0.45)
csh.shadowBlurRadius = 40
csh.shadowOffset = NSSize(width: 0, height: -18)
csh.set()
c(0x0A0A14, 0.55).setFill()
cardPath.fill()
ctx.restoreGState()
// glossy top edge
ctx.saveGState()
cardPath.addClip()
NSGradient(colors: [c(0xFFFFFF, 0.16), c(0xFFFFFF, 0.0)])!
    .draw(in: NSRect(x: card.minX, y: card.maxY - 160, width: card.width, height: 160), angle: -90)
ctx.restoreGState()
c(0xFFFFFF, 0.22).setStroke()
cardPath.lineWidth = 3
cardPath.stroke()

// window buttons
for (i, col) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
    c(UInt32(col)).setFill()
    NSBezierPath(ovalIn: NSRect(x: card.minX + 44 + CGFloat(i) * 42, y: card.maxY - 66, width: 24, height: 24)).fill()
}

// prompt ">_"
let mint = c(0x5EF2B5)
let promptAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.monospacedSystemFont(ofSize: 210, weight: .bold),
    .foregroundColor: mint,
]
ctx.saveGState()
let glow = NSShadow()
glow.shadowColor = c(0x5EF2B5, 0.8)
glow.shadowBlurRadius = 30
glow.set()
(">_" as NSString).draw(at: NSPoint(x: card.minX + 50, y: card.minY + 170), withAttributes: promptAttrs)
ctx.restoreGState()

// mini bar chart on the right (CPU meter)
let bars: [CGFloat] = [0.35, 0.6, 0.45, 0.85, 0.55, 0.95]
let bw: CGFloat = 30, gap: CGFloat = 14, baseY = card.minY + 200, maxH: CGFloat = 200
let startX = card.maxX - 50 - CGFloat(bars.count) * (bw + gap) + gap
for (i, h) in bars.enumerated() {
    let r = NSRect(x: startX + CGFloat(i) * (bw + gap), y: baseY, width: bw, height: maxH * h)
    NSGradient(colors: [c(0x22D3EE), c(0xA78BFA)])!.draw(in: NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8), angle: 90)
}

// text lines at the bottom
for (i, w) in [CGFloat(470), 340].enumerated() {
    let r = NSRect(x: card.minX + 56, y: card.minY + 110 - CGFloat(i) * 46, width: w, height: 22)
    c(0xFFFFFF, i == 0 ? 0.55 : 0.3).setFill()
    NSBezierPath(roundedRect: r, xRadius: 11, yRadius: 11).fill()
}
ctx.restoreGState()

// subtle inner edge on the squircle
c(0xFFFFFF, 0.12).setStroke()
let inner = NSBezierPath(roundedRect: body.insetBy(dx: 2, dy: 2), xRadius: 183, yRadius: 183)
inner.lineWidth = 4
inner.stroke()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Icon geschrieben: \(out)")
