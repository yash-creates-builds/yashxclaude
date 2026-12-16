import SwiftUI
import UIKit
import AVFoundation
import JewelCore

/// Plain camera for photographing jewellery (bills use the VisionKit document scanner instead).
/// If camera access was turned off, explains how to turn it back on instead of showing a black screen.
struct CameraPicker: View {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var status = AVCaptureDevice.authorizationStatus(for: .video)
    @Environment(\.openURL) private var openURL

    init(onImage: @escaping (UIImage) -> Void) { self.onImage = onImage }

    var body: some View {
        switch status {
        case .denied, .restricted:
            NavigationStack {
                VStack(spacing: 18) {
                    Image(systemName: "camera")
                        .font(.largeTitle.weight(.light))
                        .foregroundStyle(.sindoor)
                        .accessibilityHidden(true)
                    Text("Camera is turned off for \(Brand.appName)")
                        .font(JLFont.serif(24, .medium, relativeTo: .title2))
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.center)
                    Text("To take photos of your jewellery, allow camera access in Settings. You can also choose a photo you already have.")
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                        .multilineTextAlignment(.center)
                    if status == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                        Button("Open Settings") { openURL(url) }
                            .buttonStyle(.sindoor(.large))
                    }
                }
                .padding(Metrics.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.paper)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                }
            }
        case .notDetermined:
            Color.black
                .task {
                    _ = await AVCaptureDevice.requestAccess(for: .video)
                    status = AVCaptureDevice.authorizationStatus(for: .video)
                }
        default:
            ImagePickerRepresentable(onImage: onImage) { dismiss() }
        }
    }
}

private struct ImagePickerRepresentable: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    var onDone: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: ImagePickerRepresentable
        init(_ parent: ImagePickerRepresentable) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.onDone()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onDone()
        }
    }
}
