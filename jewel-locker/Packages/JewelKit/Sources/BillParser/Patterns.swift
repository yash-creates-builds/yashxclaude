import Foundation

/// Small NSRegularExpression helpers with a compiled-pattern cache.
enum Regex {
    private static let cache = NSCache<NSString, NSRegularExpression>()

    static func compile(_ pattern: String, caseInsensitive: Bool) -> NSRegularExpression? {
        let key = ((caseInsensitive ? "i:" : "s:") + pattern) as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
        cache.setObject(regex, forKey: key)
        return regex
    }

    static func matches(_ text: String, _ pattern: String, caseInsensitive: Bool = false) -> Bool {
        firstMatchPosition(text, pattern, caseInsensitive: caseInsensitive) != nil
    }

    static func firstMatchPosition(_ text: String, _ pattern: String, caseInsensitive: Bool = false) -> Int? {
        guard let regex = compile(pattern, caseInsensitive: caseInsensitive) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        return match.range.location
    }

    /// All capture groups of the first match.
    static func captures(_ text: String, _ pattern: String, caseInsensitive: Bool = false) -> [String]? {
        guard let regex = compile(pattern, caseInsensitive: caseInsensitive) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1 else { return nil }
        return (1..<match.numberOfRanges).compactMap { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
    }

    static func firstCapture(_ text: String, _ pattern: String, caseInsensitive: Bool = false) -> String? {
        captures(text, pattern, caseInsensitive: caseInsensitive)?.first
    }

    /// First capture group of every match.
    static func allCaptures(_ text: String, _ pattern: String) -> [String] {
        guard let regex = compile(pattern, caseInsensitive: false) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges > 1, let r = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[r])
        }
    }

    /// Whole text of every match.
    static func allMatches(_ text: String, _ pattern: String) -> [String] {
        guard let regex = compile(pattern, caseInsensitive: false) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }
}
