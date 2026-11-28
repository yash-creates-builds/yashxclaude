import UIKit
import PhotoStudio

/// Keeps the original photo and makes the Vision cut-out for the studio tile.
enum PhotoProcessor {
    struct Result {
        var photo: Data?
        var cutout: Data?
    }

    static func process(_ image: UIImage) async -> Result {
        let photo = ImageTools.jpegData(image)
        // Cut-out is best-effort: the Simulator and some photos can't be lifted → we show the photo itself.
        let cutout = try? await SubjectLifter.liftSubject(from: image)
        return Result(photo: photo, cutout: cutout.flatMap { ImageTools.pngData($0) })
    }

    static func billData(_ image: UIImage) -> Data? {
        ImageTools.jpegData(image, maxDimension: 2400, quality: 0.75)
    }
}
