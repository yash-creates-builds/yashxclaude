import Foundation

public enum NumberParsing {
    /// Parses the **first** number in user / bill text: "1,25,000.50", "₹ 62,000", "Rs. 62,000", "₹62,000/-",
    /// "12.5 g", "८.५", "−2,500" → Double.
    ///
    /// - Only one decimal separator is accepted ("1.2.3" → nil).
    /// - A dot glued to letters before the number ("Rs.62,000") is an abbreviation, not a decimal point.
    /// - Grouping commas (Indian or Western) are ignored. Without a `locale`, a single comma followed by
    ///   exactly one or two digits at the end ("12,5") is read as a decimal comma — grouping never looks like that.
    /// - Pass the user's `locale` for typed input: if its decimal separator is ",", then "," is the decimal
    ///   point and "." groups thousands ("1.234,5" → 1234.5).
    public static func double(from text: String, locale: Locale? = nil) -> Double? {
        let localeUsesComma = locale?.decimalSeparator == ","
        let chars: [Character] = text.unicodeScalars.map { scalar in
            if let digit = latinDigit(for: scalar) { return digit }
            if scalar == "\u{2212}" || scalar == "\u{2013}" { return "-" } // typographic minus / en dash
            return Character(scalar)
        }
        func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }
        guard let start = chars.firstIndex(where: isDigit) else { return nil }

        // Collect the run of digits and separators that are directly followed by a digit.
        var token = ""
        var index = start
        while index < chars.count {
            let c = chars[index]
            if isDigit(c) {
                token.append(c)
            } else if (c == "," || c == "."), index + 1 < chars.count, isDigit(chars[index + 1]) {
                token.append(c)
            } else {
                break
            }
            index += 1
        }

        // ".5" — a leading decimal point, unless it ends an abbreviation such as "Rs.".
        let decimalChar: Character
        let groupChar: Character
        if localeUsesComma {
            decimalChar = ","; groupChar = "."
        } else if !token.contains("."), token.filter({ $0 == "," }).count == 1,
                  let comma = token.lastIndex(of: ","), (1...2).contains(token.distance(from: comma, to: token.endIndex) - 1) {
            decimalChar = ","; groupChar = "."
        } else {
            decimalChar = "."; groupChar = ","
        }
        if start > 0, chars[start - 1] == decimalChar {
            let before = start >= 2 ? chars[start - 2] : " "
            if !before.isLetter && !isDigit(before) { token = "0" + String(decimalChar) + token }
        }

        // Negative: a minus right before the number, optionally with a currency sign / space between.
        var negative = false
        var back = start - 1
        if back >= 0, chars[back] == decimalChar, token.hasPrefix("0" + String(decimalChar)) { back -= 1 }
        while back >= 0, chars[back] == " " || chars[back] == "₹" { back -= 1 }
        if back >= 0, chars[back] == "-" { negative = true }

        var seenDecimal = false
        var cleaned = ""
        for c in token {
            if c == groupChar {
                if seenDecimal { return nil } // "1.000,5" with "." as decimal — ambiguous, refuse
                continue
            }
            if c == decimalChar {
                if seenDecimal { return nil }
                seenDecimal = true
                cleaned.append(".")
                continue
            }
            cleaned.append(c)
        }
        guard let value = Double(cleaned) else { return nil }
        return negative ? -value : value
    }

    /// Maps Devanagari (०-९) and Gujarati (૦-૯) digits to Latin so elders can type in their own script.
    static func latinDigit(for scalar: Unicode.Scalar) -> Character? {
        let v = scalar.value
        switch v {
        case 0x30...0x39: return Character(scalar)
        case 0x0966...0x096F: return Character(Unicode.Scalar(v - 0x0966 + 0x30)!)
        case 0x0AE6...0x0AEF: return Character(Unicode.Scalar(v - 0x0AE6 + 0x30)!)
        default: return nil
        }
    }
}
