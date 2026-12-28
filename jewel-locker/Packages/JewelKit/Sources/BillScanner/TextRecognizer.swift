#if os(iOS)
import UIKit
import Vision
import CoreImage

/// On-device text recognition (Vision). Nothing leaves the phone.
///
/// Returns one string per *printed row*: Vision gives separate boxes for "Net Wt" and "12.350 g"
/// even when they sit on the same row, so we join boxes that share a baseline (see `RowAssembler`).
/// The BillParser relies on this.
public enum TextRecognizer {
    /// Bill vocabulary. Vision only uses custom words when language correction is on; we keep correction off
    /// (it "fixes" numbers), so these mainly help if a caller enables it.
    public static let billWords = ["CGST", "SGST", "IGST", "UTGST", "HUID", "BIS", "KDM", "916", "22K", "24K", "18K",
                                   "Gross", "Net", "Wt", "Making", "Wastage", "Hallmark", "Hallmarking", "GSTIN"]

    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    public static func recognizeLines(in images: [UIImage]) async throws -> [String] {
        var all: [String] = []
        for image in images {
            try Task.checkCancellation()
            all += try await recognizeLines(in: image)
        }
        return all
    }

    public static func recognizeLines(in image: UIImage) async throws -> [String] {
        try Task.checkCancellation()
        guard let source = Self.makeCGImage(image) else { return [] }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        let lines = try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            // Pin the model so results don't change silently with OS updates (revision 3 = iOS 16+).
            request.revision = VNRecognizeTextRequestRevision3
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.customWords = TextRecognizer.billWords
            request.recognitionLanguages = ["en-US"]
            request.minimumTextHeight = 0.008
            let handler = VNImageRequestHandler(cgImage: source, orientation: orientation, options: [:])
            try handler.perform([request])
            let observations = request.results ?? []
            return RowAssembler.rows(observations.compactMap { observation in
                observation.topCandidates(1).first.map { RowAssembler.Piece(text: $0.string, box: observation.boundingBox) }
            })
        }.value
        try Task.checkCancellation()
        return lines
    }

    /// Works for CGImage-backed and CIImage-backed UIImages.
    static func makeCGImage(_ image: UIImage) -> CGImage? {
        if let cg = image.cgImage { return cg }
        if let ci = image.ciImage { return ciContext.createCGImage(ci, from: ci.extent) }
        return nil
    }

    /// Kept for source compatibility; see `RowAssembler.rows`.
    static func assembleRows(_ pieces: [(text: String, box: CGRect)]) -> [String] {
        RowAssembler.rows(pieces.map { RowAssembler.Piece(text: $0.text, box: $0.box) })
    }
}

extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
#endif
