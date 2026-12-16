import Foundation

/// Explicit rounding for money held as `Double`.
///
/// Amounts are kept as `Double` for API stability, but every *display* and every *comparison* goes
/// through these helpers, which round half-up (schoolbook rounding, like a bill) on the decimal
/// representation — so 1.005 rounds to 1.01, not 1.00 as binary floating point would.
public enum MoneyRounding {
    /// Rounds to `scale` decimal places, half away from zero, using the shortest decimal form of the Double.
    public static func rounded(_ amount: Double, scale: Int = 2) -> Double {
        guard amount.isFinite else { return amount }
        guard let decimal = decimal(amount, scale: scale) else { return amount }
        return NSDecimalNumber(decimal: decimal).doubleValue
    }

    /// Rounded to paise (2 places).
    public static func paise(_ amount: Double) -> Double { rounded(amount, scale: 2) }

    /// Rounded to whole rupees.
    public static func rupees(_ amount: Double) -> Double { rounded(amount, scale: 0) }

    /// `amount` as a `Decimal` rounded to `scale` places (nil for non-finite or astronomically large values).
    public static func decimal(_ amount: Double, scale: Int = 2) -> Decimal? {
        guard amount.isFinite, abs(amount) < 1e18 else { return nil }
        // `description` is the shortest text that round-trips, e.g. "1.005" — exactly what was typed/printed.
        guard var value = Decimal(string: amount.description, locale: Locale(identifier: "en_US_POSIX")) else {
            return nil
        }
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, .plain)
        return result
    }

    /// Digits of |amount| × 10^scale after rounding, e.g. (1250.5, 2) → "125050". Never traps.
    static func integerDigits(_ amount: Double, scale: Int) -> String {
        let absolute = abs(amount)
        if let decimal = decimal(absolute, scale: scale) {
            var shifted = decimal
            for _ in 0..<scale { shifted *= 10 }
            var whole = Decimal()
            NSDecimalRound(&whole, &shifted, 0, .plain)
            let text = whole.description
            if text.allSatisfy(\.isASCII), text.allSatisfy({ $0.isNumber }) { return text }
        }
        // Astronomical amounts: plain formatting is good enough and cannot overflow.
        return String(format: "%.0f", (absolute * pow(10, Double(scale))).rounded())
    }
}

/// Indian-style money formatting: ₹1,25,000 (full) and ₹1.25L / ₹2.4Cr (compact).
/// Digits stay Latin on purpose — that is how prices are written on Indian bills in every language.
/// Negative amounts always use the typographic minus "−" (U+2212) before the ₹ sign.
public enum IndianMoney {
    public static let symbol = "₹"
    public static let minus = "\u{2212}"

    /// "₹1,25,000" — rounded half-up to whole rupees. Pass `paise: true` for "₹1,25,000.50".
    public static func full(_ amount: Double, paise: Bool = false) -> String {
        guard amount.isFinite else { return symbol + "—" }
        let scale = paise ? 2 : 0
        let digits = MoneyRounding.integerDigits(amount, scale: scale)
        let isZero = digits.allSatisfy { $0 == "0" }
        var text: String
        if paise {
            let padded = String(repeating: "0", count: max(0, 3 - digits.count)) + digits
            text = groupedDigits(String(padded.dropLast(2))) + "." + padded.suffix(2)
        } else {
            text = groupedDigits(digits)
        }
        text = symbol + text
        return (amount < 0 && !isZero ? minus : "") + text
    }

    /// "₹1.25L", "₹2.4Cr", "₹85,000" (amounts under one lakh are shown in full).
    /// Rounds the same way as `full`, so ₹99,999.6 shows as "₹1L" (not "₹99,999" or "₹1,00,000").
    public static func compact(_ amount: Double) -> String {
        guard amount.isFinite else { return symbol + "—" }
        let parts = compactParts(amount)
        guard let unit = parts.unit else { return full(amount) }
        return (parts.negative ? minus : "") + symbol + parts.number + unit.short
    }

