import Foundation
import JewelCore

/// Turns recognised bill text (one string per printed row) into a `ParsedBill`.
///
/// Heuristic and forgiving by design: Indian jewellery bills have no standard layout,
/// so we look for keywords ("Net Wt", "Making", "CGST", "HUID"…) and read the numbers on the same row.
/// Anything we can't read is left empty for the user to fill in.
public struct BillParser: Sendable {
    public init() {}

    public func parse(text: String) -> ParsedBill {
        parse(lines: text.components(separatedBy: .newlines))
    }

    public func parse(lines rawLines: [String]) -> ParsedBill {
        var lines = rawLines.map(Self.normalise).map(Self.fixOCRDecimals).filter { !$0.isEmpty }
        var lower = lines.map { $0.lowercased() }
        var bill = ParsedBill()

        // 1. "Standard Rate of 24 Karat/22 Karat/… Gold Rs: 14388.97/13190.00/…" — the shop's rates that day.
        //    Read it, then hide that row so its numbers don't confuse purity / rate / amount detection.
        let published = standardRates(lower: lower)
        bill.billRates = published.rates
        for index in published.lineIndexes {
            lines[index] = ""
            lower[index] = ""
        }

        let nameIndex = jewellerNameIndex(lines: lines, lower: lower)
        if let nameIndex { bill.jewellerName = Self.tidyName(lines[nameIndex]) }
        bill.billNumber = billNumber(lines: lines)
        bill.customerName = customerName(lines: lines, lower: lower, skip: nameIndex)
        bill.billDate = billDate(lower: lower)
        bill.huid = huid(lines: lines)
        bill.purity = purity(lower: lower)

        if let found = itemType(lines: lines, lower: lower, skip: nameIndex) {
            bill.itemType = found.type
            bill.itemDescription = found.description
        }

        readWeights(lower: lower, into: &bill)
        bill.ratePerGram = rate(lower: lower) ?? bill.purity.flatMap { bill.billRates[$0] }
        bill.goldValue = largestAmount(lower: lower, patterns: Self.goldValuePatterns, excluding: [], minimum: 100)

        let making = charge(lower: lower, patterns: Self.makingPatterns, excluding: ["gst", "tax"])
        bill.makingPercent = making.percent
        if let perGram = making.perGram, let net = bill.netWeight {
            bill.makingCharges = (perGram * net).rounded()
        } else {
            bill.makingCharges = making.amount
        }

        let wastage = charge(lower: lower, patterns: Self.wastagePatterns, excluding: ["gst", "tax"])
        bill.wastagePercent = wastage.percent
        bill.wastageAmount = wastage.amount

        bill.stoneCharges = largestAmount(
            lower: lower, patterns: Self.stoneChargePatterns,
            excluding: ["wt", "weight", "less", "gst"], requireNoWeightUnit: true, minimum: 50
        )

        let gst = gst(lower: lower)
        bill.gstAmount = gst.amount
        bill.gstPercent = gst.percent

        bill.totalAmount = total(lower: lower)

        // 2. Table bills (Tanishq, Kalyan, …): labels in a header, numbers on a row below.
        //    Work out which number is which using the bill's own maths.
        readAmountRow(lower: lower, into: &bill)
        return bill
    }

    // MARK: - Patterns

