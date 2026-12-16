#if os(iOS)
import SwiftUI
import VisionKit

/// SwiftUI wrapper around VisionKit's document camera (edge detection, auto-crop, multi-page).
/// Pages are downsampled (longest side ≤ `maxPixelDimension`) before they are handed back,
/// so a 10-page scan doesn't hold hundreds of MB of full-resolution bitmaps.
public struct DocumentScannerView: UIViewControllerRepresentable {
    public var onFinish: ([UIImage]) -> Void
    public var onCancel: () -> Void
    /// Called when the camera fails. When nil, a failure is reported through `onCancel` (old behaviour).
    public var onError: ((Error) -> Void)?
    public var maxPixelDimension: CGFloat

    public init(onFinish: @escaping ([UIImage]) -> Void, onCancel: @escaping () -> Void,
                onError: ((Error) -> Void)? = nil, maxPixelDimension: CGFloat = 2400) {
        self.onFinish = onFinish
        self.onCancel = onCancel
        self.onError = onError
        self.maxPixelDimension = maxPixelDimension
    }

    /// False on the Simulator and very old devices — offer "Choose a photo of the bill" instead.
    public static var isSupported: Bool { VNDocumentCameraViewController.isSupported }

    public func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    public func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {
        // Keep the callbacks current when SwiftUI re-creates this struct with new closures.
        context.coordinator.parent = self
    }

    public func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    public final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        var parent: DocumentScannerView
        init(parent: DocumentScannerView) { self.parent = parent }

        public func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                                 didFinishWith scan: VNDocumentCameraScan) {
            let limit = parent.maxPixelDimension
            let pages = (0..<scan.pageCount).map { index in
                autoreleasepool { Self.downsampled(scan.imageOfPage(at: index), maxPixelDimension: limit) }
            }
            parent.onFinish(pages)
        }

        public func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        public func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                                 didFailWithError error: Error) {
            if let onError = parent.onError { onError(error) } else { parent.onCancel() }
        }

        static func downsampled(_ image: UIImage, maxPixelDimension: CGFloat) -> UIImage {
            let pixelWidth = image.size.width * image.scale
            let pixelHeight = image.size.height * image.scale
            let longest = max(pixelWidth, pixelHeight)
            guard longest > maxPixelDimension, longest > 0 else { return image }
            let factor = maxPixelDimension / longest
            let target = CGSize(width: (pixelWidth * factor).rounded(), height: (pixelHeight * factor).rounded())
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            format.opaque = true
            return UIGraphicsImageRenderer(size: target, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: target))
            }
        }
    }
}
#endif
