import Foundation

/// Indian-style money formatting: ₹1,25,000 (full) and ₹1.25L / ₹2.4Cr (compact).
/// Digits stay Latin on purpose — that is how prices are written on Indian bills in every language.
public enum IndianMoney {
    public static let symbol = "₹"

    /// "₹1,25,000" — rounded to whole rupees. Pass `paise: true` for "₹1,25,000.50".
    public static func full(_ amount: Double, paise: Bool = false) -> String {
        guard amount.isFinite else { return symbol + "—" }
        let negative = amount < 0
        let absolute = abs(amount)
        var text: String
        if paise {
            let totalPaise = Int64((absolute * 100).rounded())
            let rupees = totalPaise / 100
            let rest = totalPaise % 100
            text = grouped(rupees) + "." + (rest < 10 ? "0\(rest)" : "\(rest)")
        } else {
            text = grouped(Int64(absolute.rounded()))
        }
        return (negative ? "−" : "") + symbol + text
    }

    /// "₹1.25L", "₹2.4Cr", "₹85,000" (amounts under one lakh are shown in full).
    public static func compact(_ amount: Double) -> String {
        guard amount.isFinite else { return symbol + "—" }
        let negative = amount < 0
        let absolute = abs(amount)
        let sign = negative ? "−" : ""
        if absolute >= 10_000_000 {
            return sign + symbol + trimmed(absolute / 10_000_000) + "Cr"
        } else if absolute >= 100_000 {
            return sign + symbol + trimmed(absolute / 100_000) + "L"
        } else {
            return sign + symbol + grouped(Int64(absolute.rounded()))
        }
    }

    /// Indian digit grouping: 1234567 → "12,34,567".
    public static func grouped(_ value: Int64) -> String {
        let digits = String(abs(value))
        guard digits.count > 3 else { return (value < 0 ? "-" : "") + digits }
        let lastThree = digits.suffix(3)
        var rest = String(digits.dropLast(3))
        var groups: [String] = []
        while rest.count > 2 {
            groups.insert(String(rest.suffix(2)), at: 0)
            rest = String(rest.dropLast(2))
        }
        if !rest.isEmpty { groups.insert(rest, at: 0) }
        return (value < 0 ? "-" : "") + groups.joined(separator: ",") + "," + lastThree
    }

    /// Two decimals max, trailing zeros removed: 1.20 → "1.2", 3.00 → "3".
    static func trimmed(_ value: Double) -> String {
        var text = String(format: "%.2f", (value * 100 + 1e-6).rounded(.down) / 100)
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
