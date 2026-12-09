import ImageIO
import SwiftUI

@main
struct DigiCamApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

private let ink = Color(white: 0.20)
/// LCD and button plate share one corner radius so the two blocks match.
private let corner: CGFloat = 8
private func grey(_ w: Double) -> Color { Color(white: w) }

struct ContentView: View {
    @StateObject private var model = CameraModel()

    // Held with the power button up (volume buttons underneath, for the left thumb),
    // the phone's camera cut-out is at the left end. It sits in plain black; the LCD and
    // button plate are two matching square-cornered blocks to its right.
    private let rightMargin: CGFloat = 28
    private let lcdMargin: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let lcdHeight = geo.size.height - 2 * lcdMargin
            let lcdWidth = (lcdHeight * 4 / 3).rounded()
            let inset = geo.safeAreaInsets.leading > 20 ? geo.safeAreaInsets.leading : 59
            let zone = inset + 8
            HStack(spacing: 0) {
                glassPanel(lcdLeft: zone, lcdWidth: lcdWidth, lcdHeight: lcdHeight)
                    .frame(width: zone + lcdWidth + 10)
                ZStack {
                    MetalPlate()
                    controls.frame(width: 204).padding(.vertical, 18)
                }
                .padding(.vertical, lcdMargin)
                .padding(.trailing, rightMargin)
            }
        }
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .background(HardwareButtons(model: model))
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { model.start() }
    }

    // MARK: LCD

    /// One sheet of black glass covering the whole left end, with the LCD set into it.
    private func glassPanel(lcdLeft: CGFloat, lcdWidth: CGFloat, lcdHeight: CGFloat) -> some View {
        let lcd = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return ZStack(alignment: .topLeading) {
            Color.black
            LCDView(model: model)
                .frame(width: lcdWidth, height: lcdHeight)
                .overlay { if model.picking { PhotoPicker(model: model) } }
                .overlay(glassGlare)
                .overlay(lcd.strokeBorder(.black.opacity(0.7), lineWidth: 4).blur(radius: 3))   // screen sits below the glass
                .clipShape(lcd)
                .overlay(lcd.strokeBorder(grey(0.20), lineWidth: 0.8))
                .offset(x: lcdLeft, y: lcdMargin)
        }
    }

    private var glassGlare: some View {
        LinearGradient(stops: [
            .init(color: .white.opacity(0.10), location: 0),
            .init(color: .white.opacity(0.03), location: 0.34),
            .init(color: .clear, location: 0.35),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        .allowsHitTesting(false)
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 7) {
                        Lamp(color: .green, lit: model.power != .off && !model.busy)
                        Lamp(color: .orange, lit: model.power != .off && model.busy)
                    }
                    labelled("ON/OFF") {
                        Button { model.togglePower() } label: {
                            Image(systemName: "power").font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(ink).frame(width: 26, height: 26)
                        }
                        .buttonStyle(KeyStyle(shape: Circle()))
                    }
                }
                Spacer()
                zoomRocker
            }
            Spacer(minLength: 6)
            HStack {
                Button { model.togglePlayback() } label: {
                    Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(red: 0.10, green: 0.30, blue: 0.75))
                        .frame(width: 44, height: 28)
                }
                .buttonStyle(KeyStyle(shape: RoundedRectangle(cornerRadius: 8)))
                Spacer()
                ThumbGrip()
            }
            Spacer(minLength: 6)
            dpad
            Spacer(minLength: 6)
            HStack(alignment: .bottom) {
                labelled("DISP.") {
                    Button { model.toggleInfo() } label: {
                        Color.clear.frame(width: 34, height: 34)
                    }
                    .buttonStyle(KeyStyle(shape: Circle()))
                }
                Spacer()
                labelled("EXPORT") {
                    Button { model.export() } label: {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(red: 0.10, green: 0.30, blue: 0.75))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(KeyStyle(shape: Circle()))
                }
            }
        }
        .padding(.horizontal, 6)
    }

    private func labelled<V: View>(_ caption: String, @ViewBuilder _ content: () -> V) -> some View {
        VStack(spacing: 3) {
            content()
            Text(caption).font(.system(size: 6.5, weight: .bold)).tracking(0.5).engraved()
        }
    }

    private var zoomRocker: some View {
        VStack(spacing: 3) {
            HStack(spacing: 0) {
                Button { model.zoomStep(-1) } label: { zoomGlyph(wide: true) }
                Rectangle().fill(.black.opacity(0.3)).frame(width: 1, height: 22)
                    .overlay(Rectangle().fill(.white.opacity(0.6)).frame(width: 0.5).offset(x: 1))
                Button { model.zoomStep(1) } label: { zoomGlyph(wide: false) }
            }
            .buttonStyle(DipStyle())
            .background(KeyFace(shape: Capsule(), down: false))
            HStack(spacing: 34) { Text("W"); Text("T") }
                .font(.system(size: 7.5, weight: .heavy)).engraved()
        }
    }

    private func zoomGlyph(wide: Bool) -> some View {
        // three small trees = wide, one big tree = telephoto, as printed on real cameras
        HStack(spacing: 0.5) {
            ForEach(0..<(wide ? 3 : 1), id: \.self) { _ in
                Image(systemName: "tree.fill").font(.system(size: wide ? 6.5 : 13, weight: .bold))
            }
        }
        .foregroundStyle(ink)
        .frame(width: 46, height: 32).contentShape(Rectangle())
    }

    private var dpad: some View {
        let d: CGFloat = 140
        return ZStack {
            Circle().fill(grey(0.24))
                .shadow(color: .white.opacity(0.8), radius: 0, y: 1)
            Circle().inset(by: 2)
                .fill(AngularGradient(colors: [grey(0.97), grey(0.74), grey(0.93), grey(0.66), grey(0.95), grey(0.72),
                                               grey(0.92), grey(0.64), grey(0.96), grey(0.74), grey(0.93), grey(0.68),
                                               grey(0.97)], center: .center))
            Circle().inset(by: 9).strokeBorder(.black.opacity(0.07), lineWidth: 0.6)
            Circle().inset(by: 40).strokeBorder(.black.opacity(0.10), lineWidth: 0.6)
            Circle().inset(by: 2).strokeBorder(.white.opacity(0.7), lineWidth: 0.6)

            padKey("bolt.fill") { model.cycleFlash() }.offset(y: -d * 0.345)
            padKey("calendar") { model.toggleStamp() }.offset(y: d * 0.345)
            padKey("arrowtriangle.left.fill") { model.previousLook() }.offset(x: -d * 0.345)
            padKey("arrowtriangle.right.fill") { model.nextLook() }.offset(x: d * 0.345)

            // Two-stage, like the volume button: touch = focus lock, lift = shoot.
            // On the export screen it selects all / none instead.
            HoldKey(shape: Circle(),
                    down: { if model.picking { model.toggleAllPicked() } else { model.shutterDown() } },
                    up: { model.shutterUp() }) {
                VStack(spacing: 0) { Text("FUNC."); Text("SET") }
                    .font(.system(size: 7, weight: .heavy)).foregroundStyle(ink)
                    .frame(width: d * 0.37, height: d * 0.37)
            }
        }
        .frame(width: d, height: d)
    }

    private func padKey(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).engraved()
                .frame(width: 42, height: 42).contentShape(Rectangle())
        }
        .buttonStyle(DipStyle())
    }
}

