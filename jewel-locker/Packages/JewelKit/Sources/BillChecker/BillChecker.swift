import Foundation
import JewelCore
import ValuationEngine

/// What we know about a bill (from the parser or the user's form).
///
/// The item fields describe ONE piece. For a bill with several items, pass the other items' pre-tax amount in
/// `otherItemsAmount` so the total maths still add up; `gstAmount`, `totalAmount` and the adjustments are bill-wide.
public struct BillFacts: Sendable, Equatable {
    public var itemType: JewelleryType?
    public var purity: Purity?
    public var grossWeight: Double?
    public var stoneWeight: Double?
    public var netWeight: Double?
    public var billRatePerGram: Double?
    public var goldValue: Double?
    public var makingCharges: Double?
    public var makingPercent: Double?
    public var wastageAmount: Double?
    public var wastagePercent: Double?
    public var stoneCharges: Double?
    public var gstAmount: Double?
    /// Final amount payable on the bill.
    public var totalAmount: Double?
    public var huid: String?
    public var billDate: Date?
    /// The shop's own published rate for this purity, printed on the same bill ("Standard Rate…").
    public var publishedRate: Double?
    /// Where `billRatePerGram` came from. `.publishedBoardRate` means it was copied from `publishedRate`, so the two
    /// are never compared. nil = unknown: treated as independent unless it equals `publishedRate` exactly.
    public var billRateSource: RateProvenance?
    /// Discount given (reduces the taxable value).
    public var discount: Double?
    /// Old gold taken in exchange (reduces the amount payable after GST).
    public var oldGoldExchange: Double?
    public var hallmarkingCharges: Double?
    public var otherCharges: Double?
    /// Round-off on the final amount, with its sign (−0.36 / +0.64).
    public var roundOff: Double?
    /// Pre-tax value of the *other* items on the same bill (multi-item bills).
    public var otherItemsAmount: Double?

    public init(itemType: JewelleryType? = nil, purity: Purity? = nil, grossWeight: Double? = nil,
                stoneWeight: Double? = nil, netWeight: Double? = nil, billRatePerGram: Double? = nil,
                goldValue: Double? = nil, makingCharges: Double? = nil, makingPercent: Double? = nil,
                wastageAmount: Double? = nil, wastagePercent: Double? = nil, stoneCharges: Double? = nil,
                gstAmount: Double? = nil, totalAmount: Double? = nil, huid: String? = nil, billDate: Date? = nil,
                publishedRate: Double? = nil, billRateSource: RateProvenance? = nil, discount: Double? = nil,
                oldGoldExchange: Double? = nil, hallmarkingCharges: Double? = nil, otherCharges: Double? = nil,
                roundOff: Double? = nil, otherItemsAmount: Double? = nil) {
        self.itemType = itemType
        self.purity = purity
        self.grossWeight = grossWeight
        self.stoneWeight = stoneWeight
        self.netWeight = netWeight
        self.billRatePerGram = billRatePerGram
        self.goldValue = goldValue
        self.makingCharges = makingCharges
        self.makingPercent = makingPercent
        self.wastageAmount = wastageAmount
        self.wastagePercent = wastagePercent
        self.stoneCharges = stoneCharges
        self.gstAmount = gstAmount
        self.totalAmount = totalAmount
        self.huid = huid
        self.billDate = billDate
        self.publishedRate = publishedRate
        self.billRateSource = billRateSource
        self.discount = discount
        self.oldGoldExchange = oldGoldExchange
        self.hallmarkingCharges = hallmarkingCharges
        self.otherCharges = otherCharges
        self.roundOff = roundOff
        self.otherItemsAmount = otherItemsAmount
    }
}

/// A market reference rate (999 / 24K per gram) and the IST calendar day it is for.
/// The rate check only runs when the bill is from that same day.
public struct MarketReference: Sendable, Equatable {
    public var rate24k: Double
    public var date: Date
    public init(rate24k: Double, date: Date) {
        self.rate24k = rate24k
        self.date = date
    }
}

public enum CheckKind: String, CaseIterable, Sendable {
    case maths, netWeight, rate, making, gst, huid
}

public enum CheckStatus: Sendable, Equatable {
    /// Looks right.
    case fine
    /// Worth a polite question to the jeweller.
    case ask
    /// We couldn't check — some numbers are missing, or the rule didn't apply then.
    case notChecked
}

