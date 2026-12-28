import SwiftUI
import JewelCore
import BillChecker

/// Plain, friendly words for each check. Kept short so elders can read them quickly.
enum BillCheckText {
    static func title(_ kind: CheckKind) -> LocalizedStringKey {
        switch kind {
        case .maths: "The maths"
        case .netWeight: "Gold weight"
        case .rate: "Gold rate"
        case .making: "Making charges"
        case .gst: "GST"
        case .huid: "HUID hallmark code"
        }
    }

    static func message(_ detail: CheckDetail) -> String {
        let money = IndianMoney.full
        switch detail {
        case .mathsOK:
            return String(localized: "Gold value, charges and GST add up to the bill total.")
        case .goldValueMismatch(let expected, let billed):
            return String(localized: "Weight × rate comes to \(money(expected, false)), but the bill shows \(money(billed, false)) for gold.")
        case .totalMismatch(let expected, let billed):
            return String(localized: "The parts add up to \(money(expected, false)), but the total says \(money(billed, false)). There may be a discount or another charge.")
        case .mathsMissing:
            return String(localized: "Add the gold value (or rate) and the bill total to check the maths.")

        case .netWeightOK(let net):
            return String(localized: "Net gold weight is \(WeightFormat.grams(net)).")
        case .netWeightMismatch(let gross, let stone, let net):
            return String(localized: "Gross \(WeightFormat.grams(gross)) minus stones \(WeightFormat.grams(stone)) should be \(WeightFormat.grams(gross - stone)), but the bill says \(WeightFormat.grams(net)).")
        case .netMoreThanGross(let gross, let net):
            return String(localized: "Net weight (\(WeightFormat.grams(net))) is more than the gross weight (\(WeightFormat.grams(gross))).")
        case .netWeightMissing:
            return String(localized: "Add the net gold weight from the bill.")
        case .stoneWeightNotShown(let gross, let net):
            return String(localized: "Gross \(WeightFormat.grams(gross)) and net \(WeightFormat.grams(net)) differ, but the bill doesn't say what the difference is (stones, beads or thread).")

        case .rateOK(let bill, let market):
            return String(localized: "Bill rate \(money(bill, false))/gm is close to today's market rate of \(money(market, false))/gm.")
        case .rateHigh(let bill, let market, let percent):
            return String(localized: "Bill rate \(money(bill, false))/gm is \(PercentFormat.percent(percent)) above today's market rate of \(money(market, false))/gm.")
        case .rateFromOlderDate(_, let date):
            return String(localized: "This bill is from \(Formatters.day(date)), so we can't compare its rate with today's.")
        case .rateMissing:
            return String(localized: "Add the gold rate per gram from the bill (and today's rate) to compare.")
        case .rateMatchesPublished(let bill, let published):
            return String(localized: "Bill rate \(money(bill, false))/gm matches the shop's own rate printed on the bill (\(money(published, false))/gm).")
        case .rateAbovePublished(let bill, let published, let percent):
            return String(localized: "Bill rate \(money(bill, false))/gm is \(PercentFormat.percent(percent)) above the shop's own rate printed on the bill (\(money(published, false))/gm).")

        case .makingOK(let percent, let typical):
            return String(localized: "Making + wastage is \(PercentFormat.percent(percent)) of the gold value. Usual for this piece: \(PercentFormat.percent(typical.lowerBound, decimals: 0))–\(PercentFormat.percent(typical.upperBound, decimals: 0)).")
        case .makingHigh(let percent, let typical):
            return String(localized: "Making + wastage is \(PercentFormat.percent(percent)) of the gold value. Usual for this piece is up to \(PercentFormat.percent(typical.upperBound, decimals: 0)). Fine work can cost more.")
        case .makingMissing:
            return String(localized: "Add making charges (₹ or %) to compare with the usual range.")

        case .gstOK(let percent):
            return String(localized: "GST is \(PercentFormat.percent(percent)) — jewellery GST is 3%.")
        case .gstUnusual(let percent):
            return String(localized: "GST works out to \(PercentFormat.percent(percent)). Jewellery GST is usually 3%.")
        case .gstMissing:
            return String(localized: "We couldn't find GST on this bill. A proper GST bill helps when you sell or claim insurance.")
        case .taxBeforeGST(let percent):
            if let percent {
                return String(localized: "This bill is from before GST (July 2017). It shows \(PercentFormat.percent(percent)) tax, which was normal then.")
            }
            return String(localized: "This bill is from before GST (July 2017), so it has VAT or sales tax instead.")

        case .huidOK(let code):
            return String(localized: "HUID \(code) is on the bill. You can verify it in the BIS CARE app.")
        case .huidLooksWrong(let code):
            return String(localized: "“\(code)” doesn't look like a 6-character HUID.")
        case .huidNotNeededForCoin:
            return String(localized: "Gold coins and bars usually don't have a HUID on the bill. Check the hallmark stamped on the coin's pack.")
        case .huidMissing:
            return String(localized: "No HUID found. Since 2021 most hallmarked gold has a 6-character HUID. Older bills may not have one.")
        case .huidNotNeededUnder2g:
            return String(localized: "Pieces under 2 grams don't need a HUID.")
        case .huidNotRequiredThen(let date):
            return String(localized: "This bill is from \(Formatters.day(date)), before HUID became compulsory (April 2023).")
        case .huidNotCheckedNoDate:
            return String(localized: "Add the bill date to check whether a HUID was needed.")
        }
    }

    /// A polite question the user can ask, for the "ask" results.
    static func question(_ detail: CheckDetail) -> String? {
        switch detail {
        case .goldValueMismatch, .totalMismatch:
            return String(localized: "Could you show me how the total was calculated?")
        case .netWeightMismatch, .netMoreThanGross, .stoneWeightNotShown:
            return String(localized: "Could you weigh it again and show me the net gold weight?")
        case .rateHigh, .rateAbovePublished:
            return String(localized: "What gold rate did you use today?")
        case .makingHigh:
            return String(localized: "Can you explain the making charges? Is there any discount?")
        case .gstUnusual, .gstMissing:
            return String(localized: "Can I please have a GST bill?")
        case .huidMissing, .huidLooksWrong:
            return String(localized: "What is the HUID number for this piece?")
        default:
            return nil
        }
    }
}
