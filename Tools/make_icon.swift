// Draws the FlashBack app icon. Run:  swift Tools/make_icon.swift <output.png>
import AppKit

let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
let g = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = g
let c = g.cgContext
let rgb = CGColorSpaceCreateDeviceRGB()

func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }
func grey(_ w: CGFloat, _ a: CGFloat = 1) -> CGColor { col(w, w, w, a) }
func linear(_ colors: [CGColor], _ locs: [CGFloat]? = nil, from: CGPoint, to: CGPoint) {
    let gr = CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: locs)!
    c.drawLinearGradient(gr, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
func radial(_ colors: [CGColor], _ locs: [CGFloat]? = nil, at p: CGPoint, r: CGFloat, focus: CGPoint? = nil) {
    let gr = CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: locs)!
    c.drawRadialGradient(gr, startCenter: focus ?? p, startRadius: 0, endCenter: p, endRadius: r,
                         options: [.drawsAfterEndLocation])
}
func clipped(_ path: CGPath, _ body: () -> Void) {
    c.saveGState(); c.addPath(path); c.clip(); body(); c.restoreGState()
}
func circle(_ p: CGPoint, _ r: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r), transform: nil) }
func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }

// ---- satin metal body
linear([col(0.97, 0.965, 0.95), col(0.86, 0.855, 0.84), col(0.80, 0.795, 0.78), col(0.86, 0.855, 0.84), col(0.66, 0.655, 0.64)],
       [0, 0.3, 0.55, 0.75, 1], from: CGPoint(x: 0, y: S), to: CGPoint(x: 0, y: 0))
var seed: UInt64 = 11
func rnd() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((seed >> 33) % 10_000) / 10_000 }
for _ in 0..<9000 {
    let y = rnd() * S, x = rnd() * S, w = 120 + rnd() * 700
    c.setFillColor(grey(rnd() > 0.5 ? 1 : 0, 0.015 + rnd() * 0.045))
    c.fill(CGRect(x: x - w / 2, y: y, width: w, height: 1))
}
// soft band of light across the top
linear([grey(1, 0), grey(1, 0.35), grey(1, 0)], [0, 0.5, 1], from: CGPoint(x: 0, y: 1000), to: CGPoint(x: 0, y: 820))

// ---- black rubber base
let baseH: CGFloat = 150
clipped(CGPath(rect: CGRect(x: 0, y: 0, width: S, height: baseH), transform: nil)) {
    linear([grey(0.16), grey(0.05)], from: CGPoint(x: 0, y: baseH), to: .zero)
    var x: CGFloat = 0
    while x < S { c.setFillColor(grey(1, 0.035)); c.fill(CGRect(x: x, y: 0, width: 4, height: baseH)); x += 12 }
}
c.setFillColor(grey(0, 0.55)); c.fill(CGRect(x: 0, y: baseH, width: S, height: 5))
c.setFillColor(grey(1, 0.7)); c.fill(CGRect(x: 0, y: baseH + 5, width: S, height: 3))

// ---- flash window (top left)
let flash = CGRect(x: 96, y: 770, width: 270, height: 150)
c.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: grey(0, 0.4))
c.addPath(rounded(flash, 30)); c.setFillColor(grey(0.5)); c.fillPath()
c.setShadow(offset: .zero, blur: 0, color: nil)
clipped(rounded(flash, 30)) { linear([grey(1.0), grey(0.5), grey(0.9), grey(0.4)], from: CGPoint(x: flash.minX, y: flash.maxY), to: CGPoint(x: flash.maxX, y: flash.minY)) }
let flashIn = flash.insetBy(dx: 12, dy: 12)
clipped(rounded(flashIn, 20)) {
    linear([col(1, 1, 1), col(1, 0.98, 0.88), col(0.86, 0.84, 0.74)], from: CGPoint(x: 0, y: flashIn.maxY), to: CGPoint(x: 0, y: flashIn.minY))
    var x = flashIn.minX
    while x < flashIn.maxX { c.setFillColor(grey(0, 0.08)); c.fill(CGRect(x: x, y: flashIn.minY, width: 3, height: flashIn.height)); x += 14 }
    radial([grey(1, 0.95), grey(1, 0)], at: CGPoint(x: flashIn.midX, y: flashIn.midY), r: 110)
}

// ---- viewfinder window (top right) and status lamp
let finder = CGRect(x: 730, y: 790, width: 190, height: 116)
clipped(rounded(finder, 26)) { linear([grey(1.0), grey(0.5), grey(0.9), grey(0.4)], from: CGPoint(x: finder.minX, y: finder.maxY), to: CGPoint(x: finder.maxX, y: finder.minY)) }
let finderIn = finder.insetBy(dx: 11, dy: 11)
clipped(rounded(finderIn, 17)) {
    linear([col(0.05, 0.05, 0.10), col(0.02, 0.02, 0.03)], from: CGPoint(x: 0, y: finderIn.maxY), to: CGPoint(x: 0, y: finderIn.minY))
    linear([col(0.5, 0.6, 1, 0.45), col(0.5, 0.6, 1, 0)], from: CGPoint(x: finderIn.minX, y: finderIn.maxY), to: CGPoint(x: finderIn.midX, y: finderIn.minY))
}
let lamp = CGPoint(x: 648, y: 848)
c.setShadow(offset: .zero, blur: 26, color: col(0.2, 1, 0.4, 0.9))
c.addPath(circle(lamp, 17)); c.setFillColor(col(0.2, 0.95, 0.4)); c.fillPath()
c.setShadow(offset: .zero, blur: 0, color: nil)
clipped(circle(lamp, 17)) { radial([grey(1, 0.95), col(0.2, 0.95, 0.4, 0)], at: lamp, r: 17, focus: CGPoint(x: lamp.x - 5, y: lamp.y + 6)) }
c.addPath(circle(lamp, 18)); c.setStrokeColor(grey(0, 0.5)); c.setLineWidth(3); c.strokePath()