/// Structured result. The app turns each case into friendly, localised words.
public enum CheckDetail: Sendable, Equatable {
    case mathsOK
    case goldValueMismatch(expected: Double, billed: Double)
    case totalMismatch(expected: Double, billed: Double)
    case mathsMissing

    case netWeightOK(net: Double)
    case netWeightMismatch(gross: Double, stone: Double, net: Double)
    case netMoreThanGross(gross: Double, net: Double)
    /// Net is clearly below gross but the bill shows no stone weight — ask what the difference is.
    case stoneWeightNotShown(gross: Double, net: Double)
    case netWeightMissing

    case rateOK(bill: Double, market: Double)
    case rateHigh(bill: Double, market: Double, percentAbove: Double)
    /// The bill is from another day than the market rate we have, so they can't be compared.
    case rateFromOlderDate(bill: Double, billDate: Date)
    case rateMissing
    /// Bill rate equals (or is close to) the rate the shop printed on the same bill.
    case rateMatchesPublished(bill: Double, published: Double)
    case rateAbovePublished(bill: Double, published: Double, percentAbove: Double)

    case makingOK(percent: Double, typical: ClosedRange<Double>)
    case makingHigh(percent: Double, typical: ClosedRange<Double>)
    case makingMissing

    case gstOK(percent: Double)
    case gstUnusual(percent: Double)
    case gstMissing
    /// Bill dated before GST (1 July 2017): VAT (~1%) applied then, so GST isn't expected.
    case taxBeforeGST(percent: Double?)

    case huidOK(code: String)
    case huidLooksWrong(code: String)
    case huidMissing
    /// Gold coins and bars usually don't carry a HUID on the bill.
    case huidNotNeededForCoin
    /// Pieces under 2 g are exempt from mandatory hallmarking.
    case huidNotNeededUnder2g
    /// Bought before 6-digit HUID hallmarking was mandatory (1 April 2023).
    case huidNotRequiredThen(billDate: Date)
    /// No HUID and no bill date — can't tell whether it was required.
    case huidNotCheckedNoDate
}

public struct CheckResult: Sendable, Equatable, Identifiable {
    public var kind: CheckKind
    public var status: CheckStatus
    public var detail: CheckDetail
    public var id: CheckKind { kind }
}

public enum BillVerdict: Sendable, Equatable {
    case looksFair
    case thingsToAsk(count: Int)
    case notEnoughInfo
}

public struct BillCheckReport: Sendable, Equatable {
    public var results: [CheckResult]
    public var askCount: Int { results.filter { $0.status == .ask }.count }
    public var fineCount: Int { results.filter { $0.status == .fine }.count }

    public var verdict: BillVerdict {
        if askCount > 0 { return .thingsToAsk(count: askCount) }
        return fineCount >= 2 ? .looksFair : .notEnoughInfo
    }

    /// The "ask" items first, then fine, then not-checked.
    public var ordered: [CheckResult] {
        func rank(_ s: CheckStatus) -> Int { s == .ask ? 0 : (s == .fine ? 1 : 2) }
        return results.sorted { rank($0.status) < rank($1.status) }
    }
}

public struct CheckTolerances: Sendable {
    /// Allowed difference for maths checks: the larger of this fraction of the expected amount…
    public var mathsFraction = 0.001
    /// …or this many rupees (covers rounding to the rupee and paise rounding on each tax line).
    public var mathsRupees = 10.0
    public var weightGrams = 0.02
    /// Net may be this much below gross (or this fraction of gross) with no stone weight shown before we ask.
    public var unexplainedWeightGrams = 0.05
    public var unexplainedWeightFraction = 0.02
    /// Bill rate may be this much above the shop's own printed board rate (rounding only).
    public var rateAbovePercent = 3.0
    /// Bill rate may be this much above the benchmark market rate. Retail board rates in India normally sit
    /// 0–3% above the benchmark (dealer premium, local costs; the benchmark excludes GST), so we only ask above this.
    public var rateAboveMarketPercent = 4.0
    /// Kept for source compatibility; the market comparison now requires the bill to be from the market rate's day.
    public var rateMaxAgeDays = 0
    public var gstExpected: ClosedRange<Double> = 2.7...3.6
    /// VAT on gold before GST was about 1% (1–1.2% in most states).
    public var vatExpected: ClosedRange<Double> = 0.5...2.5
    /// GST started on 1 July 2017.
    public var gstStart: Date = CheckTolerances.istDate(2017, 7, 1)
    /// 6-digit HUID hallmarking began on 1 July 2021 and became mandatory for every sale on 1 April 2023.
    public var huidIntroduced: Date = CheckTolerances.istDate(2021, 7, 1)
    public var huidMandatory: Date = CheckTolerances.istDate(2023, 4, 1)
    /// Jewellery under this net weight is exempt from mandatory hallmarking.
    public var hallmarkExemptBelowGrams = 2.0

