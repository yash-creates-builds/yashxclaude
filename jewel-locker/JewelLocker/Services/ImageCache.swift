import UIKit
import PhotoStudio

/// Decodes stored image data once and keeps small versions in memory for smooth grids.
final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() { cache.countLimit = 200 }

    func image(for data: Data?, key: String, maxDimension: CGFloat) -> UIImage? {
        guard let data else { return nil }
        let cacheKey = "\(key)-\(Int(maxDimension))" as NSString
        if let cached = cache.object(forKey: cacheKey) { return cached }
        guard let image = ImageTools.thumbnail(from: data, maxDimension: maxDimension) else { return nil }
        cache.setObject(image, forKey: cacheKey)
        return image
    }
}

extension JewelItem {
    private var cacheStamp: String { "\(uuid.uuidString)-\(Int(updatedAt.timeIntervalSince1970))" }

    func cutoutImage(maxDimension: CGFloat = 600) -> UIImage? {
        ImageCache.shared.image(for: cutoutData, key: "cut-\(cacheStamp)", maxDimension: maxDimension)
    }

    func photoImage(maxDimension: CGFloat = 600) -> UIImage? {
        ImageCache.shared.image(for: photoData, key: "photo-\(cacheStamp)", maxDimension: maxDimension)
    }
}

extension BillPage {
    func image(maxDimension: CGFloat = 1400) -> UIImage? {
        ImageCache.shared.image(for: imageData, key: "bill-\(uuid.uuidString)", maxDimension: maxDimension)
    }
}
