#if os(iOS)
import SwiftUI
import VisionKit

/// SwiftUI wrapper around VisionKit's document camera (edge detection, auto-crop, multi-page).
public struct DocumentScannerView: UIViewControllerRepresentable {
    public var onFinish: ([UIImage]) -> Void
    public var onCancel: () -> Void

    public init(onFinish: @escaping ([UIImage]) -> Void, onCancel: @escaping () -> Void) {
        self.onFinish = onFinish
        self.onCancel = onCancel
    }

    /// False on the Simulator and very old devices — offer "Choose a photo of the bill" instead.
    public static var isSupported: Bool { VNDocumentCameraViewController.isSupported }

    public func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    public func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    public func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    public final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScannerView
        init(parent: DocumentScannerView) { self.parent = parent }

        public func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                                 didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            parent.onFinish(pages)
        }

        public func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        public func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                                 didFailWithError error: Error) {
            parent.onCancel()
        }
    }
}
#endif