    /// Words for VoiceOver: "1.25 lakh rupees", "2.4 crore rupees", "85,000 rupees", "minus 2,500 rupees".
    /// English; the app localises other languages itself.
    public static func spoken(_ amount: Double) -> String {
        guard amount.isFinite else { return "unknown amount" }
        let parts = compactParts(amount)
        let sign = parts.negative ? "minus " : ""
        if let unit = parts.unit {
            return sign + parts.number + " " + unit.spoken + " rupees"
        }
        let digits = MoneyRounding.integerDigits(amount, scale: 0)
        return sign + groupedDigits(digits) + (digits == "1" ? " rupee" : " rupees")
    }

    private enum CompactUnit {
        case lakh, crore
        var short: String { self == .lakh ? "L" : "Cr" }
        var spoken: String { self == .lakh ? "lakh" : "crore" }
    }

    private static func compactParts(_ amount: Double) -> (negative: Bool, number: String, unit: CompactUnit?) {
        let rupees = abs(MoneyRounding.rupees(amount))
        let negative = amount < 0 && rupees > 0
        if rupees >= 100_000 {
            var unit = CompactUnit.lakh
            var value = MoneyRounding.rounded(rupees / 100_000, scale: 2)
            if rupees >= 10_000_000 || value >= 100 {
                unit = .crore
                value = MoneyRounding.rounded(rupees / 10_000_000, scale: 2)
            }
            return (negative, trimmed(value), unit)
        }
        return (negative, "", nil)
    }

    /// Indian digit grouping: 1234567 → "12,34,567". Negative values use "−". Never traps (Int64.min is fine).
    public static func grouped(_ value: Int64) -> String {
        (value < 0 ? minus : "") + groupedDigits(String(value.magnitude))
    }

    /// Indian grouping of a plain digit string.
    static func groupedDigits(_ digits: String) -> String {
        guard digits.count > 3 else { return digits.isEmpty ? "0" : digits }
        let lastThree = digits.suffix(3)
        var rest = String(digits.dropLast(3))
        var groups: [String] = []
        while rest.count > 2 {
            groups.insert(String(rest.suffix(2)), at: 0)
            rest = String(rest.dropLast(2))
        }
        if !rest.isEmpty { groups.insert(rest, at: 0) }
        return groups.joined(separator: ",") + "," + lastThree
    }

    /// Two decimals max (rounded half-up), trailing zeros removed: 1.20 → "1.2", 3.00 → "3", 1.256 → "1.26".
    static func trimmed(_ value: Double) -> String {
        let digits = MoneyRounding.integerDigits(value, scale: 2)
        let padded = String(repeating: "0", count: max(0, 3 - digits.count)) + digits
        var text = String(padded.dropLast(2)) + "." + padded.suffix(2)
        while text.contains(".") && (text.hasSuffix("0") || text.hasSuffix(".")) {
            text.removeLast()
        }
        return text
    }
}

public enum WeightFormat {
    /// "gm" for exactly one gram, "gms" otherwise — how Indian jewellers write it.
    public static func unit(_ value: Double) -> String {
        abs(value - 1) < 0.0005 ? "gm" : "gms"
    }

    /// "12.35 gms", "1 gm" — up to 3 decimals, trailing zeros removed.
    public static func grams(_ value: Double) -> String {
        var text = String(format: "%.3f", value)
        while text.contains(".") && (text.hasSuffix("0") || text.hasSuffix(".")) {
            text.removeLast()
        }
        return text + " " + unit(value)
    }

    /// "1.050" — always 3 decimals, as weights are printed on bills.
    public static func threeDecimals(_ value: Double) -> String {
        String(format: "%.3f", value)
    }
}

public enum PercentFormat {
    public static func percent(_ value: Double, decimals: Int = 1) -> String {
        var text = String(format: "%.\(decimals)f", value)
        while text.contains(".") && (text.hasSuffix("0") || text.hasSuffix(".")) {
            text.removeLast()
        }
        return text + "%"
    }
}