// MARK: - Body shell

/// The satin metal plate the buttons sit on, set into the black body.
private struct MetalPlate: View {
    private func metal(_ w: Double) -> Color { Color(red: w, green: w * 0.992, blue: w * 0.972) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            LinearGradient(colors: [metal(0.93), metal(0.85), metal(0.80), metal(0.84), metal(0.70)],
                           startPoint: .top, endPoint: .bottom)
            Brushing()
            // a soft band of light across the upper third, as on curved satin metal
            LinearGradient(stops: [
                .init(color: .clear, location: 0.08), .init(color: .white.opacity(0.22), location: 0.2),
                .init(color: .clear, location: 0.36),
            ], startPoint: .top, endPoint: .bottom)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(   // polished chamfer
            LinearGradient(colors: [.white, grey(0.55), grey(0.9), grey(0.35)],
                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.4))
    }
}

private struct Brushing: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 7
            func next() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double((seed >> 33) % 10_000) / 10_000
            }
            for _ in 0..<2600 {
                let y = next() * size.height, x = next() * size.width
                let w = 80 + next() * 420
                let tone: Color = next() > 0.5 ? .white : .black
                ctx.fill(Path(CGRect(x: x - w / 2, y: y, width: w, height: 0.35)),
                         with: .color(tone.opacity(0.012 + next() * 0.04)))
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ThumbGrip: View {
    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { _ in
                        Circle()
                            .fill(LinearGradient(colors: [grey(0.95), grey(0.55)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 4.5, height: 4.5)
                            .shadow(color: .black.opacity(0.45), radius: 0.3, y: 0.8)
                    }
                }
            }
        }
    }
}

private struct Lamp: View {
    let color: Color
    let lit: Bool
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: lit ? [.white, color, color] : [grey(0.45), grey(0.25)],
                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 5))
            .frame(width: 7, height: 7)
            .overlay(Circle().strokeBorder(.black.opacity(0.55), lineWidth: 0.8))
            .shadow(color: lit ? color.opacity(0.9) : .clear, radius: 3)
    }
}

