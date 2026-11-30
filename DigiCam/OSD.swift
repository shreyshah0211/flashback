import CoreImage
import UIKit

/// Everything the camera prints on top of the picture on its LCD.
struct OSDState: Equatable {
    enum Mode { case off, boot, live, play }
    var mode: Mode = .off
    var info = true
    var look = ""
    var shotsLeft = 0
    var fileNo = 0
    var flash: FlashSetting = .auto
    var zoom: CGFloat = 1
    var showZoom = false
    var focusLocked = false
    var battery = 3
    var demo = false
    var message: String?
    var clock = ""
    var counter = ""
    var exported = false
}

/// Drawn at the LCD's own low resolution with no smoothing, so text and icons
/// come out as chunky pixels the way they do on a real camera screen.
enum OSD {
    static func render(_ s: OSDState, size: CGSize) -> CIImage? {
        guard size.width > 10, size.height > 10 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { r in
            let c = r.cgContext
            c.setAllowsAntialiasing(false)
            c.setShouldAntialias(false)
            c.setShouldSmoothFonts(false)
            let w = size.width, h = size.height
            let u = max(1, (h / 330).rounded())          // pixel unit
            let fs = 13 * h / 330                         // font size

            switch s.mode {
            case .off:
                break
            case .boot:
                c.setAllowsAntialiasing(true); c.setShouldAntialias(true)
                let logo = UIFont.italicSystemFont(ofSize: fs * 3.4).bold
                text("FlashBack", center: CGPoint(x: w / 2, y: h * 0.44), font: logo, color: .white, shadow: false)
                text("2.0 MEGA PIXELS", center: CGPoint(x: w / 2, y: h * 0.62), font: mono(fs * 0.9),
                     color: UIColor(white: 0.75, alpha: 1), shadow: false)
            case .play:
                guard s.info else { break }
                // play badge
                let badge = CGRect(x: 8 * u, y: 8 * u, width: 20 * u, height: 14 * u)
                c.setStrokeColor(UIColor.white.cgColor); c.setLineWidth(u)
                c.stroke(badge)
                c.setFillColor(UIColor.white.cgColor)
                c.move(to: CGPoint(x: badge.minX + 7 * u, y: badge.minY + 3 * u))
                c.addLine(to: CGPoint(x: badge.minX + 14 * u, y: badge.midY))
                c.addLine(to: CGPoint(x: badge.minX + 7 * u, y: badge.maxY - 3 * u))
                c.fillPath()
                text(String(format: "100-%04d", s.fileNo), right: w - 8 * u, y: 7 * u, font: mono(fs))
                text(s.counter, right: w - 8 * u, y: 7 * u + fs * 1.5, font: mono(fs))
                if s.exported { text("EXPORTED", right: w - 8 * u, y: 7 * u + fs * 3.0, font: mono(fs * 0.85)) }
                text(s.clock, left: 8 * u, y: h - 8 * u - fs * 1.2, font: mono(fs))
            case .live:
                // focus brackets (always shown, like a real camera)
                let fc: UIColor = s.focusLocked ? UIColor(red: 0.2, green: 1, blue: 0.2, alpha: 1) : .white
                let fr = CGRect(x: w / 2 - w * 0.09, y: h / 2 - h * 0.085, width: w * 0.18, height: h * 0.17)
                let arm = 9 * u
                c.setStrokeColor(fc.cgColor); c.setLineWidth(2 * u)
                for (px, py, dx, dy) in [(fr.minX, fr.minY, 1.0, 1.0), (fr.maxX, fr.minY, -1.0, 1.0),
                                         (fr.minX, fr.maxY, 1.0, -1.0), (fr.maxX, fr.maxY, -1.0, -1.0)] {
                    c.move(to: CGPoint(x: px + dx * arm, y: py))
                    c.addLine(to: CGPoint(x: px, y: py))
                    c.addLine(to: CGPoint(x: px, y: py + dy * arm))
                    c.strokePath()
                }
                guard s.info else { break }

                // camera icon + look name
                c.setFillColor(UIColor.white.cgColor)
                c.fill(CGRect(x: 8 * u, y: 11 * u, width: 17 * u, height: 11 * u))
                c.fill(CGRect(x: 12 * u, y: 8 * u, width: 7 * u, height: 3 * u))
                c.setFillColor(UIColor.black.cgColor)
                c.fill(CGRect(x: 13 * u, y: 13 * u, width: 7 * u, height: 7 * u))
                c.setFillColor(UIColor.white.cgColor)
                c.fill(CGRect(x: 15 * u, y: 15 * u, width: 3 * u, height: 3 * u))
                text(s.look, left: 31 * u, y: 7 * u, font: mono(fs))

                // battery + shots left
                let bx = w - 8 * u - 24 * u
                c.setStrokeColor(UIColor.white.cgColor); c.setLineWidth(u)
                c.stroke(CGRect(x: bx, y: 10 * u, width: 21 * u, height: 11 * u))
                c.setFillColor(UIColor.white.cgColor)
                c.fill(CGRect(x: bx + 21 * u, y: 13 * u, width: 3 * u, height: 5 * u))
                for i in 0..<s.battery {
                    c.fill(CGRect(x: bx + 2 * u + CGFloat(i) * 6 * u, y: 12 * u, width: 5 * u, height: 7 * u))
                }
                text("\(s.shotsLeft)", right: bx - 8 * u, y: 7 * u, font: mono(fs))

                // flash
                let fy = 30 * u
                c.setFillColor(UIColor.white.cgColor)
                c.move(to: CGPoint(x: 17 * u, y: fy))
                c.addLine(to: CGPoint(x: 9 * u, y: fy + 9 * u))
                c.addLine(to: CGPoint(x: 14 * u, y: fy + 9 * u))
                c.addLine(to: CGPoint(x: 11 * u, y: fy + 17 * u))
                c.addLine(to: CGPoint(x: 20 * u, y: fy + 7 * u))
                c.addLine(to: CGPoint(x: 15 * u, y: fy + 7 * u))
                c.closePath(); c.fillPath()
                switch s.flash {
                case .auto: text("A", left: 23 * u, y: fy - u, font: mono(fs))
                case .on: break
                case .off:
                    c.setStrokeColor(UIColor.white.cgColor); c.setLineWidth(2 * u)
                    c.move(to: CGPoint(x: 7 * u, y: fy + 1 * u))
                    c.addLine(to: CGPoint(x: 22 * u, y: fy + 16 * u))
                    c.strokePath()
                }

                // quality box
                let qy = h - 8 * u - 15 * u
                c.setStrokeColor(UIColor.white.cgColor); c.setLineWidth(u)
                c.stroke(CGRect(x: 8 * u, y: qy, width: 28 * u, height: 15 * u))
                text("2M", center: CGPoint(x: 22 * u, y: qy + 7 * u), font: mono(fs * 0.8), shadow: false)
                if s.demo { text("DEMO", left: 42 * u, y: qy - u, font: mono(fs)) }

                // zoom bar
                if s.showZoom {
                    let bar = CGRect(x: w / 2 - 55 * u, y: 12 * u, width: 110 * u, height: 7 * u)
                    text("W", right: bar.minX - 4 * u, y: 7 * u, font: mono(fs))
                    text("T", left: bar.maxX + 4 * u, y: 7 * u, font: mono(fs))
                    c.setStrokeColor(UIColor.white.cgColor); c.setLineWidth(u)
                    c.stroke(bar)
                    let t = log(max(1, s.zoom)) / log(4)
                    c.setFillColor(UIColor.white.cgColor)
                    c.fill(CGRect(x: bar.minX, y: bar.minY, width: bar.width * t, height: bar.height))
                }
            }

            if let message = s.message, s.mode == .live || s.mode == .play {
                let font = mono(fs * 1.1)
                let tw = (message as NSString).size(withAttributes: [.font: font]).width
                c.setFillColor(UIColor(white: 0, alpha: 0.7).cgColor)
                c.fill(CGRect(x: w / 2 - tw / 2 - 10 * u, y: h * 0.68, width: tw + 20 * u, height: fs * 2.2))
                text(message, center: CGPoint(x: w / 2, y: h * 0.68 + fs * 1.1), font: font, shadow: false)
            }
        }
        return image.cgImage.map { CIImage(cgImage: $0) }
    }

    private static func mono(_ size: CGFloat) -> UIFont {
        UIFont(name: "Menlo-Bold", size: size) ?? .monospacedSystemFont(ofSize: size, weight: .bold)
    }

    private static func text(_ string: String, left: CGFloat? = nil, right: CGFloat? = nil,
                             center: CGPoint? = nil, y: CGFloat = 0, font: UIFont,
                             color: UIColor = .white, shadow: Bool = true) {
        let ns = string as NSString
        let size = ns.size(withAttributes: [.font: font])
        var origin = CGPoint(x: left ?? 0, y: y)
        if let right { origin.x = right - size.width }
        if let center { origin = CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2) }
        origin = CGPoint(x: origin.x.rounded(), y: origin.y.rounded())
        if shadow {
            ns.draw(at: CGPoint(x: origin.x + 1, y: origin.y + 1), withAttributes: [.font: font, .foregroundColor: UIColor.black])
        }
        ns.draw(at: origin, withAttributes: [.font: font, .foregroundColor: color])
    }
}

private extension UIFont {
    var bold: UIFont {
        guard let d = fontDescriptor.withSymbolicTraits([.traitBold, .traitItalic]) else { return self }
        return UIFont(descriptor: d, size: pointSize)
    }
}
