#if os(iOS)
import UIKit
import Vision

/// On-device text recognition (Vision). Nothing leaves the phone.
///
/// Returns one string per *printed row*: Vision gives separate boxes for "Net Wt" and "12.350 g"
/// even when they sit on the same row, so we join boxes that share a baseline. The BillParser relies on this.
public enum TextRecognizer {
    public static func recognizeLines(in images: [UIImage]) async throws -> [String] {
        var all: [String] = []
        for image in images {
            all += try await recognizeLines(in: image)
        }
        return all
    }

    public static func recognizeLines(in image: UIImage) async throws -> [String] {
        guard let cgImage = image.cgImage else { return [] }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        return try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.recognitionLanguages = ["en-US"]
            request.minimumTextHeight = 0.008
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            try handler.perform([request])
            let observations = request.results ?? []
            return TextRecognizer.assembleRows(observations.compactMap { observation in
                observation.topCandidates(1).first.map { (text: $0.string, box: observation.boundingBox) }
            })
        }.value
    }

    /// Groups text boxes into rows (top → bottom), each row read left → right.
    static func assembleRows(_ pieces: [(text: String, box: CGRect)]) -> [String] {
        // Vision's coordinates: origin bottom-left, normalised 0…1.
        let sorted = pieces.sorted { $0.box.midY > $1.box.midY }
        var rows: [[(text: String, box: CGRect)]] = []
        for piece in sorted {
            if let lastIndex = rows.indices.last,
               let reference = rows[lastIndex].first,
               abs(reference.box.midY - piece.box.midY) < max(reference.box.height, piece.box.height) * 0.5 {
                rows[lastIndex].append(piece)
            } else {
                rows.append([piece])
            }
        }
        return rows.map { row in
            row.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "  ")
        }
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
