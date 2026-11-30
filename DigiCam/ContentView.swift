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

    // Held with the volume buttons up, the phone's camera cut-out is at the right end.
    // LCD and button plate are two matching square-cornered blocks; the cut-out sits in
    // the black beyond them, wrapped in a light ring that shows what the camera is doing.
    private let lcdLeft: CGFloat = 28
    private let lcdMargin: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let lcdHeight = geo.size.height - 2 * lcdMargin
            let lcdWidth = (lcdHeight * 4 / 3).rounded()
            // The cut-out is centred in the screen's side inset.
            let inset = geo.safeAreaInsets.trailing > 20 ? geo.safeAreaInsets.trailing : 59
            let zone = inset + 8
            HStack(spacing: 0) {
                glassPanel(lcdWidth: lcdWidth, lcdHeight: lcdHeight)
                    .frame(width: lcdLeft + lcdWidth + 10)
                ZStack {
                    MetalPlate()
                    controls.frame(width: 204).padding(.vertical, 18)
                }
                .padding(.vertical, lcdMargin)
                IslandRing(model: model)
                    .offset(x: zone / 2 - inset / 2)
                    .frame(width: zone)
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
    private func glassPanel(lcdWidth: CGFloat, lcdHeight: CGFloat) -> some View {
        let lcd = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return ZStack(alignment: .topLeading) {
            Color.black
            LCDView(model: model)
                .frame(width: lcdWidth, height: lcdHeight)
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

            Button { model.shutter() } label: {
                VStack(spacing: 0) { Text("FUNC."); Text("SET") }
                    .font(.system(size: 7, weight: .heavy)).foregroundStyle(ink)
                    .frame(width: d * 0.37, height: d * 0.37)
            }
            .buttonStyle(KeyStyle(shape: Circle()))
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

/// A ring of light wrapped round the phone's camera cut-out. It is the camera's status light:
///   breathing green  - ready
///   solid green      - focus locked
///   white burst      - the shot (it fires like a flash)
///   orange comet     - writing the photo;  blue comet - exporting
///   white arc        - zoom level, while you zoom
private struct IslandRing: View {
    let model: CameraModel
    private let size = CGSize(width: 51, height: 140)
    private let green = Color(red: 0.25, green: 1.0, blue: 0.45)
    private let orange = Color(red: 1.0, green: 0.6, blue: 0.1)
    private let blue = Color(red: 0.3, green: 0.6, blue: 1.0)

    var body: some View {
        TimelineView(.animation) { timeline in
            let now = timeline.date
            let t = now.timeIntervalSinceReferenceDate
            let on = model.power == .on
            let booting = model.power == .booting
            let burst = max(0, 1 - now.timeIntervalSince(model.lastShotAt) / 0.5)
            let zooming = now.timeIntervalSince(model.zoomChangedAt) < 1.5
            let perimeter = 2 * (size.height - size.width) + .pi * size.width
            ZStack {
                Capsule().strokeBorder(grey(0.14), lineWidth: 1.5)

                if booting {
                    glow(.white, opacity: 0.5 + 0.5 * sin(t * 12))
                } else if on && model.busy && burst == 0 {
                    // a comet running round the cut-out
                    let colour = model.message == "EXPORTING..." ? blue : orange
                    Capsule().inset(by: 1)
                        .stroke(colour, style: StrokeStyle(lineWidth: 3, lineCap: .round,
                                                           dash: [perimeter * 0.22, perimeter * 0.78],
                                                           dashPhase: -t * perimeter * 1.4))
                        .shadow(color: colour, radius: 6)
                } else if on && model.focusLocked {
                    glow(green, opacity: 1, width: 3.5)
                } else if on && zooming {
                    Capsule().inset(by: 1)
                        .trim(from: 0, to: max(0.02, log(max(1, model.zoom)) / log(4)))
                        .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .shadow(color: .white, radius: 5)
                } else if on {
                    glow(green, opacity: 0.65 + 0.3 * sin(t * 1.8))
                }

                if burst > 0 {
                    Capsule().fill(.white).blur(radius: 16)
                        .scaleEffect(1 + (1 - burst) * 0.9)
                        .opacity(burst)
                    glow(.white, opacity: burst, width: 4)
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .allowsHitTesting(false)
    }

    private func glow(_ colour: Color, opacity: Double, width: CGFloat = 2.5) -> some View {
        Capsule().inset(by: 1)
            .stroke(colour, lineWidth: width)
            .shadow(color: colour, radius: 5)
            .shadow(color: colour.opacity(0.7), radius: 12)
            .opacity(opacity)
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
