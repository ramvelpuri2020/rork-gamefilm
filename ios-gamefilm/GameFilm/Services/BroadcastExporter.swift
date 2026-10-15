import AVFoundation
import CoreImage
import UIKit

nonisolated enum ExportError: LocalizedError {
    case noVideo
    case failed

    var errorDescription: String? {
        switch self {
        case .noVideo: "This play has no video to export."
        case .failed: "The broadcast clip couldn't be rendered. Please try again."
        }
    }
}

/// Bakes the telemetry graphics (route trail, speed tag, depth label) into a new movie file.
nonisolated enum BroadcastExporter {
    @concurrent static func export(play: Play, videoURL: URL) async throws -> URL {
        let asset = AVURLAsset(url: videoURL)
        let samples = play.samples
        let geometry = TelemetryEngine.Geometry(yardsAcross: play.yardsAcross, aspect: play.aspect, downfieldSign: play.downfieldSign)
        let speeds = TelemetryEngine.speeds(samples, geometry: geometry)
        let breakTime = play.metrics.breakTime
        let breakPoint: CGPoint? = {
            guard let x = play.metrics.breakX, let y = play.metrics.breakY else { return nil }
            return CGPoint(x: x, y: y)
        }()

        let composition = try await AVVideoComposition.videoComposition(with: asset) { request in
            let source = request.sourceImage
            let t = request.compositionTime.seconds
            let extent = source.extent
            guard let overlay = renderOverlay(
                size: extent.size, time: t, samples: samples, speeds: speeds,
                geometry: geometry, breakTime: breakTime, breakPoint: breakPoint
            ) else {
                request.finish(with: source, context: nil)
                return
            }
            let overlayImage = CIImage(cgImage: overlay).transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
            request.finish(with: overlayImage.composited(over: source), context: nil)
        }

        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("GameFilm-\(play.id.uuidString.prefix(6)).mov")
        try? FileManager.default.removeItem(at: outputURL)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw ExportError.failed
        }
        session.videoComposition = composition
        try await session.export(to: outputURL, as: .mov)
        return outputURL
    }

    private static func renderOverlay(
        size: CGSize, time: Double, samples: [TelemetrySample], speeds: [Double],
        geometry: TelemetryEngine.Geometry, breakTime: Double?, breakPoint: CGPoint?
    ) -> CGImage? {
        guard size.width > 0, size.height > 0, let first = samples.first, time >= first.t - 0.2 else { return nil }
        let visible = samples.filter { $0.t <= time }
        guard let current = TelemetryEngine.sampleAt(time: time, in: samples) else { return nil }
        let speed = TelemetryEngine.speedAt(time: time, samples: samples, speeds: speeds)
        let depth = max(0, geometry.downfield(from: first, to: current))
        let unit = min(size.width, size.height) / 360

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let accent = UIColor(red: 1, green: 0x5A / 255, blue: 0x1F / 255, alpha: 1)
            func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }

            let stride = max(1, visible.count / 50)
            var i = 0
            while i < visible.count {
                let p = pt(visible[i].x, visible[i].y)
                let progress = CGFloat(i) / CGFloat(max(visible.count - 1, 1))
                let r = (2.5 + progress * 2.5) * unit
                cg.setFillColor(accent.withAlphaComponent(0.35 + progress * 0.65).cgColor)
                cg.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                i += stride
            }

            if let breakTime, let breakPoint, time >= breakTime {
                let p = pt(breakPoint.x, breakPoint.y)
                cg.setStrokeColor(accent.cgColor)
                cg.setLineWidth(2 * unit)
                cg.strokeEllipse(in: CGRect(x: p.x - 13 * unit, y: p.y - 13 * unit, width: 26 * unit, height: 26 * unit))
            }

            let c = pt(current.x, current.y)
            cg.setFillColor(UIColor.white.cgColor)
            cg.fillEllipse(in: CGRect(x: c.x - 9 * unit, y: c.y - 9 * unit, width: 18 * unit, height: 18 * unit))
            cg.setFillColor(accent.cgColor)
            cg.fillEllipse(in: CGRect(x: c.x - 6 * unit, y: c.y - 6 * unit, width: 12 * unit, height: 12 * unit))

            drawTag(String(format: "%.1f MPH", speed), at: CGPoint(x: c.x, y: c.y - 80 * unit), unit: unit, fill: accent, text: .white)
            if depth > 0.5 {
                drawTag(String(format: "Depth %.1f yds", depth), at: CGPoint(x: c.x, y: c.y + 26 * unit), unit: unit * 0.8, fill: UIColor.white.withAlphaComponent(0.92), text: .black)
            }
            drawTag("GAMEFILM TELEMETRY", at: CGPoint(x: 90 * unit, y: 24 * unit), unit: unit * 0.65, fill: UIColor.black.withAlphaComponent(0.6), text: .white)
        }
        return image.cgImage
    }

    private static func drawTag(_ string: String, at center: CGPoint, unit: CGFloat, fill: UIColor, text: UIColor) {
        let font = UIFont.systemFont(ofSize: 14 * unit, weight: .bold)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: text]
        let textSize = (string as NSString).size(withAttributes: attributes)
        let rect = CGRect(
            x: center.x - textSize.width / 2 - 12 * unit, y: center.y - textSize.height / 2 - 7 * unit,
            width: textSize.width + 24 * unit, height: textSize.height + 14 * unit
        )
        fill.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: rect.height / 2).fill()
        (string as NSString).draw(at: CGPoint(x: rect.minX + 12 * unit, y: rect.minY + 7 * unit), withAttributes: attributes)
    }
}
