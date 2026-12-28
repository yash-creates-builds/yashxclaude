import Foundation

/// Small NSRegularExpression helpers with a compiled-pattern cache.
/// (Named `Patterns`, not `Regex`, so it never shadows `Swift.Regex`.)
enum Patterns {
    /// Thread-safe cache: a lock-protected dictionary. NSRegularExpression is immutable and safe to share.
    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [String: NSRegularExpression] = [:]

        func regex(_ key: String, make: () -> NSRegularExpression?) -> NSRegularExpression? {
            lock.lock()
            defer { lock.unlock() }
            if let cached = storage[key] { return cached }
            guard let made = make() else { return nil }
            if storage.count > 512 { storage.removeAll() }
            storage[key] = made
            return made
        }
    }
    private static let cache = Cache()

    static func compile(_ pattern: String, caseInsensitive: Bool) -> NSRegularExpression? {
        let key = (caseInsensitive ? "i:" : "s:") + pattern
        return cache.regex(key) {
            let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
            return try? NSRegularExpression(pattern: pattern, options: options)
        }
    }

    static func matches(_ text: String, _ pattern: String, caseInsensitive: Bool = false) -> Bool {
        firstMatchRange(text, pattern, caseInsensitive: caseInsensitive) != nil
    }

    /// Character offset (in Characters) of the first match.
    static func firstMatchPosition(_ text: String, _ pattern: String, caseInsensitive: Bool = false) -> Int? {
        firstMatchRange(text, pattern, caseInsensitive: caseInsensitive).map {
            text.distance(from: text.startIndex, to: $0.lowerBound)
        }
    }

    static func firstMatchRange(_ text: String, _ pattern: String, caseInsensitive: Bool = false) -> Range<String.Index>? {
        guard let regex = compile(pattern, caseInsensitive: caseInsensitive) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        return Range(match.range, in: text)
    }

    /// Ranges of every match.
    static func allMatchRanges(_ text: String, _ pattern: String, caseInsensitive: Bool = false) -> [Range<String.Index>] {
        guard let regex = compile(pattern, caseInsensitive: caseInsensitive) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { Range($0.range, in: text) }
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
    static func allCaptures(_ text: String, _ pattern: String, caseInsensitive: Bool = false) -> [String] {
        guard let regex = compile(pattern, caseInsensitive: caseInsensitive) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges > 1, let r = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[r])
        }
    }

    /// Whole text of every match.
    static func allMatches(_ text: String, _ pattern: String) -> [String] {
        allMatchRanges(text, pattern).map { String(text[$0]) }
    }
}
