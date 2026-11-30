import CoreImage
import UIKit

/// One "look" = one set of numbers fed to the same recipe.
struct Look {
    let name: String
    let ev: CGFloat                                   // overexposure: how readily highlights blow out
    let saturation: CGFloat
    let contrast: CGFloat
    let gain: (r: CGFloat, g: CGFloat, b: CGFloat)    // white balance
    let lift: (r: CGFloat, g: CGFloat, b: CGFloat)    // colour cast in the blacks
    let bloom: CGFloat
    let noise: CGFloat

    static let all: [Look] = [
        Look(name: "CCD", ev: 0.25, saturation: 1.28, contrast: 1.10,
             gain: (1.02, 1.00, 1.05), lift: (0.002, 0.003, 0.006), bloom: 0.35, noise: 0.05),
        Look(name: "WARM", ev: 0.30, saturation: 1.22, contrast: 1.06,
             gain: (1.10, 1.00, 0.84), lift: (0.006, 0.003, 0.000), bloom: 0.45, noise: 0.045),
        Look(name: "COOL", ev: 0.15, saturation: 1.15, contrast: 1.14,
             gain: (0.92, 1.00, 1.14), lift: (0.000, 0.003, 0.008), bloom: 0.30, noise: 0.06),
        Look(name: "MONO", ev: 0.20, saturation: 0.00, contrast: 1.25,
             gain: (1.00, 1.00, 1.00), lift: (0.003, 0.003, 0.003), bloom: 0.25, noise: 0.08),
    ]
}

/// The single recipe used for BOTH the live viewfinder and the saved photo.
/// It copies what a small early-2000s CCD sensor and its processing did to a picture:
///   1. small sensor  -> soft detail, highlights clip hard to white
///   2. colour        -> punchy primaries, a cast in the shadows
///   3. cheap JPEG    -> colour smeared wider than detail
///   4. cheap lens    -> red/blue fringes toward the edges, dark corners
///   5. CCD chip      -> vertical streaks and glow off bright lights
///   6. in-camera     -> heavy sharpening halos
///   7. high gain     -> blotchy colour noise, worst in the shadows
enum DigiFilter {
    private static let noiseBase = CIFilter(name: "CIRandomGenerator")!.outputImage!
    private static let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
    private static let one = CIVector(x: 1, y: 1, z: 1, w: 1)

    /// `width` 1600 for the saved photo; the viewfinder uses a smaller width with every
    /// distance scaled to match, so it shows the same picture at a fraction of the work.
    static func apply(_ input: CIImage, look: Look, stamp: CIImage?, zoom: CGFloat = 1,
                      width: CGFloat = 1600, seed: CGFloat) -> CIImage {
        let k = width / 1600
        let size = CGSize(width: width, height: (width * 0.75).rounded())
        let rect = CGRect(origin: .zero, size: size)
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let e = input.extent
        let scale = max(size.width / e.width, size.height / e.height) * zoom
        let bg = kCIInputBackgroundImageKey

        // Fill a 4:3 frame (centre crop).
        var img = input
            .transformed(by: CGAffineTransform(translationX: -e.midX, y: -e.midY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: centre.x, y: centre.y))
            .cropped(to: rect)
            .clampedToExtent()

        // 1 + 2. Soft detail, clipped highlights, punchy colour.
        img = img
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.0 * k])
            .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: look.ev])
            .applyingFilter("CIColorClamp", parameters: ["inputMinComponents": zero, "inputMaxComponents": one])
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: look.saturation, kCIInputContrastKey: look.contrast,
            ])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: look.gain.r, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: look.gain.g, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: look.gain.b, w: 0),
                "inputBiasVector": CIVector(x: look.lift.r, y: look.lift.g, z: look.lift.b, w: 0),
            ])

        // 3. Colour smeared wider than detail.
        let smearedColour = img.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 5 * k])
        img = smearedColour.applyingFilter("CIColorBlendMode", parameters: [bg: img])

        // 4. Red and blue land at slightly different sizes -> fringes toward the edges.
        func plane(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, size s: CGFloat) -> CIImage {
            img.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0),
            ])
            .transformed(by: CGAffineTransform(translationX: centre.x, y: centre.y)
                .scaledBy(x: s, y: s).translatedBy(x: -centre.x, y: -centre.y))
        }
        img = plane(1, 0, 0, size: 1.003)
            .applyingFilter("CIScreenBlendMode", parameters: [bg: plane(0, 1, 0, size: 1)])
            .applyingFilter("CIScreenBlendMode", parameters: [bg: plane(0, 0, 1, size: 0.997)])

        // 5. Bright lights streak vertically and glow.
        let streaks = img
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 6, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 6, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 6, w: 0),
                "inputBiasVector": CIVector(x: -5, y: -5, z: -5, w: 0),
            ])
            .applyingFilter("CIColorClamp", parameters: ["inputMinComponents": zero, "inputMaxComponents": one])
            .applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: 140 * k, kCIInputAngleKey: CGFloat.pi / 2])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.30, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0.30, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0.34, w: 0),
            ])
        img = streaks.applyingFilter("CIScreenBlendMode", parameters: [bg: img])
            .applyingFilter("CIBloom", parameters: [kCIInputRadiusKey: 10 * k, kCIInputIntensityKey: look.bloom])

        // 6. Sharpening halos.
        img = img.applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: 2.2 * k, kCIInputIntensityKey: 1.0])

        // 7. Colour noise. Added evenly, which (as on a real sensor) shows most in the dark parts.
        let a = look.noise
        let grain = noiseBase
            .transformed(by: CGAffineTransform(translationX: -seed, y: -seed * 0.7))
            .applyingFilter("CIColorMatrix", parameters: ["inputAVector": zero, "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)])
            .applyingFilter("CIColorClamp", parameters: ["inputMinComponents": zero, "inputMaxComponents": one])
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.9 * k])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: a, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: a, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: a, w: 0),
                "inputBiasVector": CIVector(x: 0.5 - a / 2, y: 0.5 - a / 2, z: 0.5 - a / 2, w: 0),
            ])
        img = grain.applyingFilter("CILinearLightBlendMode", parameters: [bg: img])
            .applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.6, kCIInputRadiusKey: 1.6])
            .applyingFilter("CIColorClamp", parameters: ["inputMinComponents": zero, "inputMaxComponents": one])
            .cropped(to: rect)

        if let stamp {
            let s = stamp.transformed(by: CGAffineTransform(scaleX: k, y: k))
            let placed = s.transformed(by: CGAffineTransform(
                translationX: size.width - s.extent.maxX - 70 * k, y: 60 * k - s.extent.minY))
            img = placed.composited(over: img).cropped(to: rect)
        }
        return img
    }

    /// The orange date stamp in the corner, e.g. '26 11 29
    static func stamp(text: String) -> CIImage? {
        let font = UIFont(name: "Courier-Bold", size: 62) ?? .monospacedSystemFont(ofSize: 62, weight: .bold)
        let attr = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: UIColor(red: 1.0, green: 0.58, blue: 0.12, alpha: 1),
        ])
        guard let glyphs = CIFilter(name: "CIAttributedTextImageGenerator", parameters: [
            "inputText": attr, "inputScaleFactor": 1.0,
        ])?.outputImage else { return nil }
        let glow = glyphs.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 5])
        return glyphs.composited(over: glow)
    }

    static func stampText(for date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "''yy MM dd"
        return f.string(from: date)
    }
}
