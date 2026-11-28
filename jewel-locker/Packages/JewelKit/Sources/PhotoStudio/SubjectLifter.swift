#if os(iOS)
import UIKit
import Vision
import CoreImage
import ImageIO

/// Cuts the jewellery out of a photo (iOS 17 foreground instance mask), so it can sit on a light-blue studio tile.
/// Runs on-device. The Simulator does not support this request — callers fall back to the original photo.
public enum SubjectLifter {
    public enum LiftError: Error { case noSubjectFound, unsupported }

    public static func liftSubject(from image: UIImage) async throws -> UIImage {
        let upright = ImageTools.normalized(image, maxDimension: 2048)
        guard let cgImage = upright.cgImage else { throw LiftError.unsupported }
        let result: CGImage = try await Task.detached(priority: .userInitiated) {
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try handler.perform([request])
            guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
                throw LiftError.noSubjectFound
            }
            let buffer = try observation.generateMaskedImage(
                ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: true
            )
            let ciImage = CIImage(cvPixelBuffer: buffer)
            let context = CIContext(options: nil)
            guard let output = context.createCGImage(ciImage, from: ciImage.extent) else {
                throw LiftError.unsupported
            }
            return output
        }.value
        return UIImage(cgImage: result)
    }
}

public enum ImageTools {
    /// Redraws an image upright (orientation .up) and no larger than `maxDimension`.
    public static func normalized(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        let scale = longest > maxDimension ? maxDimension / longest : 1
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        if scale == 1 && image.imageOrientation == .up { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// JPEG for photos/bills (smaller), PNG for cut-outs (keeps transparency).
    public static func jpegData(_ image: UIImage, maxDimension: CGFloat = 2048, quality: CGFloat = 0.8) -> Data? {
        normalized(image, maxDimension: maxDimension).jpegData(compressionQuality: quality)
    }

    public static func pngData(_ image: UIImage, maxDimension: CGFloat = 1400) -> Data? {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        let source = image
        let longest = max(source.size.width, source.size.height)
        let scale = longest > maxDimension ? maxDimension / longest : 1
        let target = CGSize(width: source.size.width * scale, height: source.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            source.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.pngData()
    }

    /// Small thumbnail for grids (decoded once, then cached by the app).
    public static func thumbnail(from data: Data, maxDimension: CGFloat) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        let thumbOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
        ] as CFDictionary
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions) else { return nil }
        return UIImage(cgImage: cg)
    }
}
#endif
