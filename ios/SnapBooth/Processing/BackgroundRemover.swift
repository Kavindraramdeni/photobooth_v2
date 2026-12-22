import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit
import Vision

enum VirtualBackdrop: String, CaseIterable, Identifiable {
    case none = "Original Background"
    case studioWhite = "Studio White"
    case midnight = "Midnight Studio"
    case neonPurple = "Neon Purple"
    case goldenGala = "Golden Gala"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .none: return "photo"
        case .studioWhite: return "sun.max.fill"
        case .midnight: return "moon.fill"
        case .neonPurple: return "sparkles"
        case .goldenGala: return "crown.fill"
        }
    }

    var uiColor: UIColor {
        switch self {
        case .none: return .clear
        case .studioWhite: return UIColor(white: 0.96, alpha: 1.0)
        case .midnight: return UIColor(red: 0.06, green: 0.06, blue: 0.11, alpha: 1.0)
        case .neonPurple: return UIColor(red: 0.36, green: 0.14, blue: 0.68, alpha: 1.0)
        case .goldenGala: return UIColor(red: 0.83, green: 0.68, blue: 0.22, alpha: 1.0)
        }
    }
}

/// On-device Apple Vision person segmentation & virtual green-screen background replacement.
/// 100% offline, zero API cost.
enum BackgroundRemover {
    private static let context = CIContext()

    static func replaceBackground(in image: UIImage, with backdrop: VirtualBackdrop) async -> UIImage {
        guard backdrop != .none, let cgImage = image.cgImage else { return image }

        return await Task.detached(priority: .userInitiated) {
            let request = VNGeneratePersonSegmentationRequest()
            request.qualityLevel = .balanced
            request.outputPixelFormat = kCVPixelFormatType_OneComponent8

            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
            do {
                try handler.perform([request])
            } catch {
                return image
            }

            guard let maskPixelBuffer = request.results?.first?.pixelBuffer else {
                return image
            }

            let originalCI = CIImage(cgImage: cgImage)
            var maskCI = CIImage(cvPixelBuffer: maskPixelBuffer)

            // Scale segmentation mask to match original image extent
            let scaleX = originalCI.extent.width / maskCI.extent.width
            let scaleY = originalCI.extent.height / maskCI.extent.height
            maskCI = maskCI.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))

            let backgroundCI = CIImage(color: CIColor(color: backdrop.uiColor))
                .cropped(to: originalCI.extent)

            let blend = CIFilter.blendWithMask()
            blend.inputImage = originalCI
            blend.backgroundImage = backgroundCI
            blend.maskImage = maskCI

            guard let outputCI = blend.outputImage,
                  let outputCG = context.createCGImage(outputCI, from: originalCI.extent) else {
                return image
            }

            return UIImage(cgImage: outputCG, scale: image.scale, orientation: image.imageOrientation)
        }.value
    }
}
