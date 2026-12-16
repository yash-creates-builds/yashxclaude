import SwiftUI
import PhotoStudio

/// Decodes stored image data off the main thread and keeps small versions in memory for smooth grids.
/// NSCache is thread-safe, which is why this type can be shared across tasks.
final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() { cache.countLimit = 200 }

    func removeAll() { cache.removeAllObjects() }

    func cached(key: String, maxDimension: CGFloat) -> UIImage? {
        cache.object(forKey: Self.cacheKey(key, maxDimension))
    }

    /// Returns a downsampled image, decoding in the background on a cache miss.
    func image(for data: Data?, key: String, maxDimension: CGFloat) async -> UIImage? {
        guard let data else { return nil }
        if let cached = cached(key: key, maxDimension: maxDimension) { return cached }
        let image = await Task.detached(priority: .userInitiated) {
            ImageTools.thumbnail(from: data, maxDimension: maxDimension)
        }.value
        if let image { cache.setObject(image, forKey: Self.cacheKey(key, maxDimension)) }
        return image
    }

    private static func cacheKey(_ key: String, _ maxDimension: CGFloat) -> NSString {
        "\(key)-\(Int(maxDimension))" as NSString
    }
}

extension JewelItem {
    var imageStamp: String { "\(uuid.uuidString)-\(Int(updatedAt.timeIntervalSince1970))" }
}

/// The studio tile for a saved piece. Images load in the background, so scrolling never stutters.
struct ItemStudioTile: View {
    let item: JewelItem
    var maxDimension: CGFloat = 600
    var shimmer = false
    @State private var cutout: UIImage?
    @State private var photo: UIImage?

    var body: some View {
        StudioTile(cutout: cutout, photo: photo, tileIndex: item.tileIndex,
                   placeholder: item.type.illustration, shimmer: shimmer)
            .task(id: item.imageStamp) {
                let stamp = item.imageStamp
                async let cut = ImageCache.shared.image(for: item.cutoutData, key: "cut-\(stamp)", maxDimension: maxDimension)
                async let pic = ImageCache.shared.image(for: item.cutoutData == nil ? item.photoData : nil,
                                                       key: "photo-\(stamp)", maxDimension: maxDimension)
                (cutout, photo) = await (cut, pic)
            }
    }
}

/// One bill page as a paper card, decoded in the background.
struct BillPageThumbnail: View {
    let page: BillPage
    var rotation: Double
    var label: Text
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                BillPaperCard(image: image, rotation: rotation, label: label)
            } else {
                Rectangle().fill(Color.paper).overlay(ProgressView())
            }
        }
        .task(id: page.uuid) {
            image = await ImageCache.shared.image(for: page.imageData, key: "bill-\(page.uuid.uuidString)", maxDimension: 600)
        }
    }
}
