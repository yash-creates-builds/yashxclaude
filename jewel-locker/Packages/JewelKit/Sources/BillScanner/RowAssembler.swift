import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Groups recognised text boxes into printed rows. Pure geometry, so it is unit-tested on every platform.
///
/// Coordinates are Vision's: normalised 0…1, origin bottom-left.
/// 1. Estimate the page skew from boxes that sit next to each other (median slope, clamped to ±10°).
/// 2. De-skew every box's centre, then sort top → bottom.
/// 3. Add a box to the current row while it's within half a line-height of the row's *running median* baseline
///    (not just its first box), so long rows and slightly tilted photos stay together.
public enum RowAssembler {
    public struct Piece: Sendable, Equatable {
        public var text: String
        public var box: CGRect
        public init(text: String, box: CGRect) {
            self.text = text
            self.box = box
        }
    }

    public static func rows(_ pieces: [Piece], separator: String = "  ") -> [String] {
        guard !pieces.isEmpty else { return [] }
        let slope = estimatedSlope(pieces)
        func deskewedY(_ p: Piece) -> CGFloat { p.box.midY - slope * p.box.midX }

        let sorted = pieces.sorted { deskewedY($0) > deskewedY($1) }
        var rows: [[Piece]] = []
        var baselines: [[CGFloat]] = []
        for piece in sorted {
            let y = deskewedY(piece)
            if let last = rows.indices.last {
                let baseline = median(baselines[last])
                let height = max(median(rows[last].map(\.box.height)), piece.box.height)
                if abs(baseline - y) < height * 0.5 {
                    rows[last].append(piece)
                    baselines[last].append(y)
                    continue
                }
            }
            rows.append([piece])
            baselines.append([y])
        }
        return rows.map { row in
            row.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: separator)
        }
    }

    /// Median slope (dy/dx) between horizontally neighbouring boxes of similar height that roughly share a line.
    static func estimatedSlope(_ pieces: [Piece]) -> CGFloat {
        guard pieces.count >= 2 else { return 0 }
        let byX = pieces.sorted { $0.box.minX < $1.box.minX }
        var slopes: [CGFloat] = []
        let maxSlope: CGFloat = 0.18 // ≈ 10°
        for (i, a) in byX.enumerated() {
            // Nearest box to the right whose centre is within ~1.5 line heights vertically.
            for b in byX[(i + 1)...] {
                let dx = b.box.midX - a.box.midX
                guard dx > max(a.box.width, b.box.width) * 0.5 else { continue }
                let height = max(a.box.height, b.box.height)
                let dy = b.box.midY - a.box.midY
                guard abs(dy) < height * 1.5, abs(dy / dx) < maxSlope else { continue }
                slopes.append(dy / dx)
                break
            }
        }
        guard slopes.count >= 3 else { return 0 }
        return median(slopes)
    }

    static func median(_ values: [CGFloat]) -> CGFloat {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count % 2 == 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }
}
