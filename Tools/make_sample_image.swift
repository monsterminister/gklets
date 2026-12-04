// Draws the sample picture for the "picture" example Gklet: mountains at dusk with
// stars, a crescent moon and a lake. Original artwork, MIT licensed like the rest of Gklets.
// Usage: swift Tools/make_sample_image.swift Defaults/images/mountains.jpg
import AppKit

let W: CGFloat = 1200, H: CGFloat = 800
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "mountains.jpg"
func c(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let horizon: CGFloat = 300

// sky: deep blue at the top, warm glow at the horizon
NSGradient(colors: [c(0x0B1030), c(0x2B2370), c(0x8A3E8C), c(0xF08A5D), c(0xFFC07A)],
           atLocations: [0, 0.35, 0.62, 0.85, 1], colorSpace: .sRGB)!
    .draw(in: NSRect(x: 0, y: horizon, width: W, height: H - horizon), angle: -90)

// stars, denser and brighter towards the top
srand48(42)
for _ in 0..<260 {
    let y = horizon + 180 + pow(drand48(), 0.6) * (H - horizon - 180)
    let r = 0.6 + drand48() * 1.8
    c(0xFFFFFF, CGFloat(0.25 + drand48() * 0.6) * (y - horizon) / (H - horizon)).setFill()
    NSBezierPath(ovalIn: NSRect(x: drand48() * W, y: y, width: r, height: r)).fill()
}

// crescent moon with a soft glow
let moon = NSPoint(x: 900, y: 650)
NSGradient(colors: [c(0xFFF4D6, 0.35), c(0xFFF4D6, 0)])!
    .draw(fromCenter: moon, radius: 0, toCenter: moon, radius: 120, options: [])
// crescent = moon disc clipped to everything outside a second, offset disc
NSGraphicsContext.saveGraphicsState()
let outside = NSBezierPath(rect: NSRect(x: 0, y: 0, width: W, height: H))
outside.append(NSBezierPath(ovalIn: NSRect(x: moon.x - 20, y: moon.y - 28, width: 76, height: 76)))
outside.windingRule = .evenOdd
outside.addClip()
c(0xFFF6DD).setFill()
NSBezierPath(ovalIn: NSRect(x: moon.x - 38, y: moon.y - 38, width: 76, height: 76)).fill()
NSGraphicsContext.restoreGraphicsState()

// mountain ranges, far (light) to near (dark)
func ridge(base: CGFloat, height: CGFloat, seed: Int, color: NSColor, roughness: Double) -> NSBezierPath {
    srand48(seed)
    let p = NSBezierPath()
    p.move(to: NSPoint(x: 0, y: horizon))
    var y = base + CGFloat(drand48()) * height
    var x: CGFloat = 0
    p.line(to: NSPoint(x: 0, y: y))
    while x < W {
        x += CGFloat(20 + drand48() * 50)
        y = min(max(y + CGFloat((drand48() - 0.5) * roughness), base), base + height)
        p.line(to: NSPoint(x: x, y: y))
    }
    p.line(to: NSPoint(x: W, y: horizon))
    p.close()
    color.setFill()
    p.fill()
    return p
}
_ = ridge(base: horizon + 60, height: 150, seed: 7, color: c(0x6B4A8E, 0.85), roughness: 90)
_ = ridge(base: horizon + 30, height: 120, seed: 11, color: c(0x3F2F6B), roughness: 110)
_ = ridge(base: horizon + 5, height: 80, seed: 19, color: c(0x1E1A3D), roughness: 70)

// lake: mirrored sky colors, darker, with a few shimmering lines
NSGradient(colors: [c(0xC9785F), c(0x5A3270), c(0x15122E)], atLocations: [0, 0.4, 1], colorSpace: .sRGB)!
    .draw(in: NSRect(x: 0, y: 0, width: W, height: horizon), angle: -90)
srand48(3)
for i in 0..<40 {
    let y = horizon - 8 - CGFloat(i) * 7 - CGFloat(drand48() * 4)
    let w = CGFloat(40 + drand48() * 160)
    c(0xFFE0B0, CGFloat(0.35 - Double(i) * 0.008)).setFill()
    NSBezierPath(roundedRect: NSRect(x: moon.x - w / 2 + CGFloat((drand48() - 0.5) * 60), y: y, width: w, height: 1.6),
                 xRadius: 0.8, yRadius: 0.8).fill()
}

NSGraphicsContext.restoreGraphicsState()
let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.88])!
try! data.write(to: URL(fileURLWithPath: out))
print("written: \(out)")
