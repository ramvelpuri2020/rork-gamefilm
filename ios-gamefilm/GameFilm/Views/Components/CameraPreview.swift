import AVFoundation
import SwiftUI
import UIKit

final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer {
        // swiftlint:disable:next force_cast
        layer as! AVCaptureVideoPreviewLayer
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let rotation: CGFloat

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        if let connection = uiView.previewLayer.connection, connection.isVideoRotationAngleSupported(rotation) {
            connection.videoRotationAngle = rotation
        }
    }
}

/// Maps normalized (top-left origin) content coordinates into a view rect for fill / fit gravity.
struct FrameMapper {
    let contentSize: CGSize
    let viewSize: CGSize
    let fill: Bool

    var displayRect: CGRect {
        guard contentSize.width > 0, contentSize.height > 0 else { return CGRect(origin: .zero, size: viewSize) }
        let scaleX = viewSize.width / contentSize.width
        let scaleY = viewSize.height / contentSize.height
        let scale = fill ? max(scaleX, scaleY) : min(scaleX, scaleY)
        let w = contentSize.width * scale
        let h = contentSize.height * scale
        return CGRect(x: (viewSize.width - w) / 2, y: (viewSize.height - h) / 2, width: w, height: h)
    }

    func point(_ x: Double, _ y: Double) -> CGPoint {
        let r = displayRect
        return CGPoint(x: r.minX + CGFloat(x) * r.width, y: r.minY + CGFloat(y) * r.height)
    }

    func normalized(_ p: CGPoint) -> CGPoint {
        let r = displayRect
        return CGPoint(x: (p.x - r.minX) / max(r.width, 1), y: (p.y - r.minY) / max(r.height, 1))
    }
}