    public init() {}

    /// Typical making + wastage range (% of gold value) by jewellery type, from published retail price lists
    /// (machine-made chains and coins at the low end, hand-made / antique / temple work at the high end).
    /// Only the upper bound triggers a question; being below the range is never flagged.
    public func typicalMaking(for type: JewelleryType?) -> ClosedRange<Double> {
        switch type {
        case .coin: return 0...6
        case .chain: return 4...12
        case .bangle, .bracelet, .anklet: return 6...15
        case .ring: return 8...16
        case .mangalsutra, .pendant: return 8...18
        case .earrings, .nosePin: return 10...20
        case .necklace: return 10...22
        case .other, .none: return 6...18
        }
    }

    static let ist: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata") ?? TimeZone(secondsFromGMT: 19_800)!
        return calendar
    }()

    static func istDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
        ist.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }
}

/// Runs friendly, non-accusing checks on a jewellery bill.
public struct BillChecker: Sendable {
    public var tolerances: CheckTolerances

    public init(tolerances: CheckTolerances = CheckTolerances()) {
        self.tolerances = tolerances
    }

    public func check(_ facts: BillFacts, market: MarketReference?) -> BillCheckReport {
        BillCheckReport(results: [
            checkMaths(facts),
            checkNetWeight(facts),
            checkRate(facts, market: market),
            checkMaking(facts),
            checkGST(facts),
            checkHUID(facts),
        ])
    }

    // MARK: - Individual checks

    /// Compares money after rounding both sides to paise.
    func close(_ a: Double, _ b: Double) -> Bool {
        let difference = abs(MoneyRounding.paise(a) - MoneyRounding.paise(b))
        return difference <= max(abs(b) * tolerances.mathsFraction, tolerances.mathsRupees) + 0.000_1
    }

    /// Gold value the bill *should* show, if we can work it out.
    func goldValue(_ f: BillFacts) -> Double? {
        if let value = f.goldValue, value > 0 { return value }
        if let net = f.netWeight, let rate = f.billRatePerGram, net > 0, rate > 0 { return net * rate }
        return nil
    }

    func makingAmount(_ f: BillFacts, gold: Double?) -> Double? {
        if let amount = f.makingCharges { return amount }
        if let percent = f.makingPercent, let gold { return gold * percent / 100 }
        return nil
    }

    func wastage(_ f: BillFacts, gold: Double?) -> Double? {
        if let amount = f.wastageAmount { return amount }
        if let percent = f.wastagePercent, let gold { return gold * percent / 100 }
        return nil
    }

    /// Everything GST is charged on: items + charges − discount.
    func taxableValue(_ f: BillFacts, gold: Double) -> Double {
        gold + (makingAmount(f, gold: gold) ?? 0) + (wastage(f, gold: gold) ?? 0) + (f.stoneCharges ?? 0)
            + (f.hallmarkingCharges ?? 0) + (f.otherCharges ?? 0) + (f.otherItemsAmount ?? 0) - (f.discount ?? 0)
    }