// ---- lens
let L = CGPoint(x: 512, y: 440)
c.setShadow(offset: CGSize(width: 0, height: -18), blur: 40, color: grey(0, 0.55))
c.addPath(circle(L, 306)); c.setFillColor(grey(0.5)); c.fillPath()
c.setShadow(offset: .zero, blur: 0, color: nil)
clipped(circle(L, 306)) { linear([grey(1.0), grey(0.55), grey(0.93), grey(0.42), grey(0.85)], from: CGPoint(x: L.x - 300, y: L.y + 300), to: CGPoint(x: L.x + 300, y: L.y - 300)) }
clipped(circle(L, 276)) { linear([grey(0.62), grey(0.95), grey(0.5)], from: CGPoint(x: L.x + 280, y: L.y + 280), to: CGPoint(x: L.x - 280, y: L.y - 280)) }
clipped(circle(L, 262)) { radial([grey(0.20), grey(0.06)], at: L, r: 262) }
// grip ribs on the barrel
c.saveGState(); c.translateBy(x: L.x, y: L.y)
for i in 0..<90 {
    c.rotate(by: .pi * 2 / 90)
    c.setFillColor(grey(1, i % 2 == 0 ? 0.16 : 0.05)); c.fill(CGRect(x: -3, y: 222, width: 6, height: 34))
}
c.restoreGState()
clipped(circle(L, 214)) { linear([grey(0.95), grey(0.45), grey(0.9), grey(0.4)], from: CGPoint(x: L.x - 210, y: L.y + 210), to: CGPoint(x: L.x + 210, y: L.y - 210)) }
clipped(circle(L, 204)) { radial([grey(0.10), grey(0.0)], at: L, r: 204) }
// glass
let glass = circle(L, 176)
clipped(glass) {
    radial([col(0.42, 0.30, 0.85), col(0.14, 0.14, 0.50), col(0.03, 0.03, 0.12), col(0, 0, 0.02)], [0, 0.45, 0.82, 1],
           at: L, r: 176, focus: CGPoint(x: L.x - 30, y: L.y + 40))
    // coating reflections: a warm one and a cool one
    radial([col(1.0, 0.55, 0.15, 0.55), col(1.0, 0.55, 0.15, 0)], at: CGPoint(x: L.x + 70, y: L.y - 80), r: 110)
    radial([col(0.2, 0.9, 0.9, 0.35), col(0.2, 0.9, 0.9, 0)], at: CGPoint(x: L.x - 95, y: L.y - 40), r: 90)
}
clipped(circle(L, 78)) { radial([col(0.30, 0.18, 0.60), col(0.05, 0.03, 0.16), col(0, 0, 0)], [0, 0.6, 1], at: L, r: 78, focus: CGPoint(x: L.x - 16, y: L.y + 20)) }
c.addPath(circle(L, 78)); c.setStrokeColor(grey(1, 0.12)); c.setLineWidth(3); c.strokePath()
// window highlight on the glass
clipped(glass) {
    c.saveGState()
    c.translateBy(x: L.x - 62, y: L.y + 78); c.rotate(by: 0.6)
    let hl = CGPath(ellipseIn: CGRect(x: -74, y: -34, width: 148, height: 68), transform: nil)
    c.addPath(hl); c.clip()
    linear([grey(1, 0.85), grey(1, 0.08)], from: CGPoint(x: 0, y: 34), to: CGPoint(x: 0, y: -34))
    c.restoreGState()
    c.addPath(circle(CGPoint(x: L.x + 84, y: L.y - 92), 16)); c.setFillColor(grey(1, 0.35)); c.fillPath()
}
c.addPath(circle(L, 176)); c.setStrokeColor(grey(0, 0.9)); c.setLineWidth(5); c.strokePath()

// ---- orange date stamp, the app's signature
let stamp = NSAttributedString(string: "'04 08 21", attributes: [
    .font: NSFont(name: "Courier-Bold", size: 78) ?? NSFont.monospacedSystemFont(ofSize: 78, weight: .bold),
    .foregroundColor: NSColor(red: 1.0, green: 0.58, blue: 0.12, alpha: 1),
    .kern: 2,
])
c.setShadow(offset: .zero, blur: 16, color: col(1.0, 0.5, 0.05, 0.9))
stamp.draw(at: CGPoint(x: S - stamp.size().width - 70, y: 34))
c.setShadow(offset: .zero, blur: 0, color: nil)

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
