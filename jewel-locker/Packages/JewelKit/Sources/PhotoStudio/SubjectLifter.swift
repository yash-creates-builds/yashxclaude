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
            guard let output = ImageTools.ciContext.createCGImage(ciImage, from: ciImage.extent) else {
                throw LiftError.unsupported
            }
            return output
        }.value
        return UIImage(cgImage: result)
    }
}

public enum ImageTools {
    /// One shared Core Image context (they are expensive to create; CIContext is thread-safe).
    static let ciContext = CIContext(options: nil)

    /// Size in pixels (UIImage.size is in points).
    public static func pixelSize(of image: UIImage) -> CGSize {
        CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
    }

    /// Redraws an image upright (orientation .up) with its longest side no larger than `maxDimension` **pixels**.
    public static func normalized(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        render(image, maxDimension: maxDimension, opaque: false)
    }

    static func render(_ image: UIImage, maxDimension: CGFloat, opaque: Bool) -> UIImage {
        let pixels = pixelSize(of: image)
        let longest = max(pixels.width, pixels.height)
        let scale = longest > maxDimension && longest > 0 ? maxDimension / longest : 1
        if scale == 1 && image.imageOrientation == .up && image.cgImage != nil { return image }
        let target = CGSize(width: max(1, (pixels.width * scale).rounded()), height: max(1, (pixels.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = opaque
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// JPEG for photos/bills (smaller), PNG for cut-outs (keeps transparency).
    public static func jpegData(_ image: UIImage, maxDimension: CGFloat = 2048, quality: CGFloat = 0.8) -> Data? {
        render(image, maxDimension: maxDimension, opaque: true).jpegData(compressionQuality: quality)
    }

    public static func pngData(_ image: UIImage, maxDimension: CGFloat = 1400) -> Data? {
        render(image, maxDimension: maxDimension, opaque: false).pngData()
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