    func checkMaths(_ f: BillFacts) -> CheckResult {
        if let net = f.netWeight, let rate = f.billRatePerGram, let billed = f.goldValue, net > 0, rate > 0 {
            let expected = net * rate
            if !close(billed, expected) {
                return CheckResult(kind: .maths, status: .ask, detail: .goldValueMismatch(expected: expected, billed: billed))
            }
        }
        guard let gold = goldValue(f), let total = f.totalAmount, total > 0 else {
            return CheckResult(kind: .maths, status: .notChecked, detail: .mathsMissing)
        }
        // total = taxable + GST − old-gold exchange ± round-off
        let expected = taxableValue(f, gold: gold) + (f.gstAmount ?? 0) - (f.oldGoldExchange ?? 0) + (f.roundOff ?? 0)
        if close(total, expected) {
            return CheckResult(kind: .maths, status: .fine, detail: .mathsOK)
        }
        return CheckResult(kind: .maths, status: .ask, detail: .totalMismatch(expected: expected, billed: total))
    }

    func checkNetWeight(_ f: BillFacts) -> CheckResult {
        guard let net = f.netWeight, net > 0 else {
            return CheckResult(kind: .netWeight, status: .notChecked, detail: .netWeightMissing)
        }
        if let gross = f.grossWeight, gross > 0 {
            if net > gross + tolerances.weightGrams {
                return CheckResult(kind: .netWeight, status: .ask, detail: .netMoreThanGross(gross: gross, net: net))
            }
            if let stone = f.stoneWeight, stone > 0 {
                if abs((gross - stone) - net) > tolerances.weightGrams {
                    return CheckResult(kind: .netWeight, status: .ask,
                                       detail: .netWeightMismatch(gross: gross, stone: stone, net: net))
                }
            } else if gross - net > max(tolerances.unexplainedWeightGrams, gross * tolerances.unexplainedWeightFraction) {
                return CheckResult(kind: .netWeight, status: .ask, detail: .stoneWeightNotShown(gross: gross, net: net))
            }
        }
        return CheckResult(kind: .netWeight, status: .fine, detail: .netWeightOK(net: net))
    }

    /// The bill's rate, but only if it was read independently of the published board rate.
    /// Falls back to the rate implied by the bill's own gold value ÷ net weight.
    func independentBillRate(_ f: BillFacts) -> Double? {
        if let rate = f.billRatePerGram, rate > 0 {
            let copied: Bool
            if let source = f.billRateSource {
                copied = !source.isIndependentOfPublishedRate
            } else if let published = f.publishedRate {
                copied = abs(rate - published) < 0.005 // unknown source and identical: can't tell, don't self-compare
            } else {
                copied = false
            }
            if !copied { return rate }
        }
        if let gold = f.goldValue, let net = f.netWeight, gold > 0, net > 0 { return gold / net }
        return nil
    }

    func checkRate(_ f: BillFacts, market: MarketReference?) -> CheckResult {
        let billRate = independentBillRate(f)
        // Best reference: the rate the shop itself printed on this bill (works for bills of any age).
        if let published = f.publishedRate, published > 0, let billRate {
            let above = (billRate - published) / published * 100
            if above > tolerances.rateAbovePercent {
                return CheckResult(kind: .rate, status: .ask,
                                   detail: .rateAbovePublished(bill: billRate, published: published, percentAbove: above))
            }
            return CheckResult(kind: .rate, status: .fine, detail: .rateMatchesPublished(bill: billRate, published: published))
        }
        // Otherwise compare what the shop charged (its own rate, or its board rate) with the market — same day only.
        guard let charged = billRate ?? f.publishedRate ?? f.billRatePerGram, charged > 0,
              let purity = f.purity, let market else {
            return CheckResult(kind: .rate, status: .notChecked, detail: .rateMissing)
        }
        guard let billDate = f.billDate else {
            return CheckResult(kind: .rate, status: .notChecked, detail: .rateMissing)
        }
        guard CheckTolerances.ist.isDate(billDate, inSameDayAs: market.date) else {
            return CheckResult(kind: .rate, status: .notChecked, detail: .rateFromOlderDate(bill: charged, billDate: billDate))
        }
        let marketRate = ValuationEngine.ratePerGram(for: purity, rate24k: market.rate24k)
        guard marketRate > 0 else {
            return CheckResult(kind: .rate, status: .notChecked, detail: .rateMissing)
        }
        let above = (charged - marketRate) / marketRate * 100
        if above > tolerances.rateAboveMarketPercent {
            return CheckResult(kind: .rate, status: .ask,
                               detail: .rateHigh(bill: charged, market: marketRate, percentAbove: above))
        }
        return CheckResult(kind: .rate, status: .fine, detail: .rateOK(bill: charged, market: marketRate))
    }

