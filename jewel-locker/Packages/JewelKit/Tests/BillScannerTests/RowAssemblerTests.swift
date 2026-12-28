import XCTest
@testable import BillScanner

final class RowAssemblerTests: XCTestCase {
    func box(_ x: CGFloat, _ y: CGFloat, w: CGFloat = 0.1, h: CGFloat = 0.02) -> CGRect {
        CGRect(x: x, y: y - h / 2, width: w, height: h)
    }

    func testJoinsBoxesOnTheSameRowLeftToRight() {
        let rows = RowAssembler.rows([
            .init(text: "24.500", box: box(0.6, 0.80)),
            .init(text: "Net Wt", box: box(0.1, 0.801)),
            .init(text: "Gross Wt", box: box(0.1, 0.85)),
            .init(text: "25.350", box: box(0.6, 0.85)),
        ])
        XCTAssertEqual(rows, ["Gross Wt  25.350", "Net Wt  24.500"])
    }

    func testSkewedPhotoKeepsRowsTogether() {
        // Page tilted ~3°: each row climbs 0.05 across the page — more than half a line-height,
        // which used to split rows when compared with the first box only.
        let slope: CGFloat = 0.05
        var pieces: [RowAssembler.Piece] = []
        for (row, y) in [0.80, 0.74, 0.68].enumerated() {
            for (col, x) in [0.05, 0.30, 0.55, 0.80].enumerated() {
                pieces.append(.init(text: "r\(row)c\(col)", box: box(CGFloat(x), CGFloat(y) + slope * CGFloat(x))))
            }
        }
        let rows = RowAssembler.rows(pieces.shuffled())
        XCTAssertEqual(rows, ["r0c0  r0c1  r0c2  r0c3", "r1c0  r1c1  r1c2  r1c3", "r2c0  r2c1  r2c2  r2c3"])
    }
}
