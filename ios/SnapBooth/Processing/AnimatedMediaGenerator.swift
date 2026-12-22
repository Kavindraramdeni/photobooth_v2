import CoreGraphics
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Pure on-device animated GIF and Boomerang encoder using ImageIO (zero external dependencies).
enum AnimatedMediaGenerator {
    /// Generates a looping animated GIF from captured frames.
    /// When `isBoomerang` is true, frames play forward then reverse (ping-pong loop).
    static func createGIFData(
        from images: [UIImage],
        frameDelay: Double = 0.22,
        isBoomerang: Bool = false,
        maxDimension: CGFloat = 960
    ) -> Data? {
        guard !images.isEmpty else { return nil }

        let resized = images.map { resize($0, maxDimension: maxDimension) }
        var sequence: [UIImage] = resized
        if isBoomerang && resized.count > 1 {
            let reverseTail = Array(resized.dropLast().dropFirst().reversed())
            sequence = resized + reverseTail + [resized.first!]
        }

        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.gif.identifier as CFString,
            sequence.count,
            nil
        ) else {
            return nil
        }

        let fileProperties: [String: Any] = [
            kCGImagePropertyGIFDictionary as String: [
                kCGImagePropertyGIFLoopCount as String: 0 // Infinite loop
            ]
        ]
        CGImageDestinationSetProperties(destination, fileProperties as CFDictionary)

        let frameProperties: [String: Any] = [
            kCGImagePropertyGIFDictionary as String: [
                kCGImagePropertyGIFDelayTime as String: frameDelay
            ]
        ]

        for frame in sequence {
            if let cgImage = frame.cgImage {
                CGImageDestinationAddImage(destination, cgImage, frameProperties as CFDictionary)
            }
        }

        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// Saves GIF data to a temporary file URL for AirDrop / Share Sheet export.
    static func writeTemporaryGIF(data: Data, prefix: String = "snapbooth") -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString).gif")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private static func resize(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }

        let scale = maxDimension / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