    func checkMaking(_ f: BillFacts) -> CheckResult {
        let typical = tolerances.typicalMaking(for: f.itemType)
        let gold = goldValue(f)
        var percent: Double?
        if let gold, gold > 0, let making = makingAmount(f, gold: gold) {
            percent = (making + (wastage(f, gold: gold) ?? 0)) / gold * 100
        } else if let makingPercent = f.makingPercent {
            percent = makingPercent + (f.wastagePercent ?? 0)
        }
        guard let percent else {
            return CheckResult(kind: .making, status: .notChecked, detail: .makingMissing)
        }
        if percent > typical.upperBound {
            return CheckResult(kind: .making, status: .ask, detail: .makingHigh(percent: percent, typical: typical))
        }
        return CheckResult(kind: .making, status: .fine, detail: .makingOK(percent: percent, typical: typical))
    }

    func checkGST(_ f: BillFacts) -> CheckResult {
        let beforeGST = f.billDate.map { $0 < tolerances.gstStart }
        var taxable: Double?
        if let total = f.totalAmount, let gst = f.gstAmount, total > gst {
            taxable = total - gst + (f.oldGoldExchange ?? 0) - (f.roundOff ?? 0)
        }
        if taxable == nil, let gold = goldValue(f) { taxable = taxableValue(f, gold: gold) }

        guard let gst = f.gstAmount, gst > 0 else {
            if beforeGST == true { return CheckResult(kind: .gst, status: .notChecked, detail: .taxBeforeGST(percent: nil)) }
            // Only flag a missing GST when we can see the rest of the bill and know it's from the GST era.
            let status: CheckStatus = (f.totalAmount != nil && beforeGST == false) ? .ask : .notChecked
            return CheckResult(kind: .gst, status: status, detail: .gstMissing)
        }
        guard let taxable, taxable > 0 else {
            return CheckResult(kind: .gst, status: .notChecked, detail: .gstMissing)
        }
        let percent = gst / taxable * 100
        switch beforeGST {
        case true?:
            let status: CheckStatus = tolerances.vatExpected.contains(percent) ? .fine : .notChecked
            return CheckResult(kind: .gst, status: status, detail: .taxBeforeGST(percent: percent))
        case false?:
            if tolerances.gstExpected.contains(percent) {
                return CheckResult(kind: .gst, status: .fine, detail: .gstOK(percent: percent))
            }
            return CheckResult(kind: .gst, status: .ask, detail: .gstUnusual(percent: percent))
        case nil:
            if tolerances.gstExpected.contains(percent) {
                return CheckResult(kind: .gst, status: .fine, detail: .gstOK(percent: percent))
            }
            if tolerances.vatExpected.contains(percent) {
                return CheckResult(kind: .gst, status: .notChecked, detail: .taxBeforeGST(percent: percent))
            }
            return CheckResult(kind: .gst, status: .ask, detail: .gstUnusual(percent: percent))
        }
    }

    func checkHUID(_ f: BillFacts) -> CheckResult {
        let code = (f.huid ?? "").trimmingCharacters(in: .whitespaces).uppercased()
        if !code.isEmpty {
            let valid = code.count == 6 && code.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
            if valid {
                return CheckResult(kind: .huid, status: .fine, detail: .huidOK(code: code))
            }
            return CheckResult(kind: .huid, status: .ask, detail: .huidLooksWrong(code: code))
        }
        if f.itemType == .coin {
            return CheckResult(kind: .huid, status: .notChecked, detail: .huidNotNeededForCoin)
        }
        if let weight = f.netWeight ?? f.grossWeight, weight > 0, weight < tolerances.hallmarkExemptBelowGrams {
            return CheckResult(kind: .huid, status: .notChecked, detail: .huidNotNeededUnder2g)
        }
        guard let billDate = f.billDate else {
            return CheckResult(kind: .huid, status: .notChecked, detail: .huidNotCheckedNoDate)
        }
        if billDate < tolerances.huidMandatory {
            return CheckResult(kind: .huid, status: .notChecked, detail: .huidNotRequiredThen(billDate: billDate))
        }
        return CheckResult(kind: .huid, status: .ask, detail: .huidMissing)
    }
}