    static let grossPatterns = [#"gross\s*\.?\s*(wt|weight)?"#, #"\bg\.?\s?wt\b"#, #"\bgr\.?\s?wt\b"#, #"\bgwt\b"#]
    static let netPatterns = [#"\bnet\s*\.?\s*(wt|weight)"#, #"\bnet\s*metal\s*(wt|weight)?"#, #"\bn\.?\s?wt\b"#, #"\bnt\.?\s?wt\b"#, #"\bnwt\b"#]
    static let stoneWeightPatterns = [#"\bstone\s*\.?\s*(wt|weight)"#, #"\bst\.?\s?wt\b"#, #"\bless\s*\.?\s*(wt|weight)\b"#, #"\bless\s*:?\s*stone"#]
    static let ratePatterns = [#"\brate\b"#, #"per\s*(g|gm|gms|gram)\b"#, #"/\s*(g|gm|gms|gram)\b"#]
    static let goldValuePatterns = [#"gold\s*(value|amount|amt)"#, #"metal\s*(value|amount|amt)"#, #"value\s*of\s*gold"#]
    static let makingPatterns = [#"\bmaking"#, #"\bm\.\s?c\.?(?![a-z])"#, #"\bmc\b"#, #"\blabou?r\b"#, #"\bmkg\b"#]
    static let wastagePatterns = [#"\bwastage"#, #"\bwestage"#, #"\bv\.\s?a\.?(?![a-z])"#, #"\bva\b"#, #"value\s*addition"#, #"\bwst\b"#]
    static let stoneChargePatterns = [#"\bstones?\b"#, #"\bdiamonds?\b"#, #"\bkundan\b"#, #"\bbeads\b"#, #"\bpearls?\b"#]
    static let totalPatternsStrong = [
        #"grand\s*total"#, #"net\s*payable"#, #"amount\s*payable"#, #"total\s*payable"#, #"net\s*amount"#,
        #"net\s*amt"#, #"invoice\s*(total|value|amount)"#, #"bill\s*amount"#, #"total\s*amount"#, #"final\s*amount"#,
    ]
    static let totalPatternsWeak = [#"\btotal\b"#]
    static let totalExclusions = [
        #"sub\s*-?\s*total"#, #"total\s*(wt|weight|gst|tax|qty|pcs|gms?)"#, #"taxable"#, #"in\s*words"#,
        #"please\s*note|includes"#, // footnotes such as "1. Please note that, the net amount includes…"
    ]

    // MARK: - Lines

    static func normalise(_ line: String) -> String {
        let collapsed = line.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Text recognition often prints a decimal point as a comma: "14388,97", "226,63", and weights "1,000" (= 1.000).
    /// Indian thousands commas ("1,25,000", "15,562.00") are left alone.
    static func fixOCRDecimals(_ line: String) -> String {
        var text = line
        let rules: [(String, String)] = [
            (#"(?<![0-9,])([0-9]{4,}),([0-9]{2})(?![0-9])"#, "$1.$2"),                       // 14388,97 → 14388.97
            (#"(?<![0-9,.])([0-9]{1,3}),([0-9]{2})(?![0-9,])"#, "$1.$2"),                    // 226,63 → 226.63
            (#"(?<![0-9,.])([0-9]{1,2}),([0-9]{3})(?=\s+[0-9]{1,2}\.[0-9]{3}\b)"#, "$1.$2"),  // 1,000 0.000 → 1.000
            (#"(?<=[0-9]\.[0-9]{3}\s)([0-9]{1,2}),([0-9]{3})(?![0-9,])"#, "$1.$2"),         // 0.000 1,000 → 1.000
        ]
        for (pattern, template) in rules {
            text = text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return text
    }

    static func tidyName(_ line: String) -> String {
        let letters = line.filter(\.isLetter)
        let isAllCaps = !letters.isEmpty && letters == letters.uppercased()
        return isAllCaps ? line.capitalized : line
    }

    // MARK: - Jeweller / bill number / date / HUID

    func jewellerNameIndex(lines: [String], lower: [String]) -> Int? {
        let skip = #"tax\s*invoice|invoice|retail|\bbill\b|estimate|gstin|phone|mob|tel\b|e-?mail|www|cash\s*memo|original|duplicate|address|\broad\b|customer|^\W*$"#
        let prefer = #"jewel|gold|ornament|\bsons\b|&\s*co|\bbros|diamond|zaveri|jhaveri|\bsoni\b|bullion"#
        var firstCandidate: Int?
        for index in lines.indices.prefix(6) {
            let line = lower[index]
            let letterCount = line.filter(\.isLetter).count
            let digitCount = line.filter(\.isNumber).count
            guard letterCount >= 4, digitCount <= 2, !Regex.matches(line, skip) else { continue }
            if Regex.matches(line, prefer) { return index }
            if firstCandidate == nil { firstCandidate = index }
        }
        return firstCandidate
    }

    func billNumber(lines: [String]) -> String? {
        let pattern = #"(?:invoice|inv|bill|memo|receipt)\s*\.?\s*(?:no|number|num|#)\s*\.?\s*[:\-#]?\s*([A-Za-z0-9][A-Za-z0-9/\-]*)"#
        for line in lines {
            if let value = Regex.firstCapture(line, pattern, caseInsensitive: true),
               value.contains(where: \.isNumber) {
                return value
            }
        }
        // Codes like "DOC/I/MAB/998" printed next to "Tax Invoice" without a "No." label.
        let code = #"(?<![A-Za-z0-9/])([A-Z]{2,}[A-Z0-9]*(?:[/\-]+[A-Z0-9]+){2,})"#
        for line in lines where Regex.matches(line, #"invoice|\bbill\b|\bdate\b"#, caseInsensitive: true) {
            if let value = Regex.firstCapture(line, code), value.contains(where: \.isNumber), !value.contains("GSTIN") {
                return value
            }
        }
        return nil
    }

    func billDate(lower: [String]) -> Date? {
        let dateLines = lower.filter { Regex.matches($0, #"\bdate\b|\bdt\b|dated"#) }
        for line in dateLines + lower {
            if let date = Self.date(in: line) { return date }
        }
        return nil
    }

    static func date(in line: String) -> Date? {
        let numeric = #"(?<![0-9])([0-3]?[0-9])[/\-.]([01]?[0-9])[/\-.]((?:19|20)?[0-9]{2})(?![0-9])"#
        if let groups = Regex.captures(line, numeric), groups.count == 3,
           let day = Int(groups[0]), let month = Int(groups[1]), let year = Int(groups[2]) {
            if let date = makeDate(day: day, month: month, year: year) { return date }
        }
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        let textual = #"(?<![0-9])([0-3]?[0-9])(?:st|nd|rd|th)?[\s\-.]*(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*[\s\-.,']*((?:19|20)?[0-9]{2})(?![0-9])"#
        if let groups = Regex.captures(line, textual), groups.count == 3,
           let day = Int(groups[0]), let monthIndex = months.firstIndex(of: groups[1]), let year = Int(groups[2]) {
            return makeDate(day: day, month: monthIndex + 1, year: year)
        }
        return nil
    }

    static func makeDate(day: Int, month: Int, year: Int) -> Date? {
        guard (1...31).contains(day), (1...12).contains(month) else { return nil }
        let fullYear = year < 100 ? 2000 + year : year
        guard (1950...2100).contains(fullYear) else { return nil }
        var components = DateComponents()
        components.day = day
        components.month = month
        components.year = fullYear
        components.hour = 12
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: components),
              calendar.component(.day, from: date) == day else { return nil }
        return date
    }

    func huid(lines: [String]) -> String? {
        let pattern = #"HUID\s*(?:NO|NUMBER|CODE|ID)?\s*\.?\s*[:\-#]?\s*([A-Z0-9]{6})(?![A-Z0-9])"#
        for line in lines {
            if let code = Regex.firstCapture(line.uppercased(), pattern) { return code }
        }
        return nil
    }

    // MARK: - Customer name

    static let honorifics: Set<String> = ["mr", "mrs", "ms", "miss", "smt", "shri", "shree", "sri", "kumari", "km", "dr"]

    /// "Customer Name : Asha Patel", "CUSTOMER DETAILS: Asha Patel", "Billed to: …", or the line under "Customer Details".
    /// Phone numbers, addresses and IDs on the same row are cut off — only the name is kept.
    func customerName(lines: [String], lower: [String], skip: Int?) -> String? {
        let labelled = #"(?:customer|buyer|client|party|purchaser)\s*(?:name|details|detail)?\s*[:\-]\s*(.*)$"#
        let billedTo = #"^(?:name|billed\s*to|bill\s*to|sold\s*to)\s*[:\-]\s*(.*)$"#
        for index in lines.indices where index != skip {
            let line = lines[index]
            guard let rest = Regex.firstCapture(line, labelled, caseInsensitive: true)
                ?? Regex.firstCapture(line, billedTo, caseInsensitive: true) else { continue }
            if let name = Self.cleanName(rest) { return name }
            // Label alone on its row ("CUSTOMER DETAILS:") — the name is on the next row.
            if index + 1 < lines.count, let name = Self.cleanName(lines[index + 1]) { return name }
        }
        return nil
    }

    static func cleanName(_ raw: String) -> String? {
        var text = raw
        // Stop at anything that isn't part of a name: digits, other labels, the shop's signature block.
        if let cut = Regex.firstMatchPosition(text, #"[0-9:@|]|\b(for|customer|signature|phone|mob|mobile|tel|date|gstin|pan|address|authori[sz]ed|state|city|pin)\b"#, caseInsensitive: true) {
            text = String(text.prefix(cut))
        }
        text = text.replacingOccurrences(of: #"[^A-Za-z .']"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        let words = text.split(separator: " ").map(String.init)
            .filter { !honorifics.contains($0.lowercased().trimmingCharacters(in: .punctuationCharacters)) }
        let letters = words.joined().filter(\.isLetter).count
        guard (2...40).contains(letters), words.count <= 5,
              !Regex.matches(text, #"\b(copy|details|name|original|duplicate|invoice)\b"#, caseInsensitive: true) else { return nil }
        return words.joined(separator: " ").capitalized
    }

    // MARK: - Purity / type

    func purity(lower: [String]) -> Purity? {
        let karat = #"(?<![0-9])(24|22|18|14)\s*(?:k|kt|kt\.|ct|carat|karat|krt|kar)\b"#
        for line in lower {
            if let value = Regex.firstCapture(line, karat), let k = Int(value), let purity = Purity(karat: k) {
                return purity
            }
        }
        let hallmark = #"(?<![0-9.,])(999|995|916|750|585)(?![0-9])"#
        let context = #"purity|hallmark|\bbis\b|huid|\bkt\b|gold|fine"#
        for line in lower {
            guard let code = Regex.firstCapture(line, hallmark) else { continue }
            if code == "916" || Regex.matches(line, context), let purity = Purity(hallmark: code) {
                return purity
            }
        }
        return nil
    }

    func itemType(lines: [String], lower: [String], skip: Int?) -> (type: JewelleryType, description: String)? {
        let addressLike = #"\broad\b|\brd\b|nagar|street|\bmarg\b|\bopp\b|bazar|bazaar|market|chowk"#
        for index in lower.indices where index != skip {
            let line = lower[index]
            guard !Regex.matches(line, addressLike) else { continue }
            for type in JewelleryType.matchOrder {
                for keyword in type.billKeywords {
                    let escaped = NSRegularExpression.escapedPattern(for: keyword)
                    if Regex.matches(line, "\\b" + escaped + "s?\\b") {
                        return (type, Self.describe(lines[index]))
                    }
                }
            }
        }
        return nil
    }

    static func describe(_ line: String) -> String {
        let withoutNumbers = line.replacingOccurrences(of: #"[0-9][0-9,.]*\s*(%|g|gm|gms|k|kt)?\b"#, with: " ", options: .regularExpression)
        let cleaned = withoutNumbers
            .replacingOccurrences(of: #"[₹|:*@]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?<!\S)[A-Za-z]{1,2}(?!\S)"#, with: " ", options: .regularExpression) // stray "IN", "N"
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        return tidyName(String(cleaned.prefix(40)))
    }

    // MARK: - Weights

    func readWeights(lower: [String], into bill: inout ParsedBill) {
        bill.grossWeight = weight(lower: lower, patterns: Self.grossPatterns)
        bill.netWeight = weight(lower: lower, patterns: Self.netPatterns)
        bill.stoneWeight = weight(lower: lower, patterns: Self.stoneWeightPatterns)

        if bill.grossWeight == nil || bill.netWeight == nil {
            readWeightTable(lower: lower, into: &bill)
        }

        if bill.grossWeight == nil, bill.netWeight == nil {
            let all = lower.flatMap(Self.weightsWithUnit).filter { $0 > 0 }
            let distinct = Array(Set(all)).sorted()
            if distinct.count == 1 {
                bill.netWeight = distinct[0]
            } else if distinct.count >= 2 {
                bill.grossWeight = distinct.last
                bill.netWeight = distinct.first
            }
        }
        if bill.netWeight == nil, let gross = bill.grossWeight {
            if let stone = bill.stoneWeight, stone < gross {
                bill.netWeight = ((gross - stone) * 1000).rounded() / 1000
            } else {
                bill.netWeight = gross
            }
        }
    }

    /// Value on a keyword row: a number with a gram unit, else the first plausible decimal number.
    func weight(lower: [String], patterns: [String]) -> Double? {
        for line in lower where patterns.contains(where: { Regex.matches(line, $0) }) {
            if line.contains("%") && !Self.hasWeightUnit(line) { continue }
            if let withUnit = Self.weightsWithUnit(line).first { return withUnit }
            let decimals = Self.numbers(in: line).filter { $0 > 0 && $0 < 5000 && $0 != $0.rounded() }
            if let first = decimals.first { return first }
        }
        return nil
    }

    /// Handles a header row such as "Gross Wt  Stone Wt  Net Wt" with the values on the next row.
    func readWeightTable(lower: [String], into bill: inout ParsedBill) {
        for (index, line) in lower.enumerated() where index + 1 < lower.count {
            guard Self.numbers(in: line).isEmpty else { continue }
            var columns: [(position: Int, kind: Int)] = []
            for (kind, patterns) in [Self.grossPatterns, Self.stoneWeightPatterns, Self.netPatterns].enumerated() {
                for pattern in patterns {
                    if let position = Regex.firstMatchPosition(line, pattern) {
                        columns.append((position, kind))
                        break
                    }
                }
            }
            guard columns.count >= 2 else { continue }
            columns.sort { $0.position < $1.position }
            let percents = Set(Self.percents(in: lower[index + 1]))
            let values = Self.numbers(in: lower[index + 1])
                .filter { $0 > 0 && $0 < 5000 && $0 != $0.rounded() && !percents.contains($0) }
            guard values.count >= columns.count else { continue }
            for (offset, column) in columns.enumerated() {
                let value = values[offset]
                switch column.kind {
                case 0: if bill.grossWeight == nil { bill.grossWeight = value }
                case 1: if bill.stoneWeight == nil { bill.stoneWeight = value }
                default: if bill.netWeight == nil { bill.netWeight = value }
                }
            }
            return
        }
    }

    static func hasWeightUnit(_ line: String) -> Bool { !weightsWithUnit(line).isEmpty }

    static func weightsWithUnit(_ line: String) -> [Double] {
        let pattern = #"([0-9]+(?:\.[0-9]+)?)\s*(?:g|gm|gms|gram|grams|grm|grms|gr)\b"#
        return Regex.allCaptures(line, pattern).compactMap { Double($0) }
    }

    // MARK: - Amounts

    func rate(lower: [String]) -> Double? {
        for line in lower where Self.ratePatterns.contains(where: { Regex.matches(line, $0) }) {
            if Regex.matches(line, #"gst|tax|making|\bmc\b|wastage"#) { continue }
            let perTen = Regex.matches(line, #"10\s*(g|gm|gms|gram|grams)\b|per\s*10\b"#)
            let candidates = Self.numbers(in: line).filter { $0 >= 1000 && $0 <= 1_000_000 }
            guard let value = candidates.first else { continue }
            if perTen || value > 40_000 { return (value / 10).rounded() }
            return value
        }
        return nil
    }

    func largestAmount(lower: [String], patterns: [String], excluding: [String],
                       requireNoWeightUnit: Bool = false, minimum: Double = 1) -> Double? {
        for line in lower where patterns.contains(where: { Regex.matches(line, $0) }) {
            if excluding.contains(where: { line.contains($0) }) { continue }
            if requireNoWeightUnit && Self.hasWeightUnit(line) { continue }
            let percents = Set(Self.percents(in: line))
            let amounts = Self.numbers(in: line).filter { !percents.contains($0) && $0 >= minimum }
            if let max = amounts.max() { return max }
        }
        return nil
    }

    struct Charge { var amount: Double?; var percent: Double?; var perGram: Double? }

    func charge(lower: [String], patterns: [String], excluding: [String]) -> Charge {
        var result = Charge()
        for line in lower where patterns.contains(where: { Regex.matches(line, $0) }) {
            if excluding.contains(where: { line.contains($0) }) { continue }
            let percents = Self.percents(in: line)
            if result.percent == nil, let percent = percents.first, percent > 0, percent < 100 {
                result.percent = percent
            }
            let isPerGram = Regex.matches(line, #"(/|per)\s*(g|gm|gms|gram)\b"#)
            let amounts = Self.numbers(in: line).filter { !percents.contains($0) && $0 > 0 }
            if isPerGram, result.perGram == nil, let first = amounts.first {
                result.perGram = first
                if let other = amounts.dropFirst().max(), other > first { result.amount = other }
            } else if result.amount == nil, let max = amounts.max(), max >= 10 || percents.isEmpty {
                result.amount = max
            }
            if result.amount != nil || result.percent != nil { break }
        }
        return result
    }

    func gst(lower: [String]) -> (amount: Double?, percent: Double?) {
        let candidates = lower.filter { line in
            Regex.matches(line, #"gst|tax"#) && !Regex.matches(line, #"gstin|gst\s*no|gst\s*number|gst\s*in\b|taxable|tax\s*invoice|pan\b"#)
        }
        func amountAndPercent(_ line: String) -> (Double?, Double?) {
            let percents = Self.percents(in: line)
            let amounts = Self.numbers(in: line).filter { !percents.contains($0) && $0 >= 10 }
            return (amounts.max(), percents.first)
        }
        if let line = candidates.last(where: { Regex.matches($0, #"total\s*(gst|tax)|(gst|tax)\s*total|gst\s*amount|tax\s*amount"#) }) {
            let (amount, percent) = amountAndPercent(line)
            if amount != nil { return (amount, percent) }
        }
        var sum = 0.0
        var percentSum = 0.0
        var found = false
        for line in candidates where Regex.matches(line, #"\b[cs]gst\b|\bigst\b|\butgst\b"#) {
            let (amount, percent) = amountAndPercent(line)
            if let amount { sum += amount; found = true }
            if let percent { percentSum += percent }
        }
        if found { return (sum, percentSum > 0 ? percentSum : nil) }
        if let line = candidates.first(where: { Regex.matches($0, #"\bgst\b"#) }) {
            return amountAndPercent(line)
        }
        return (nil, nil)
    }

    func total(lower: [String]) -> Double? {
        for patterns in [Self.totalPatternsStrong, Self.totalPatternsWeak] {
            let matches = lower.filter { line in
                patterns.contains(where: { Regex.matches(line, $0) })
                    && !Self.totalExclusions.contains(where: { Regex.matches(line, $0) })
            }
            for line in matches.reversed() {
                let percents = Set(Self.percents(in: line))
                if let max = Self.numbers(in: line).filter({ !percents.contains($0) && $0 >= 10 }).max() {
                    return max
                }
            }
        }
        return nil
    }

    // MARK: - Published rates (change 1)

    /// Finds rows like "Standard Rate of 24 Karat/22 Karat/18 Karat/14 Karat Gold Rs: 14388.97 Rs/13190.00 Rs/…".
    func standardRates(lower: [String]) -> (rates: [Purity: Double], lineIndexes: [Int]) {
        let karatPattern = #"(?<![0-9])(24|22|18|14)\s*(?:k|kt|karat|carat|ct)\b"#
        var rates: [Purity: Double] = [:]
        var indexes: [Int] = []
        for (index, line) in lower.enumerated() {
            guard Regex.matches(line, #"standard\s*rate|board\s*rate|today'?s\s*rate|rate\s*of"#) else { continue }
            // Only the gold part: stop at platinum / silver.
            var goldPart = line
            if let cut = Regex.firstMatchPosition(line, #"platinum|silver"#) {
                goldPart = String(line.prefix(cut))
            }
            let karats = Regex.allCaptures(goldPart, karatPattern).compactMap { Int($0) }.compactMap(Purity.init(karat:))
            guard karats.count >= 2 else { continue }
            let values = Self.numbers(in: goldPart).filter { $0 >= 1000 && $0 <= 1_000_000 }
            guard values.count >= karats.count else { continue }
            for (purity, value) in zip(karats, values) where rates[purity] == nil {
                rates[purity] = value
            }
            indexes.append(index)
        }
        return (rates, indexes)
    }

    // MARK: - Table rows (changes 2 & 3)

    /// Reads a product row such as
    /// "602821ZW… G*-24Karat 1N 1.000 0.000 1.000 15108.42 719.45 0.00 226.63 226.63 15561.68"
    /// without knowing the column order:
    /// - weights are the 3-decimal numbers (gross … net),
    /// - two equal small amounts are CGST + SGST,
    /// - the amount that plus GST gives the row total is the price before tax,
    /// - an amount that, taken off that price, leaves weight × rate is the making charge.
    func readAmountRow(lower: [String], into bill: inout ParsedBill) {
        for line in lower {
            let amounts = Regex.allMatches(line, #"(?<![0-9A-Za-z.,])[0-9]{1,3}(?:,[0-9]{2,3})*\.[0-9]{2}(?![0-9])|(?<![0-9A-Za-z.,])[0-9]+\.[0-9]{2}(?![0-9])"#)
                .compactMap { NumberParsing.double(from: $0) }
            guard amounts.count >= 3, let rowTotal = amounts.max(), rowTotal >= 100 else { continue }

            // CGST + SGST: the same amount twice, about 1.5% of the row total each.
            var gst: Double?
            for value in Set(amounts) where value > 0 && amounts.filter({ $0 == value }).count >= 2 {
                let share = value * 2 / rowTotal
                if share > 0.02 && share < 0.04 { gst = value * 2 }
            }
            // …or one IGST amount around 3%.
            if gst == nil {
                gst = amounts.first { $0 / rowTotal > 0.025 && $0 / rowTotal < 0.035 }
            }
            guard let gst else { continue }

            // Price before tax: price + GST = row total.
            guard let preTax = amounts.first(where: { abs($0 + gst - rowTotal) <= 1 }) else { continue }

            let weights = Regex.allMatches(line, #"(?<![0-9A-Za-z.,])[0-9]{1,4}\.[0-9]{3}(?![0-9])"#)
                .compactMap { Double($0) }
            // This row passed the maths check, so trust its weights over looser guesses.
            if !weights.isEmpty {
                bill.grossWeight = weights.first
                bill.netWeight = weights.last
                if weights.count >= 3 { bill.stoneWeight = weights.dropFirst().dropLast().max() ?? 0 }
            }

            bill.gstAmount = gst
            if bill.gstPercent == nil { bill.gstPercent = (gst / preTax * 1000).rounded() / 10 }
            if let total = bill.totalAmount, abs(total - rowTotal) > 2 {
                // Different numbers: keep the bill's final total (it may include rounding).
            } else if bill.totalAmount == nil {
                bill.totalAmount = rowTotal
            }

            // Making charge: price − making = weight × rate.
            if let net = bill.netWeight, let rate = bill.ratePerGram, net > 0 {
                let gold = net * rate
                if let making = amounts.first(where: { $0 > 0 && $0 < preTax && abs(preTax - $0 - gold) <= max(2, gold * 0.002) }) {
                    bill.makingCharges = making
                    bill.goldValue = gold
                } else if abs(preTax - gold) <= max(2, gold * 0.002) {
                    bill.goldValue = gold
                    if bill.makingCharges == nil { bill.makingCharges = 0 }
                }
            }
            if bill.goldValue == nil, bill.makingCharges == nil { bill.goldValue = preTax }
            return
        }
    }

    // MARK: - Number helpers

    /// Numbers on a line in reading order. Ignores digits glued to letters (GSTIN, HUID).
    static func numbers(in line: String) -> [Double] {
        let pattern = #"(?<![0-9A-Za-z])(?:[0-9]{1,3}(?:,[0-9]{2,3})+|[0-9]+)(?:\.[0-9]+)?"#
        return Regex.allMatches(line, pattern).compactMap { NumberParsing.double(from: $0) }
    }

    static func percents(in line: String) -> [Double] {
        Regex.allCaptures(line, #"([0-9]+(?:\.[0-9]+)?)\s*%"#).compactMap { Double($0) }
    }
}
