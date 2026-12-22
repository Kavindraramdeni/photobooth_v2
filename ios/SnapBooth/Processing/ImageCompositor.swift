import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

enum ImageCompositor {
    private static let context = CIContext()

    static func applyFilter(_ filter: BoothFilter, to image: UIImage) -> UIImage {
        guard filter != .natural, let ciInput = CIImage(image: image) else { return image }

        var output: CIImage = ciInput
        switch filter {
        case .natural:
            return image
        case .glamBW:
            let mono = CIFilter.photoEffectNoir()
            mono.inputImage = ciInput
            output = mono.outputImage ?? ciInput
        case .hollywoodGlow:
            let bloom = CIFilter.bloom()
            bloom.inputImage = ciInput
            bloom.intensity = 0.35
            bloom.radius = 8
            output = bloom.outputImage ?? ciInput
        case .goldenHour:
            let temp = CIFilter.temperatureAndTint()
            temp.inputImage = ciInput
            temp.neutral = CIVector(x: 7200, y: 0)
            temp.targetNeutral = CIVector(x: 5600, y: 0)
            output = temp.outputImage ?? ciInput
        case .vintageMatte:
            let fade = CIFilter.photoEffectFade()
            fade.inputImage = ciInput
            output = fade.outputImage ?? ciInput
        }

        guard let cgImage = context.createCGImage(output, from: ciInput.extent) else { return image }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    /// Renders either a branded single portrait or a 3-shot vertical photo strip on-device.
    static func composeOutput(
        shots: [UIImage],
        mode: CaptureMode,
        event: BoothEvent,
        includeWatermark: Bool
    ) -> UIImage {
        if mode == .strip && shots.count >= 2 {
            return renderStrip(shots: Array(shots.prefix(3)), event: event, includeWatermark: includeWatermark)
        }
        return renderSingle(image: shots.first ?? UIImage(), event: event, includeWatermark: includeWatermark)
    }

    private static func renderSingle(image: UIImage, event: BoothEvent, includeWatermark: Bool) -> UIImage {
        let canvasSize = CGSize(width: 1200, height: 1800)
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let photoRect = CGRect(x: 48, y: 48, width: canvasSize.width - 96, height: canvasSize.height - 260)
            drawAspectFill(image: image, in: photoRect)

            let title = event.branding?.eventName ?? event.name
            let subtitle = event.branding?.templateSubtitle ?? event.venue ?? "SnapBooth Studio"
            drawFooter(title: title, subtitle: subtitle, in: canvasSize, bottomHeight: 210, includeWatermark: includeWatermark)
        }
    }

    private static func renderStrip(shots: [UIImage], event: BoothEvent, includeWatermark: Bool) -> UIImage {
        let canvasSize = CGSize(width: 800, height: 2400)
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let margin: CGFloat = 40
            let slotHeight: CGFloat = 620
            let spacing: CGFloat = 28

            for (index, shot) in shots.enumerated() {
                let y = margin + CGFloat(index) * (slotHeight + spacing)
                let rect = CGRect(x: margin, y: y, width: canvasSize.width - margin * 2, height: slotHeight)
                drawAspectFill(image: shot, in: rect)
            }

            let title = event.branding?.eventName ?? event.name
            let subtitle = event.branding?.templateDate ?? "SnapBooth Studio"
            drawFooter(title: title, subtitle: subtitle, in: canvasSize, bottomHeight: 360, includeWatermark: includeWatermark)
        }
    }

    private static func drawAspectFill(image: UIImage, in rect: CGRect) {
        UIGraphicsGetCurrentContext()?.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: 16).addClip()

        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0 else {
            UIGraphicsGetCurrentContext()?.restoreGState()
            return
        }
        let scale = max(rect.width / imgSize.width, rect.height / imgSize.height)
        let drawSize = CGSize(width: imgSize.width * scale, height: imgSize.height * scale)
        let drawOrigin = CGPoint(
            x: rect.midX - drawSize.width / 2,
            y: rect.midY - drawSize.height / 2
        )
        image.draw(in: CGRect(origin: drawOrigin, size: drawSize))
        UIGraphicsGetCurrentContext()?.restoreGState()
    }

    private static func drawFooter(
        title: String,
        subtitle: String,
        in canvasSize: CGSize,
        bottomHeight: CGFloat,
        includeWatermark: Bool
    ) {
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 38, weight: .bold),
            .foregroundColor: UIColor.label
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 24, weight: .medium),
            .foregroundColor: UIColor.secondaryLabel
        ]
        let titleSize = (title as NSString).size(withAttributes: titleAttrs)
        let subSize = (subtitle as NSString).size(withAttributes: subAttrs)

        let centerY = canvasSize.height - bottomHeight / 2
        (title as NSString).draw(
            at: CGPoint(x: (canvasSize.width - titleSize.width) / 2, y: centerY - 28),
            withAttributes: titleAttrs
        )
        (subtitle as NSString).draw(
            at: CGPoint(x: (canvasSize.width - subSize.width) / 2, y: centerY + 18),
            withAttributes: subAttrs
        )

        if includeWatermark {
            let wm = "SNAPBOOTH FREE"
            let wmAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 16, weight: .semibold),
                .foregroundColor: UIColor.tertiaryLabel
            ]
            let wmSize = (wm as NSString).size(withAttributes: wmAttrs)
            (wm as NSString).draw(
                at: CGPoint(x: (canvasSize.width - wmSize.width) / 2, y: canvasSize.height - 34),
                withAttributes: wmAttrs
            )
        }
    }

    static func generateQRCode(from string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
