import Foundation
import JewelCore
import ValuationEngine

/// What we know about a bill (from the parser or the user's form).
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
    public var totalAmount: Double?
    public var huid: String?
    public var billDate: Date?
    /// The shop's own published rate for this purity, printed on the same bill ("Standard Rate…").
    public var publishedRate: Double?

    public init(itemType: JewelleryType? = nil, purity: Purity? = nil, grossWeight: Double? = nil,
                stoneWeight: Double? = nil, netWeight: Double? = nil, billRatePerGram: Double? = nil,
                goldValue: Double? = nil, makingCharges: Double? = nil, makingPercent: Double? = nil,
                wastageAmount: Double? = nil, wastagePercent: Double? = nil, stoneCharges: Double? = nil,
                gstAmount: Double? = nil, totalAmount: Double? = nil, huid: String? = nil, billDate: Date? = nil,
                publishedRate: Double? = nil) {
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
    }
}

/// Today's market reference used for the rate check.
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
    /// We couldn't check — some numbers are missing.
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
    case netWeightMissing

    case rateOK(bill: Double, market: Double)
    case rateHigh(bill: Double, market: Double, percentAbove: Double)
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

    case huidOK(code: String)
    case huidLooksWrong(code: String)
    case huidMissing
    /// Gold coins and bars usually don't carry a HUID on the bill.
    case huidNotNeededForCoin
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
    /// Allowed rounding difference for maths checks (fraction of the expected amount).
    public var mathsFraction = 0.01
    /// …or this many rupees, whichever is larger.
    public var mathsRupees = 50.0
    public var weightGrams = 0.02
    /// Bill rate may be this much above the market rate before we suggest asking.
    public var rateAbovePercent = 3.0
    /// Rate comparison only makes sense for bills this recent.
    public var rateMaxAgeDays = 7
    public var gstExpected: ClosedRange<Double> = 2.7...3.6

    public init() {}

    /// Typical making + wastage range (% of gold value) by jewellery type.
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

    func close(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) <= max(abs(b) * tolerances.mathsFraction, tolerances.mathsRupees)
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
        let expected = gold + (makingAmount(f, gold: gold) ?? 0) + (wastage(f, gold: gold) ?? 0)
            + (f.stoneCharges ?? 0) + (f.gstAmount ?? 0)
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
            if let stone = f.stoneWeight, stone > 0, abs((gross - stone) - net) > tolerances.weightGrams {
                return CheckResult(kind: .netWeight, status: .ask,
                                   detail: .netWeightMismatch(gross: gross, stone: stone, net: net))
            }
        }
        return CheckResult(kind: .netWeight, status: .fine, detail: .netWeightOK(net: net))
    }

    func checkRate(_ f: BillFacts, market: MarketReference?) -> CheckResult {
        // Best reference: the rate the shop itself printed on this bill (works for bills of any age).
        if let published = f.publishedRate, published > 0 {
            let billRate = f.billRatePerGram ?? published
            let above = (billRate - published) / published * 100
            if above > tolerances.rateAbovePercent {
                return CheckResult(kind: .rate, status: .ask,
                                   detail: .rateAbovePublished(bill: billRate, published: published, percentAbove: above))
            }
            return CheckResult(kind: .rate, status: .fine, detail: .rateMatchesPublished(bill: billRate, published: published))
        }
        guard let billRate = f.billRatePerGram, billRate > 0, let purity = f.purity, let market else {
            return CheckResult(kind: .rate, status: .notChecked, detail: .rateMissing)
        }
        if let billDate = f.billDate {
            let days = Calendar(identifier: .gregorian).dateComponents([.day], from: billDate, to: market.date).day ?? 0
            if abs(days) > tolerances.rateMaxAgeDays {
                return CheckResult(kind: .rate, status: .notChecked,
                                   detail: .rateFromOlderDate(bill: billRate, billDate: billDate))
            }
        }
        let marketRate = ValuationEngine.ratePerGram(for: purity, rate24k: market.rate24k)
        guard marketRate > 0 else {
            return CheckResult(kind: .rate, status: .notChecked, detail: .rateMissing)
        }
        let above = (billRate - marketRate) / marketRate * 100
        if above > tolerances.rateAbovePercent {
            return CheckResult(kind: .rate, status: .ask,
                               detail: .rateHigh(bill: billRate, market: marketRate, percentAbove: above))
        }
        return CheckResult(kind: .rate, status: .fine, detail: .rateOK(bill: billRate, market: marketRate))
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
        guard let gst = f.gstAmount, gst > 0 else {
            // Only flag a missing GST when we can see the rest of the bill.
            let status: CheckStatus = (f.totalAmount != nil) ? .ask : .notChecked
            return CheckResult(kind: .gst, status: status, detail: .gstMissing)
        }
        var taxable: Double?
        if let total = f.totalAmount, total > gst { taxable = total - gst }
        if taxable == nil, let gold = goldValue(f) {
            taxable = gold + (makingAmount(f, gold: gold) ?? 0) + (wastage(f, gold: gold) ?? 0) + (f.stoneCharges ?? 0)
        }
        guard let taxable, taxable > 0 else {
            return CheckResult(kind: .gst, status: .fine, detail: .gstOK(percent: 3))
        }
        let percent = gst / taxable * 100
        if tolerances.gstExpected.contains(percent) {
            return CheckResult(kind: .gst, status: .fine, detail: .gstOK(percent: percent))
        }
        return CheckResult(kind: .gst, status: .ask, detail: .gstUnusual(percent: percent))
    }

    func checkHUID(_ f: BillFacts) -> CheckResult {
        let code = (f.huid ?? "").trimmingCharacters(in: .whitespaces).uppercased()
        if code.isEmpty, f.itemType == .coin {
            return CheckResult(kind: .huid, status: .notChecked, detail: .huidNotNeededForCoin)
        }
        guard !code.isEmpty else {
            return CheckResult(kind: .huid, status: .ask, detail: .huidMissing)
        }
        let valid = code.count == 6 && code.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
        if valid {
            return CheckResult(kind: .huid, status: .fine, detail: .huidOK(code: code))
        }
        return CheckResult(kind: .huid, status: .ask, detail: .huidLooksWrong(code: code))
    }
}
