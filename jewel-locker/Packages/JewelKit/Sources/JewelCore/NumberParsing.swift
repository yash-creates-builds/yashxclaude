import Foundation

public enum NumberParsing {
    /// Parses user / bill numbers like "1,25,000.50", "₹ 62,000", "12.5 g", "८.५" → Double.
    public static func double(from text: String) -> Double? {
        var cleaned = ""
        for scalar in text.unicodeScalars {
            if let digit = latinDigit(for: scalar) {
                cleaned.append(digit)
            } else if scalar == "." || scalar == "-" {
                cleaned.unicodeScalars.append(scalar)
            }
            // commas, spaces, ₹, letters are ignored
        }
        guard !cleaned.isEmpty, cleaned != ".", cleaned != "-" else { return nil }
        return Double(cleaned)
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
