import Foundation

/// Where a bill's gold rate per gram came from. The bill checker only compares a rate against the shop's
/// published board rate when the two were read *independently* — otherwise it would compare a number with itself.
public enum RateProvenance: String, Codable, Sendable, Hashable {
    /// Printed against the item ("Rate 6,050/gm").
    case printedOnItem
    /// Worked out from the bill's own amounts (gold value ÷ net weight, or the table row's maths).
    case derivedFromAmounts
    /// Copied from the shop's "Standard / Board rate" line — NOT independent of `BillFacts.publishedRate`.
    case publishedBoardRate
    /// Typed or corrected by the user.
    case userEntered

    /// True when the rate can be checked against the published board rate.
    public var isIndependentOfPublishedRate: Bool { self != .publishedBoardRate }
}