/// The export screen shown on the LCD: tap photos to tick them.
private struct PhotoPicker: View {
    @ObservedObject var model: CameraModel
    private let orange = Color(red: 1.0, green: 0.6, blue: 0.1)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("SELECT PHOTOS TO EXPORT")
                Spacer()
                Text("\(model.picked.count) SELECTED").foregroundStyle(orange)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(model.roll.reversed(), id: \.self) { file in
                        let on = model.picked.contains(file)
                        Thumbnail(file: file)
                            .overlay(Rectangle().strokeBorder(on ? orange : .clear, lineWidth: 3))
                            .overlay(alignment: .topTrailing) {
                                ZStack {
                                    Rectangle().fill(on ? orange : Color.black.opacity(0.55))
                                    Rectangle().strokeBorder(.white, lineWidth: 1.5)
                                    if on { Image(systemName: "checkmark").font(.system(size: 10, weight: .black)) }
                                }
                                .frame(width: 18, height: 18).padding(5)
                            }
                            .overlay(alignment: .bottomLeading) {
                                if model.isExported(file) {
                                    Text("EXPORTED").font(.custom("Menlo-Bold", size: 8))
                                        .padding(2).background(.black.opacity(0.6)).padding(3)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { model.togglePick(file) }
                    }
                }
                .padding(.horizontal, 6)
            }
            HStack {
                Text("FUNC.SET: ALL")
                Spacer()
                Text("PLAY: CANCEL")
                Spacer()
                Text("EXPORT: SAVE").foregroundStyle(model.picked.isEmpty ? Color.gray : orange)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
        }
        .font(.custom("Menlo-Bold", size: 11))
        .foregroundStyle(.white)
        .background(Color.black)
    }
}

private struct Thumbnail: View {
    let file: URL
    private static let cache = NSCache<NSURL, UIImage>()

    var body: some View {
        Color(white: 0.1)
            .aspectRatio(4.0 / 3.0, contentMode: .fit)
            .overlay {
                if let image = Self.load(file) {
                    Image(uiImage: image).resizable().interpolation(.low).scaledToFill()
                }
            }
            .clipped()
    }

    private static func load(_ file: URL) -> UIImage? {
        if let hit = cache.object(forKey: file as NSURL) { return hit }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 320,
              ] as CFDictionary) else { return nil }
        let image = UIImage(cgImage: cg)
        cache.setObject(image, forKey: file as NSURL)
        return image
    }
}

// MARK: - Button surfaces

/// A raised metal key sitting in a dark recess.
private struct KeyFace<S: InsettableShape>: View {
    let shape: S
    let down: Bool
    var body: some View {
        ZStack {
            shape.fill(grey(0.20))
            shape.inset(by: 1.5).fill(LinearGradient(
                colors: down ? [grey(0.66), grey(0.84)] : [grey(0.99), grey(0.68)],
                startPoint: .top, endPoint: .bottom))
            shape.inset(by: 1.5).strokeBorder(.white.opacity(down ? 0.25 : 0.75), lineWidth: 0.6)
        }
        .shadow(color: .white.opacity(0.75), radius: 0, y: 1)
        .shadow(color: .black.opacity(down ? 0 : 0.3), radius: 1.2, y: 1.5)
    }
}

/// A key that reports both the press and the release.
private struct HoldKey<S: InsettableShape, Label: View>: View {
    let shape: S
    let down: () -> Void
    let up: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var pressed = false

    var body: some View {
        label()
            .offset(y: pressed ? 0.8 : 0)
            .background(KeyFace(shape: shape, down: pressed))
            .contentShape(shape)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressed else { return }
                    pressed = true
                    Click.feel(true)
                    down()
                }
                .onEnded { _ in
                    pressed = false
                    Click.feel(false)
                    up()
                })
    }
}

private struct KeyStyle<S: InsettableShape>: ButtonStyle {
    let shape: S
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? 0.8 : 0)
            .background(KeyFace(shape: shape, down: configuration.isPressed))
            .onChange(of: configuration.isPressed) { _, down in Click.feel(down) }
    }
}

/// For keys that are part of a larger moulded piece (the pad, the zoom rocker).
private struct DipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? 1 : 0)
            .background(Circle().fill(.black.opacity(configuration.isPressed ? 0.14 : 0)).blur(radius: 4))
            .onChange(of: configuration.isPressed) { _, down in Click.feel(down) }
    }
}

private extension View {
    /// Markings stamped into the metal: dark ink with a light lower lip.
    func engraved() -> some View {
        foregroundStyle(ink).shadow(color: .white.opacity(0.8), radius: 0, y: 0.7)
    }
}

/// A physical button clicks twice: a firm snap going down, a lighter one coming back up.
enum Click {
    private static let down = UIImpactFeedbackGenerator(style: .rigid)
    private static let up = UIImpactFeedbackGenerator(style: .light)

    static func feel(_ pressed: Bool) {
        if pressed {
            down.impactOccurred(intensity: 1.0)
            up.prepare()
        } else {
            up.impactOccurred(intensity: 0.6)
            down.prepare()
        }
    }
}
