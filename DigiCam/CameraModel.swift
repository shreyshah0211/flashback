import AVFoundation
import CoreImage
import Photos
import UIKit

enum FlashSetting: Int {
    case auto, on, off

    var next: FlashSetting { FlashSetting(rawValue: (rawValue + 1) % 3)! }
    var mode: AVCaptureDevice.FlashMode {
        switch self {
        case .auto: return .auto
        case .on: return .on
        case .off: return .off
        }
    }
}

final class CameraModel: NSObject, ObservableObject,
    AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {

    @Published var lookIndex = 0
    @Published var flash: FlashSetting = .auto
    @Published var stampOn = true
    @Published var zoom: CGFloat = 1
    @Published var reviewing = false          // playback, entered with the PLAY button
    @Published var picking = false            // choosing photos to export
    @Published var picked: Set<URL> = []
    private var quickView = false             // the brief look at a photo right after taking it
    private var shutterHeld = false
    private var shotQueued = false
    private var focusAt = Date.distantPast
    @Published var blackout = false
    @Published var busy = false
    @Published var shots = UserDefaults.standard.integer(forKey: "shots")
    @Published var message: String?
    @Published var isDemo = false
    @Published var power: Power = .off

    enum Power { case off, booting, on }
    var showInfo = true
    private(set) var focusLocked = false
    private(set) var zoomChangedAt = Date.distantPast
    private(set) var lastShotAt = Date.distantPast
    private let clock: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy/MM/dd HH:mm"; return f
    }()

    var look: Look { Look.all[lookIndex] }

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "digicam.session")
    private let videoQueue = DispatchQueue(label: "digicam.video")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var device: AVCaptureDevice?
    private let ciContext = CIContext()
    private let lock = NSLock()
    private var latestRaw: CIImage?
    private var reviewImage: CIImage?
    private var stampCache: (text: String, image: CIImage?)?
    private var demoTimer: Timer?
    private var started = false
    // Every photo taken is also kept inside the app, so playback can flip through them.
    @Published private(set) var roll: [URL] = []
    private var playIndex = 0
    private var exported = Set(UserDefaults.standard.stringArray(forKey: "exported") ?? [])
    private let rollFolder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DCIM")
    private var pending: (look: Look, stamp: CIImage?)?

    // MARK: Start

    func start() {
        guard !started else { return }
        started = true
        try? FileManager.default.createDirectory(at: rollFolder, withIntermediateDirectories: true)
        roll = ((try? FileManager.default.contentsOfDirectory(at: rollFolder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "JPG" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        boot()
        UIDevice.current.isBatteryMonitoringEnabled = true
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(
            forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.syncRotation() }
        }

        guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            startDemo()   // Simulator: no camera, so feed a moving test scene through the same filter.
            return
        }
        device = dev
        AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
            guard let self else { return }
            guard ok else {
                DispatchQueue.main.async { self.message = "NO CAMERA ACCESS" }
                return
            }
            self.sessionQueue.async { self.configure(dev) }
        }
    }

    private func configure(_ dev: AVCaptureDevice) {
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) {
            session.addInput(input)
        }
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        if photoOutput.supportedFlashModes.contains(.auto) {
            let monitor = AVCapturePhotoSettings()
            monitor.flashMode = .auto
            photoOutput.photoSettingsForSceneMonitoring = monitor
        }
        session.commitConfiguration()
        // Old cameras had no HDR: keep the phone from flattening bright and dark areas.
        if dev.activeFormat.isVideoHDRSupported, (try? dev.lockForConfiguration()) != nil {
            dev.automaticallyAdjustsVideoHDREnabled = false
            dev.isVideoHDREnabled = false
            dev.unlockForConfiguration()
        }
        session.startRunning()
        DispatchQueue.main.async { self.syncRotation() }
    }

    /// Keep the picture upright whichever way round the phone is held sideways.
    private func syncRotation() {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let angle: CGFloat = scene?.interfaceOrientation == .landscapeLeft ? 180 : 0
        sessionQueue.async {
            for output in [self.videoOutput, self.photoOutput] as [AVCaptureOutput] {
                if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(angle) {
                    c.videoRotationAngle = angle
                }
            }
        }
    }

    // MARK: Live frames

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let image = CIImage(cvPixelBuffer: buffer)
        lock.lock(); latestRaw = image; lock.unlock()
    }

    /// What the LCD shows right now. Called on the main thread for every screen refresh.
    func displayImage() -> CIImage? {
        guard power == .on, !blackout else { return nil }
        if reviewing || quickView, let reviewImage { return reviewImage }
        lock.lock(); let raw = latestRaw; lock.unlock()
        guard let raw else { return nil }
        return DigiFilter.apply(raw, look: look, stamp: stampOn ? currentStamp() : nil,
                                zoom: isDemo ? zoom : 1, width: 800, seed: .random(in: 0...2000))
    }

    private func currentStamp() -> CIImage? {
        let text = DigiFilter.stampText(for: Date())
        if let c = stampCache, c.text == text { return c.image }
        let image = DigiFilter.stamp(text: text)
        stampCache = (text, image)
        return image
    }

    /// What the LCD prints over the picture.
    var osdState: OSDState {
        var s = OSDState()
        switch power {
        case .off: s.mode = .off
        case .booting: s.mode = .boot
        case .on: s.mode = blackout ? .off : (reviewing || quickView ? .play : .live)
        }
        s.info = showInfo
        s.look = look.name
        s.shotsLeft = max(0, 999 - shots)
        if reviewing, roll.indices.contains(playIndex) {
            s.fileNo = Int(roll[playIndex].deletingPathExtension().lastPathComponent.suffix(4)) ?? shots
            s.counter = "\(playIndex + 1)/\(roll.count)"
            s.exported = exported.contains(roll[playIndex].lastPathComponent)
        }
        s.flash = flash
        s.zoom = zoom
        s.showZoom = Date().timeIntervalSince(zoomChangedAt) < 1.5
        s.focusLocked = focusLocked
        let level = UIDevice.current.batteryLevel
        s.battery = level < 0 || level > 0.66 ? 3 : (level > 0.33 ? 2 : (level > 0.1 ? 1 : 0))
        s.demo = isDemo
        s.message = message
        s.clock = clock.string(from: Date())
        return s
    }

    // MARK: Power

    private func boot() {
        power = .booting
        Sound.shared.play(.boot)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if self.power == .booting { self.power = .on }
        }
    }

    func togglePower() {
        if power == .off {
            boot()
        } else {
            power = .off
            reviewing = false
            picking = false
            quickView = false
            Sound.shared.play(.off)
        }
    }

    // MARK: Controls

    func nextLook() { if browse(1) { return }; guard begin() else { return }; lookIndex = (lookIndex + 1) % Look.all.count; tick() }
    func previousLook() { if browse(-1) { return }; guard begin() else { return }; lookIndex = (lookIndex + Look.all.count - 1) % Look.all.count; tick() }
    func cycleFlash() { guard begin() else { return }; flash = flash.next; tick() }
    func toggleStamp() { guard begin() else { return }; stampOn.toggle(); tick() }
    func toggleInfo() { guard power == .on else { return }; showInfo.toggle(); tick() }
    func togglePlayback() {
        if picking { picking = false; tick(); return }   // PLAY backs out of the export screen
        quickView = false
        guard power == .on, !roll.isEmpty else { return }
        if reviewing {
            reviewing = false
        } else {
            show(roll.count - 1)
            reviewing = true
        }
        tick()
    }

    func togglePick(_ file: URL) {
        if picked.contains(file) { picked.remove(file) } else { picked.insert(file) }
        Sound.shared.play(.key)
    }

    /// FUNC. SET on the export screen: select everything, or clear the selection.
    func toggleAllPicked() {
        picked = picked.count == roll.count ? [] : Set(roll)
        Sound.shared.play(.key)
    }

    func isExported(_ file: URL) -> Bool { exported.contains(file.lastPathComponent) }

    private func show(_ index: Int) {
        playIndex = index
        reviewImage = CIImage(contentsOf: roll[index])
    }

    /// In playback, left/right (and volume-down) flip through the photos.
    private func browse(_ step: Int) -> Bool {
        guard power == .on, reviewing, !roll.isEmpty else { return false }
        show((playIndex + step + roll.count) % roll.count)
        tick()
        return true
    }

    func zoomStep(_ direction: Int) {
        guard begin() else { return }
        let z = min(max(zoom * (direction > 0 ? 1.25 : 0.8), 1), 4)
        zoom = z
        zoomChangedAt = Date()
        guard let device else { return }
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                device.ramp(toVideoZoomFactor: min(z, device.maxAvailableVideoZoomFactor), withRate: 6)
                device.unlockForConfiguration()
            } catch {}
        }
    }

    /// True when a shooting control may act. Any press also dismisses the after-shot quick view,
    /// so a press right after a photo is never swallowed.
    private func begin() -> Bool {
        guard power == .on, !reviewing, !picking else { return false }
        quickView = false
        return true
    }

    private func tick() {
        Sound.shared.play(.key)
    }

    // MARK: Shutter

    /// Works like a real two-stage shutter button.
    /// Press: focus locks - the brackets in the middle go green and it beeps.
    /// Release: the photo is taken, but never sooner than half a second after the lock,
    /// so even a quick tap shows the green brackets first.
    func shutterDown() {
        guard power == .on else { return }
        if picking { picking = false; return }       // half-press backs out to shooting
        if reviewing { reviewing = false; return }
        quickView = false
        guard !shutterHeld, !shotQueued else { return }
        shutterHeld = true
        focusLocked = true
        focusAt = Date()
        Sound.shared.play(.focus)
    }

    func shutterUp() {
        guard shutterHeld else { return }
        shutterHeld = false
        shotQueued = true
        let wait = max(0, 0.5 - Date().timeIntervalSince(focusAt))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { self.fireWhenFree() }
    }

    /// A press made while the last photo is still being written is kept, not dropped.
    private func fireWhenFree() {
        guard power == .on else { shotQueued = false; focusLocked = false; return }
        guard !busy else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.fireWhenFree() }
            return
        }
        shotQueued = false
        busy = true
        quickView = false
        focusLocked = true
        fire()
    }

    func shutterCancel() {
        guard shutterHeld else { return }
        shutterHeld = false
        focusLocked = false
    }

    private func fire() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        let shot = (look: look, stamp: stampOn ? currentStamp() : nil)

        // No flash needed: save the very frame that is on the LCD. It skips the phone's
        // own photo processing (HDR, detail recovery), which is what makes phone photos look modern.
        let wantsFlash = !isDemo && photoOutput.supportedFlashModes.contains(.on)
            && (flash == .on || (flash == .auto && photoOutput.isFlashScene))
        if !wantsFlash {
            Sound.shared.play(.click)
            blink()
            lock.lock(); let raw = latestRaw; lock.unlock()
            let z = isDemo ? zoom : 1
            videoQueue.async { self.develop(raw, look: shot.look, stamp: shot.stamp, zoom: z) }
            return
        }
        pending = shot
        sessionQueue.async {
            let settings = AVCapturePhotoSettings()
            settings.flashMode = .on
            settings.photoQualityPrioritization = .speed   // least processing the phone offers
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        DispatchQueue.main.async { self.blink() }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let raw = photo.fileDataRepresentation().flatMap {
            CIImage(data: $0, options: [.applyOrientationProperty: true])
        }
        DispatchQueue.main.async {
            let shot = self.pending ?? (self.look, nil)
            self.videoQueue.async { self.develop(raw, look: shot.look, stamp: shot.stamp, zoom: 1) }
        }
    }

    private func blink() {
        blackout = true
        focusLocked = false
        lastShotAt = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.blackout = false }
    }

    /// Run the full-size photo through the exact viewfinder recipe, save it, show it for a moment.
    private func develop(_ raw: CIImage?, look: Look, stamp: CIImage?, zoom: CGFloat) {
        var jpeg: Data?
        if let raw {
            let out = DigiFilter.apply(raw, look: look, stamp: stamp, zoom: zoom, seed: .random(in: 0...2000))
            jpeg = ciContext.jpegRepresentation(
                of: out, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.74])
        }
        DispatchQueue.main.async {
            // The orange light stays on a moment longer: "writing to card".
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.busy = false }
            guard let jpeg, let shown = CIImage(data: jpeg) else {
                self.flashMessage("CAPTURE ERROR")
                return
            }
            self.reviewImage = shown
            self.shots += 1
            let file = self.rollFolder.appendingPathComponent(String(format: "IMG_%04d.JPG", self.shots))
            if (try? jpeg.write(to: file)) != nil {
                self.roll.append(file)
                self.playIndex = self.roll.count - 1
            }
            UserDefaults.standard.set(self.shots, forKey: "shots")
            self.quickView = true
            let count = self.shots
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
                if self.shots == count { self.quickView = false }
            }
        }
    }

    // MARK: Export

    /// Photos stay on the "card" (inside the app) until exported, like a real camera.
    /// EXPORT opens a screen of thumbnails; tap the ones you want, then press EXPORT again.
    func export() {
        guard power == .on, !busy else { return }
        tick()
        quickView = false
        guard picking else {
            guard !roll.isEmpty else { flashMessage("NO PHOTOS"); return }
            reviewing = false
            picked = []
            picking = true
            return
        }
        let files = roll.filter { picked.contains($0) }
        guard !files.isEmpty else { return }
        picking = false
        busy = true
        message = "EXPORTING..."
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { self.busy = false; self.flashMessage("NO PHOTOS ACCESS") }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                for file in files {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: file, options: nil)
                }
            }) { ok, _ in
                DispatchQueue.main.async {
                    self.busy = false
                    guard ok else { self.flashMessage("EXPORT FAILED"); return }
                    self.exported.formUnion(files.map(\.lastPathComponent))
                    UserDefaults.standard.set(Array(self.exported), forKey: "exported")
                    Sound.shared.play(.focus)
                    self.flashMessage(files.count == 1 ? "EXPORTED TO PHOTOS" : "EXPORTED \(files.count) PHOTOS")
                }
            }
        }
    }

    private func flashMessage(_ text: String) {
        message = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            if self.message == text { self.message = nil }
        }
    }

    // MARK: Demo scene (Simulator only)

    private func startDemo() {
        isDemo = true
        let begin = Date()
        demoTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            let frame = Self.demoFrame(t: Date().timeIntervalSince(begin))
            self.lock.lock(); self.latestRaw = frame; self.lock.unlock()
        }
    }

    private static func demoFrame(t: Double) -> CIImage {
        let rect = CGRect(x: 0, y: 0, width: 1600, height: 1200)
        let sky = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 350), "inputColor0": CIColor(red: 1.0, green: 0.78, blue: 0.55),
            "inputPoint1": CIVector(x: 0, y: 1200), "inputColor1": CIColor(red: 0.22, green: 0.48, blue: 0.92),
        ])!.outputImage!.cropped(to: rect)
        let sun = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: 800 + 450 * cos(t * 0.5), y: 820 + 120 * sin(t * 0.8)),
            "inputRadius0": 70, "inputRadius1": 190,
            "inputColor0": CIColor(red: 1, green: 1, blue: 0.85, alpha: 1),
            "inputColor1": CIColor(red: 1, green: 0.9, blue: 0.5, alpha: 0),
        ])!.outputImage!.cropped(to: rect)
        let ground = CIFilter(name: "CICheckerboardGenerator", parameters: [
            "inputCenter": CIVector(x: t * 70, y: 0), "inputWidth": 110, "inputSharpness": 1,
            "inputColor0": CIColor(red: 0.20, green: 0.55, blue: 0.25),
            "inputColor1": CIColor(red: 0.85, green: 0.30, blue: 0.35),
        ])!.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: 1600, height: 350))
        return ground.composited(over: sun.composited(over: sky))
    }
}
