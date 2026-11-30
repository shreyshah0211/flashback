import AVKit
import CoreImage
import MetalKit
import SwiftUI

/// The LCD. It is deliberately low resolution (one LCD dot per screen point,
/// drawn with hard edges) so it looks like a real camera's little monitor.
struct LCDView: UIViewRepresentable {
    let model: CameraModel

    func makeCoordinator() -> Renderer { Renderer(model: model) }

    func makeUIView(context: Context) -> PixelView {
        let view = PixelView(frame: .zero, device: context.coordinator.device)
        view.framebufferOnly = false
        view.autoResizeDrawable = false
        view.preferredFramesPerSecond = 30
        view.backgroundColor = .black
        view.layer.magnificationFilter = .nearest
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: PixelView, context: Context) {}

    final class PixelView: MTKView {
        override func layoutSubviews() {
            super.layoutSubviews()
            let size = CGSize(width: bounds.width.rounded(), height: bounds.height.rounded())
            if size.width > 0, drawableSize != size { drawableSize = size }
        }
    }

    final class Renderer: NSObject, MTKViewDelegate {
        let model: CameraModel
        let device = MTLCreateSystemDefaultDevice()
        private lazy var queue = device?.makeCommandQueue()
        private lazy var context = device.map { CIContext(mtlDevice: $0) }
        private let colorSpace = CGColorSpaceCreateDeviceRGB()
        private var osdState: OSDState?
        private var osdSize = CGSize.zero
        private var osd: CIImage?

        init(model: CameraModel) { self.model = model }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let drawable = view.currentDrawable,
                  let buffer = queue?.makeCommandBuffer(),
                  let context else { return }
            let size = view.drawableSize
            let rect = CGRect(origin: .zero, size: size)
            var frame = CIImage(color: .black).cropped(to: rect)

            if let image = model.displayImage() {
                let scale = max(size.width / image.extent.width, size.height / image.extent.height)
                // Proper downscale, so grain is averaged the way it will look in the saved photo.
                frame = image
                    .applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1.0])
                    .transformed(by: CGAffineTransform(
                        translationX: (size.width - image.extent.width * scale) / 2,
                        y: (size.height - image.extent.height * scale) / 2))
                    .cropped(to: rect)
                    .composited(over: frame)
            }

            let state = model.osdState
            if state != osdState || size != osdSize {
                osd = OSD.render(state, size: size)
                osdState = state
                osdSize = size
            }
            if let osd { frame = osd.composited(over: frame) }

            context.render(frame, to: drawable.texture, commandBuffer: buffer, bounds: rect, colorSpace: colorSpace)
            buffer.present(drawable)
            buffer.commit()
        }
    }
}

/// The phone's physical buttons: volume-up takes the photo, volume-down switches look.
struct HardwareButtons: UIViewRepresentable {
    let model: CameraModel

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let interaction = AVCaptureEventInteraction(
            primary: { [weak model] event in
                if event.phase == .began { model?.nextLook() }      // volume down
            },
            secondary: { [weak model] event in
                switch event.phase {                                 // volume up
                case .began: model?.shutterDown()
                case .ended: model?.shutterUp()
                default: model?.shutterCancel()
                }
            })
        view.addInteraction(interaction)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
